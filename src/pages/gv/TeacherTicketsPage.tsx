// GV2-06 Hỗ trợ · Bảng và Kanban ticket (cổng giáo viên, thay GV-14; R-CS-10; khung GV2-06_bang_ticket, GV2-06_kanban_ticket): ticket trong các lớp
// mình được phân công và ticket mình tạo, mọi loại. Giáo viên không duyệt, không đổi trạng thái (Kanban không kéo thả); cơ sở xử lý.
// Máy chủ quyết quyền, cờ AFTERSALE, phạm vi; tìm, lọc, nhóm, chip trạng thái, số đếm, phân trang ở máy chủ (app.teacher_ticket_list,
// migration 762). Khuôn danh sách chung K03.
// Ghi chú nội bộ (R-GV-25) không có trong dữ liệu danh sách. Bấm mã mở trang chi tiết (TeacherTicketDetailPage) khi mở được.
import { GvStatusChip } from '../../ui/GvStatusChip';
import {
  isPlainObject,
  useListMemory,
  useRememberedListState,
  useRememberedView,
} from '../../list/listMemory';
import { ticketStatusTone } from '../../ui/gvStatusTone';
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { useCallback, useMemo, useState, type ReactNode } from 'react';
import { useSearchParams } from 'react-router';
import { ListScreen } from '../../list/ListScreen';
import type { ColumnDef, ListState } from '../../list/types';
import { errorOf, rpc, useDb, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { useMedia } from '../../ui/useMedia';
import { Button, ButtonLink, IconButton } from '../../ui/Button';
import { buttonClass } from '../../ui/buttonClass';
import { Tag } from '../../ui/Data';
import { StateView } from '../../ui/Feedback';
import { StickyActionBar } from '../../ui/StickyActionBar';
import { formatDateTime } from '../../lib/format';
import {
  KANBAN_STATUSES,
  TICKET_FILTERS,
  type TicketFilter,
  categoryPath,
  groupByStatus,
  groupsOf,
  natureText,
  scopeText,
  statusName,
  type TicketOptions,
  type TicketRow,
} from './ticketLogic';
import { serverGroupTree, singleChoice } from './listChoice';
import {
  MULTI_FILTERS,
  ticketGroupLabel,
  ticketListConfig,
  ticketListParams,
  type TicketListResult,
  type TicketListRow,
} from './ticketList';
import { useCatalogOptions } from './useCatalogOptions';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';
import { useTicketPriorityNames } from './useTicketPriorities';
import { Link } from 'react-router';
import { className } from './classesLogic';
import { useMyClassList } from './useClassNames';

const MUTED = <span className="text-fg-muted">—</span>;
/** Dưới ngưỡng `lg`: bố cục điện thoại. */
const BELOW_LAPTOP = '(max-width: 1023px)';
const KANBAN_SIZE = 100; // allow-number: Kanban tải một trang lớn (máy chủ giới hạn tối đa theo cài đặt list_page_size_max)

function TicketCode({ r }: { r: TicketRow }) {
  return r.can_open ? (
    <Link
      to={`/gv/ho-tro/${r.id}`}
      className="font-semibold whitespace-nowrap text-fg underline-offset-2 hover:underline"
    >
      {r.code}
    </Link>
  ) : (
    <span
      className="font-semibold whitespace-nowrap"
      title="Yêu cầu do người khác tạo: chỉ xem tóm tắt"
    >
      {r.code}
    </span>
  );
}

// Cột theo canvas GV14a 13/12: Mã, Nhóm, Tiêu đề, Lớp, Học sinh, Trạng thái, Ngày tạo, «Xem chi tiết». Các cột cũ (Tính chất, Mức độ, Hạn xử
// lý, Người phụ trách) vẫn chọn được ở «Cột» nhưng mặc định ẩn.
const COLUMN_DEFS = (
  priorityName: (code: string) => string,
  classLabel: (code: string) => string,
): ColumnDef<TicketListRow>[] => [
  {
    key: 'code',
    label: 'Mã yêu cầu',
    primary: true,
    locked: true,
    render: (r) => <TicketCode r={r} />,
  },
  {
    key: 'group',
    label: 'Nhóm',
    render: (r) =>
      r.group_name ? (
        // Chat 19:25: Nhóm là chip xám (artifact GV14a), cho xuống dòng để nhường chỗ cho Tiêu đề.
        <Tag tone="neutral" wrap>
          {r.group_name}
        </Tag>
      ) : (
        MUTED
      ),
  },
  {
    key: 'title',
    label: 'Tiêu đề',
    render: (r) => (
      <>
        <p>{r.title}</p>
        {r.category_name && <p className="text-caption text-fg-muted">{r.category_name}</p>}
      </>
    ),
  },
  {
    key: 'class',
    label: 'Lớp',
    render: (r) => {
      if (!r.class_code) return MUTED;
      const label = classLabel(r.class_code);
      // Có tên lớp (môn · khối) thì một dòng; lớp ngoài «lớp của tôi» chỉ có mã dài thì chặn bề rộng 9rem và cho xuống dòng (bảng chia cột theo bề rộng tối đa nên break-all một mình không đủ), không ép cột Tiêu đề.
      return label === r.class_code ? (
        <span className="inline-block max-w-36 break-all">{label}</span>
      ) : (
        <span className="whitespace-nowrap">{label}</span>
      );
    },
  },
  { key: 'student', label: 'Học sinh', render: (r) => r.student_name ?? MUTED },
  {
    key: 'status',
    label: 'Trạng thái',
    render: (r) => (
      <span className="whitespace-nowrap">
        <GvStatusChip tone={ticketStatusTone(r.status_code)}>
          {statusName(r.status_code)}
        </GvStatusChip>
      </span>
    ),
  },
  {
    key: 'created',
    label: 'Ngày tạo',
    render: (r) => <span className="whitespace-nowrap">{formatDateTime(r.created_at)}</span>,
  },
  {
    key: 'open',
    label: '',
    render: (r) =>
      r.can_open ? (
        <Link
          to={`/gv/ho-tro/${r.id}`}
          className={buttonClass({
            variant: 'secondary',
            size: 'sm',
            className: 'border-action text-link',
          })}
        >
          Xem chi tiết
          <span className="sr-only"> {r.code}</span>
        </Link>
      ) : null,
  },
  {
    key: 'nature',
    label: 'Tính chất',
    defaultVisible: false,
    render: (r) => (r.nature_code ? natureText(r.nature_code) : MUTED),
  },
  {
    key: 'priority',
    label: 'Mức độ',
    defaultVisible: false,
    render: (r) =>
      r.priority_code === 'KHAN' ? (
        <Tag tone="danger">{priorityName(r.priority_code)}</Tag>
      ) : (
        priorityName(r.priority_code)
      ),
  },
  {
    key: 'due',
    label: 'Hạn xử lý',
    defaultVisible: false,
    render: (r) => (
      <div className="whitespace-nowrap">
        <p>{r.resolve_due_at ? formatDateTime(r.resolve_due_at) : MUTED}</p>
        {r.sla_state === 'QUA_HAN' && <Tag tone="danger">Quá hạn</Tag>}
        {r.sla_state === 'SAP_QUA_HAN' && <Tag tone="warning">Sắp quá hạn</Tag>}
      </div>
    ),
  },
  {
    key: 'assignee',
    label: 'Người phụ trách',
    defaultVisible: false,
    render: (r) => r.assignee_name ?? MUTED,
  },
];

const EMPTY_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: 'created_at',
  datePreset: '',
};

