// GV2-06 Hỗ trợ · Bảng và Kanban ticket (cổng giáo viên, thay GV-14; R-CS-10; khung GV2-06_bang_ticket, GV2-06_kanban_ticket): ticket trong các lớp
// mình được phân công và ticket mình tạo, mọi loại. Giáo viên không duyệt, không đổi trạng thái (Kanban không kéo thả); cơ sở xử lý.
// Máy chủ quyết quyền, cờ AFTERSALE, phạm vi, chip lọc trạng thái và số đếm theo trạng thái (app.teacher_class_tickets, migration 750), phân trang ở máy chủ.
// Ghi chú nội bộ (R-GV-25) không có trong dữ liệu danh sách. Bấm mã mở trang chi tiết (TeacherTicketDetailPage) khi mở được.
import { useQuery } from '@tanstack/react-query';
import { useState, type ReactNode } from 'react';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { StickyActionBar } from '../../ui/StickyActionBar';
import { formatDateTime } from '../../lib/format';
import {
  KANBAN_STATUSES,
  TICKET_FILTERS,
  categoryPath,
  groupByStatus,
  natureText,
  scopeText,
  statusName,
  type TicketFilter,
  type TicketPage,
  type TicketRow,
} from './ticketLogic';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';
import { useTicketPriorityNames } from './useTicketPriorities';
import { Link } from 'react-router';

const MUTED = <span className="text-fg-muted">—</span>;
const PAGE_SIZE = 20; // allow-number: số dòng một trang trên điện thoại (máy chủ giới hạn tối đa theo cài đặt)
const KANBAN_SIZE = 100; // allow-number: Kanban tải một trang lớn (máy chủ giới hạn tối đa theo cài đặt list_page_size_max)
type View = 'BANG' | 'KANBAN';

function TicketCode({ r }: { r: TicketRow }) {
  return r.can_open ? (
    <Link to={`/gv/ho-tro/${r.id}`} className="text-link underline-offset-2 hover:underline">
      {r.code}
    </Link>
  ) : (
    <span title="Yêu cầu do người khác tạo: chỉ xem tóm tắt">{r.code}</span>
  );
}