export function TeacherTicketsPage() {
  const supabase = useDb();
  const phone = useMedia(BELOW_LAPTOP);
  const pageSize = useIntSetting('list_page_size_default');
  const priorityName = useTicketPriorityNames();
  // Ra soát #1266: cột Lớp hiện tên lớp (môn · khối) như Danh sách lớp, thiếu tên thì giữ mã lớp.
  const myClasses = useMyClassList();
  const classLabel = useCallback(
    (code: string) => {
      const c = myClasses?.find((x) => x.class_code === code);
      return c ? className(c) : code;
    },
    [myClasses],
  );
  const priorities = useCatalogOptions('TICKET_PRIORITY');
  // Lựa chọn Nhóm, Lớp lấy từ danh sách được tạo yêu cầu; lỗi thì chỉ thiếu hai ô lọc đó.
  const options = useQuery({
    queryKey: ['gv-ticket-options'],
    retry: false,
    queryFn: () => rpc<TicketOptions>(supabase, 'teacher_ticket_options'),
  });
  // Mở từ «Xem yêu cầu của lớp» ở Chi tiết lớp: ?lop=<id> điền sẵn ô lọc Lớp (chip bỏ được).
  const [urlParams] = useSearchParams();
  const presetClass = urlParams.get('lop');
  const [state, setState] = useRememberedListState(
    presetClass ? { ...EMPTY_STATE, quick: { class: [presetClass] } } : EMPTY_STATE,
  );
  const [chosen, setView] = useRememberedView('list');
  // Máy tính (GV14a): không có hàng chip, Filters lọc trạng thái. Điện thoại (GV2-06): giữ chip trạng thái.
  const [chipPicked, setChip] = useState<TicketFilter | null>(null);
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  // Điện thoại: chip trạng thái thay Kanban (khung GV2-06).
  const kanban = chosen === 'kanban' && !phone;
  const chip = phone ? chipPicked : null;
  const search = useDebounced(state.search);
  const params = ticketListParams(state, search, chip, kanban, new Date());
  const pagingKey = JSON.stringify(params);
  const page = paging.key === pagingKey && !kanban ? paging.page : 0;
  const size = kanban ? KANBAN_SIZE : pageSize;
  const offset = page * (size ?? 0);
  const query = useQuery({
    queryKey: ['gv-tickets', params, offset, size],
    retry: false,
    enabled: Boolean(size),
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<TicketListResult>(supabase, 'teacher_ticket_list', {
        ...params,
        p_limit: size,
        p_offset: offset,
      }),
  });
  const config = useMemo(() => {
    const categories = options.data?.categories ?? [];
    const base = ticketListConfig(COLUMN_DEFS(priorityName, classLabel), {
      priorities,
      categoryGroups: groupsOf(categories).map((g) => ({ value: g.code, label: g.name })),
      classes: (options.data?.classes ?? []).map((c) => ({ value: c.id, label: c.code })),
    });
    // GV14a: không có hàng «Ngày tạo | Tất cả thời gian».
    const noDate = { ...base, dateFields: [] };
    return phone ? { ...noDate, views: ['list' as const] } : noDate;
  }, [options.data, priorities, priorityName, phone, classLabel]);

  if (query.isError) {
    const featureOff = errorOf(query.error).code === 'HMT_TINH_NANG_TAT';
    if (featureOff || isForbidden(query.error))
      return (
        <div className="flex flex-col gap-4">
          <h1 className="text-h2">Hỗ trợ</h1>
          {featureOff ? (
            <StateView kind="forbidden" title="Phân hệ chưa bật" headingLevel={2}>
              {errorOf(query.error).message}
            </StateView>
          ) : (
            <GvForbidden />
          )}
        </div>
      );
  }

  const rows = query.data?.rows ?? [];
  const total = query.data?.total ?? 0;
  const loading = query.isPending || query.isPlaceholderData;
  const picked = state.quick.status ?? [];
  const chipStatuses: readonly string[] =
    TICKET_FILTERS.find((f) => f.code === chip)?.statuses ?? KANBAN_STATUSES;
  const columnsShown = chipStatuses.filter((x) => picked.length === 0 || picked.includes(x));
  const groupBy = kanban ? null : (state.group[0] ?? null);
  return (
    <>
      {/* Canvas GV14a: tiêu đề, dòng mô tả và nút «+ Tạo yêu cầu mới» góc phải trên. */}
      <header className="mb-3 flex flex-wrap items-start justify-between gap-3">
        <div>
          {/* Tên màn đã nằm ở thanh trên (GvBackTitle): tiêu đề trong trang chỉ để đọc màn hình, không lặp (artifact GV14a). */}
          <h1 className="sr-only">Hỗ trợ</h1>
          <p className="text-fg-muted">Gửi yêu cầu để được hỗ trợ từ bộ phận vận hành</p>
        </div>
        {!phone && (
          <ButtonLink to="/gv/ho-tro/tao" variant="primary" icon="plus">
            Tạo yêu cầu mới
          </ButtonLink>
        )}
      </header>
      <ListScreen<TicketListRow>
        hideTitle
        inlineFilters
        config={config}
        state={state}
        onStateChange={(next) => setState(singleChoice(state, next, MULTI_FILTERS))}
        view={kanban ? 'kanban' : 'list'}
        onViewChange={setView}
        // Điện thoại vẽ thẻ riêng nên chọn cột không đổi gì.
        hideColumns={phone}
        rows={rows}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.code}
        loading={loading}
        error={query.isError ? errorOf(query.error).message : null}
        onRetry={() => void query.refetch()}
        groupTree={
          groupBy && query.data
            ? serverGroupTree(rows, query.data.groups ?? [], (g) => ticketGroupLabel(groupBy, g))
            : undefined
        }
        groupsOpenByDefault
        cards={
          phone && rows.length > 0 && !loading ? (
            <ul aria-label="Yêu cầu hỗ trợ" className="flex flex-col gap-2">
              {rows.map((r) => (
                <li key={r.id}>
                  <TicketCard r={r} priorityName={priorityName} />
                </li>
              ))}
            </ul>
          ) : undefined
        }
        kanban={
          <Kanban
            rows={rows}
            counts={query.data?.status_counts}
            statuses={columnsShown}
            priorityName={priorityName}
          />
        }
        belowToolbar={
          <div className="flex flex-col gap-2">
            {/* GV2-06_dt_danh_sach: điện thoại có nút «Tài liệu hướng dẫn» rộng hết hàng. */}
            {phone && (
              <ButtonLink to="/gv/huong-dan" fullWidth>
                Tài liệu hướng dẫn
              </ButtonLink>
            )}
            {phone && (
              <div role="group" aria-label="Lọc theo trạng thái" className="flex flex-wrap gap-1">
                {TICKET_FILTERS.map((f) => (
                  <Button
                    key={f.code}
                    variant={chip === f.code ? 'secondary' : 'ghost'}
                    aria-pressed={chip === f.code}
                    onClick={() => setChip(chip === f.code ? null : f.code)}
                  >
                    {f.label}
                  </Button>
                ))}
              </div>
            )}
            {/* Máy tính: «Chỉ thấy yêu cầu do bạn tạo.» nằm ở chân bảng (artifact GV14a); trên bảng chỉ còn lưu ý Kanban. */}
            {(phone || kanban) && (
              <p className="text-caption text-fg-muted">
                {phone &&
                  'Chỉ thấy yêu cầu do bạn tạo. Ghi chú nội bộ của người xử lý không hiển thị. '}
                {kanban && 'Kanban không kéo thả: trạng thái do người phụ trách đổi. '}
                {phone && 'Gần hết hạn thì hiện «Sắp quá hạn», quá hạn thì hiện «Quá hạn».'}
              </p>
            )}
          </div>
        }
        emptyMessage={{
          title: 'Chưa có yêu cầu nào',
          hint: 'Yêu cầu thầy cô tạo và yêu cầu gắn với lớp thầy cô dạy sẽ hiện ở đây.',
        }}
      />
      {/* Canvas GV14a: chân bảng «Hiển thị a – b / n» bên trái, «Chỉ thấy yêu cầu do bạn tạo.» và nút trang bên phải. */}
      {!kanban && total > 0 && (
        <div
          className="tabular mt-2 flex flex-wrap items-center justify-between gap-2 text-body text-fg-label"
          aria-live="polite"
        >
          <span>
            Hiển thị {total === 0 ? 0 : offset + 1} – {offset + rows.length} / {total}
          </span>
          <span className="flex items-center gap-1">
            {!phone && <span className="mr-2 text-fg-muted">Chỉ thấy yêu cầu do bạn tạo.</span>}
            <IconButton
              icon="chevronLeft"
              label="Trang trước"
              disabled={page === 0}
              onClick={() => setPaging({ key: pagingKey, page: page - 1 })}
            />
            <IconButton
              icon="chevronRight"
              label="Trang sau"
              disabled={offset + rows.length >= total}
              onClick={() => setPaging({ key: pagingKey, page: page + 1 })}
            />
          </span>
        </div>
      )}
      {phone && (
        <StickyActionBar stacked>
          <ButtonLink to="/gv/ho-tro/tao" variant="primary" icon="plus" fullWidth>
            Tạo yêu cầu
          </ButtonLink>
        </StickyActionBar>
      )}
    </>
  );
}

/** Kanban 7 cột theo trạng thái (khung GV2-06_kanban_ticket); số trên cột là số đếm của máy chủ. Viền trái đỏ: quá hạn hoặc khẩn; vàng: sắp quá hạn. */
function Kanban({
  rows,
  counts,
  statuses,
  priorityName,
}: {
  rows: TicketRow[];
  counts: Record<string, number> | undefined;
  statuses: readonly string[];
  priorityName: (code: string) => string;
}) {
  const by = groupByStatus(rows);
  return (
    <div className="flex gap-3 overflow-x-auto pb-2" aria-label="Kanban yêu cầu" role="region">
      {statuses.map((status) => {
        const items = by[status] ?? [];
        const total = counts?.[status] ?? items.length;
        return (
          <section
            key={status}
            aria-label={statusName(status)}
            className="flex w-64 shrink-0 flex-col gap-2 rounded-lg bg-surface-subtle p-2"
          >
            <h2 className="flex items-center justify-between px-1 text-label">
              {statusName(status)}
              <span className="tabular text-caption text-fg-muted">{total}</span>
            </h2>
            {items.map((r) => {
              const edge =
                r.sla_state === 'QUA_HAN' || r.priority_code === 'KHAN'
                  ? 'border-l-danger-solid'
                  : r.sla_state === 'SAP_QUA_HAN'
                    ? 'border-l-warning-solid'
                    : 'border-l-border';
              return (
                <article
                  key={r.id}
                  className={`flex flex-col gap-1 rounded-control border border-l-4 border-border bg-surface p-2 ${edge}`}
                >
                  <p className="text-caption font-semibold">
                    <TicketCode r={r} />
                  </p>
                  <p className="text-body">{r.title}</p>
                  {r.category_name && (
                    <p className="text-caption text-fg-muted">{r.category_name}</p>
                  )}
                  <p className="text-caption">{scopeText(r) ?? '—'}</p>
                  <div className="flex flex-wrap gap-1">
                    {r.nature_code && <Tag tone="neutral">{natureText(r.nature_code)}</Tag>}
                    {r.priority_code === 'KHAN' && (
                      <Tag tone="danger">{priorityName(r.priority_code)}</Tag>
                    )}
                    {r.sla_state === 'QUA_HAN' && <Tag tone="danger">Quá hạn</Tag>}
                    {r.sla_state === 'SAP_QUA_HAN' && <Tag tone="warning">Sắp quá hạn</Tag>}
                  </div>
                  {r.resolve_due_at && (
                    <p className="text-caption text-fg-muted">
                      Hạn {formatDateTime(r.resolve_due_at)}
                    </p>
                  )}
                </article>
              );
            })}
            {total > items.length && (
              <p className="px-1 text-caption text-fg-muted">
                Còn {total - items.length} yêu cầu, xem ở dạng Danh sách.
              </p>
            )}
          </section>
        );
      })}
    </div>
  );
}