export function TeacherTicketsPage() {
  const supabase = useDb();
  const [page, setPage] = useState(0);
  const [view, setView] = useState<View>('BANG');
  const [filter, setFilter] = useState<TicketFilter | null>(null);
  const size = view === 'KANBAN' ? KANBAN_SIZE : PAGE_SIZE;
  const offset = view === 'KANBAN' ? 0 : page * PAGE_SIZE;
  const query = useQuery({
    queryKey: ['gv-tickets', view, filter, offset],
    retry: false,
    queryFn: () =>
      rpc<TicketPage>(supabase, 'teacher_class_tickets', {
        p_limit: size,
        p_offset: offset,
        p_filter: filter,
      }),
  });
  const counts = query.data?.status_counts;
  const pickFilter = (code: TicketFilter) => {
    setFilter(filter === code ? null : code);
    setPage(0);
  };
  const priorityName = useTicketPriorityNames();
  return (
    <div className="mx-auto flex max-w-6xl flex-col gap-4 p-3">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h1 className="text-h2">Hỗ trợ</h1>
        <ButtonLink to="/gv/ho-tro/tao" variant="primary" className="hidden lg:inline-flex">
          Tạo yêu cầu
        </ButtonLink>
      </div>
      <div className="flex flex-wrap items-center gap-2">
        <div role="group" aria-label="Kiểu xem" className="hidden gap-1 lg:flex">
          {(['BANG', 'KANBAN'] as const).map((v) => (
            <Button
              key={v}
              variant={view === v ? 'secondary' : 'ghost'}
              aria-pressed={view === v}
              onClick={() => setView(v)}
            >
              {v === 'BANG' ? 'Bảng' : 'Kanban'}
            </Button>
          ))}
        </div>
        <span className="grow" />
        <div role="group" aria-label="Lọc theo trạng thái" className="flex flex-wrap gap-1">
          {TICKET_FILTERS.map((f) => (
            <Button
              key={f.code}
              variant={filter === f.code ? 'secondary' : 'ghost'}
              aria-pressed={filter === f.code}
              onClick={() => pickFilter(f.code)}
            >
              {f.label}
            </Button>
          ))}
        </div>
      </div>
      <p className="text-body text-fg-muted">
        Thầy cô thấy yêu cầu mình tạo và yêu cầu gắn với lớp của mình. Ghi chú nội bộ của người xử
        lý không hiển thị.
      </p>
      {query.isPending ? (
        <Spinner />
      ) : query.isError ? (
        errorOf(query.error).code === 'HMT_TINH_NANG_TAT' ? (
          <StateView kind="forbidden" title="Phân hệ chưa bật" headingLevel={2}>
            {errorOf(query.error).message}
          </StateView>
        ) : isForbidden(query.error) ? (
          <GvForbidden />
        ) : (
          <div className="flex flex-col gap-2">
            <Alert tone="danger">{errorOf(query.error).message}</Alert>
            <div>
              <Button onClick={() => void query.refetch()}>Thử lại</Button>
            </div>
          </div>
        )
      ) : query.data.rows.length === 0 ? (
        <StateView kind="empty" title="Chưa có yêu cầu nào" headingLevel={2}>
          Yêu cầu thầy cô tạo và yêu cầu gắn với lớp thầy cô dạy sẽ hiện ở đây.
        </StateView>
      ) : (
        <>
          <p className="text-caption text-fg-muted">{query.data.total} yêu cầu</p>
          {/* Điện thoại (khung GV2-06_dt_danh_sach): danh sách thẻ, chip trạng thái thay Kanban. */}
          <ul aria-label="Yêu cầu hỗ trợ" className="flex flex-col gap-2 lg:hidden">
            {query.data.rows.map((r) => (
              <li key={r.id}>
                <TicketCard r={r} priorityName={priorityName} />
              </li>
            ))}
          </ul>
          <div className="hidden lg:block">
            {view === 'KANBAN' ? (
              <Kanban
                rows={query.data.rows}
                counts={counts}
                statuses={
                  filter
                    ? (TICKET_FILTERS.find((f) => f.code === filter)?.statuses ?? KANBAN_STATUSES)
                    : KANBAN_STATUSES
                }
                priorityName={priorityName}
              />
            ) : (
              <div className="overflow-x-auto rounded-control border border-border">
                <table aria-label="Yêu cầu hỗ trợ" className="w-full text-body">
                  <thead className="bg-surface-subtle text-left text-caption text-fg-muted">
                    <tr>
                      <th className="px-3 py-2">Mã</th>
                      <th className="px-3 py-2">Yêu cầu</th>
                      <th className="px-3 py-2">Tính chất</th>
                      <th className="px-3 py-2">Mức độ</th>
                      <th className="px-3 py-2">Lớp, buổi, học sinh</th>
                      <th className="px-3 py-2">Trạng thái</th>
                      <th className="px-3 py-2">Hạn xử lý</th>
                      <th className="px-3 py-2">Người phụ trách</th>
                    </tr>
                  </thead>
                  <tbody>
                    {query.data.rows.map((r) => (
                      <tr key={r.id} className="border-t border-border align-top">
                        <td className="px-3 py-2 font-semibold whitespace-nowrap">
                          <Link
                            to={`/gv/ho-tro/${r.id}`}
                            className="text-link underline-offset-2 hover:underline"
                          >
                            {r.code}
                          </Link>
                        </td>
                        <td className="px-3 py-2">
                          <p>{r.title}</p>
                          {categoryPath(r) && (
                            <p className="text-caption text-fg-muted">{categoryPath(r)}</p>
                          )}
                        </td>
                        <td className="px-3 py-2">
                          {r.nature_code ? natureText(r.nature_code) : MUTED}
                        </td>
                        <td className="px-3 py-2">
                          {r.priority_code === 'KHAN' ? (
                            <Tag tone="danger">{priorityName(r.priority_code)}</Tag>
                          ) : (
                            priorityName(r.priority_code)
                          )}
                        </td>
                        <td className="px-3 py-2">{scopeText(r) ?? MUTED}</td>
                        <td className="px-3 py-2">
                          <Tag tone="neutral">{statusName(r.status_code)}</Tag>
                        </td>
                        <td className="px-3 py-2 whitespace-nowrap">
                          <p>{r.resolve_due_at ? formatDateTime(r.resolve_due_at) : MUTED}</p>
                          {r.sla_state === 'QUA_HAN' && <Tag tone="danger">Quá hạn</Tag>}
                          {r.sla_state === 'SAP_QUA_HAN' && <Tag tone="warning">Sắp quá hạn</Tag>}
                        </td>
                        <td className="px-3 py-2">{r.assignee_name ?? MUTED}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </div>
          <p className="text-caption text-fg-muted">
            {view === 'KANBAN' &&
              'Không kéo thả: trạng thái do người phụ trách đổi, thầy cô chỉ phản hồi và xác nhận «Đã ổn». '}
            Hạn xử lý theo nhóm con. Gần hết hạn thì hiện «Sắp quá hạn», quá hạn thì hiện «Quá hạn».
            Bảy trạng thái: Mới, Đã giao, Đang xử lý, Chờ thông tin, Đã xử lý, Đã đóng, Đã huỷ.
          </p>
        </>
      )}
      {view === 'BANG' && query.data && query.data.total > PAGE_SIZE && (
        <div className="flex items-center gap-2">
          <Button disabled={page === 0} onClick={() => setPage(page - 1)}>
            Trang trước
          </Button>
          <span className="text-caption text-fg-muted">
            {page * PAGE_SIZE + 1}–{Math.min((page + 1) * PAGE_SIZE, query.data.total)} /{' '}
            {query.data.total}
          </span>
          <Button
            disabled={(page + 1) * PAGE_SIZE >= query.data.total}
            onClick={() => setPage(page + 1)}
          >
            Trang sau
          </Button>
        </div>
      )}
      <div className="lg:hidden">
        <StickyActionBar stacked>
          <ButtonLink to="/gv/ho-tro/tao" variant="primary" fullWidth>
            Tạo yêu cầu
          </ButtonLink>
        </StickyActionBar>
      </div>
    </div>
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
                Còn {total - items.length} yêu cầu, xem ở dạng Bảng.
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