/** Thẻ một yêu cầu trên điện thoại (ảnh GV2-06_dt_danh_sach đã đối chiếu laptop 30/11): nhãn như cột bảng laptop.
 * Viền trái đỏ: quá hạn hoặc khẩn; vàng: sắp quá hạn. */
function TicketCard({ r, priorityName }: { r: TicketRow; priorityName: (code: string) => string }) {
  const edge =
    r.sla_state === 'QUA_HAN' || r.priority_code === 'KHAN'
      ? 'border-l-danger-solid'
      : r.sla_state === 'SAP_QUA_HAN'
        ? 'border-l-warning-solid'
        : 'border-l-border';
  const path = categoryPath(r);
  const fields: [string, ReactNode][] = [
    ['Tính chất', r.nature_code ? <Tag tone="neutral">{natureText(r.nature_code)}</Tag> : MUTED],
    [
      'Mức độ',
      <Tag key="p" tone={r.priority_code === 'KHAN' ? 'danger' : 'neutral'}>
        {priorityName(r.priority_code)}
      </Tag>,
    ],
    ['Lớp, buổi, học sinh', scopeText(r) ?? MUTED],
    [
      'Trạng thái',
      <Tag key="s" tone="neutral">
        {statusName(r.status_code)}
      </Tag>,
    ],
    [
      'Hạn xử lý',
      <span key="d" className="flex flex-wrap items-center gap-1">
        {r.resolve_due_at ? formatDateTime(r.resolve_due_at) : MUTED}
        {r.sla_state === 'QUA_HAN' && <Tag tone="danger">Quá hạn</Tag>}
        {r.sla_state === 'SAP_QUA_HAN' && <Tag tone="warning">Sắp quá hạn</Tag>}
      </span>,
    ],
    ['Người phụ trách', r.assignee_name ?? MUTED],
  ];
  const body = (
    <>
      <p className="text-caption text-fg-muted">{r.code}</p>
      <p className="text-body font-semibold">{r.title}</p>
      {path && <p className="text-body text-fg-muted">{path}</p>}
      <dl className="grid grid-cols-2 gap-x-3 gap-y-2">
        {fields.map(([label, value]) => (
          <div
            key={label}
            className={
              label === 'Hạn xử lý' || label === 'Người phụ trách' ? 'col-span-2' : undefined
            }
          >
            <dt className="text-caption text-fg-muted">{label}</dt>
            <dd className="text-body">{value}</dd>
          </div>
        ))}
      </dl>
    </>
  );
  const cls = `flex flex-col gap-1 rounded-lg border border-l-4 border-border bg-surface p-3 ${edge}`;
  return r.can_open ? (
    <Link
      to={`/gv/ho-tro/${r.id}`}
      className={`${cls} focus-ring`}
      // Không đặt aria-label: tên đọc màn hình lấy từ chữ đang hiện (mã, tiêu đề, …), khớp nhãn nhìn thấy (axe label-content-name-mismatch).
    >
      {body}
    </Link>
  ) : (
    <div className={cls}>{body}</div>
  );
}
