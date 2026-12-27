// GV10 Lớp của tôi (cổng giáo viên, ưu tiên laptop; dưới 640px bảng tự thành thẻ): lớp của mình với buổi, sĩ số, chuyên cần, vai, trạng thái.
// Máy chủ quyết lớp nào hiện và tính mọi số (app.teacher_my_classes, R-GV-08, R-GV-26). Mặc định ẩn lớp đã kết thúc. Bấm lớp → Chi tiết lớp.
// Khuôn danh sách chung K03 (tìm, Filters, Group By, Favorites; Danh sách và Dạng thẻ, điện thoại chỉ Danh sách). Ba thẻ số đầu trang theo canvas 13/12.
import { classSizeText } from '../lop/classLabels';
import { useMemo } from 'react';
import {
  isPlainObject,
  useListMemory,
  useRememberedListState,
  useRememberedView,
} from '../../list/listMemory';
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { Link, useNavigate } from 'react-router';
import { ListScreen } from '../../list/ListScreen';
import type { ColumnDef, ListState } from '../../list/types';
import { errorOf, rpc, useDb, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { Tag } from '../../ui/Data';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { ClassCards } from './ClassCards';
import { ClassStats } from './ClassStats';
import {
  attendanceText,
  sessionPercent,
  className,
  progressText,
  roleText,
  slotPreview,
  stateTag,
  type MyClass,
} from './classesLogic';
import {
  classGroupTree,
  classListConfig,
  classListParams,
  groupByOf,
  type ClassListResult,
  type ClassListRow,
  type ClassStatsValue,
} from './classesList';
import { singleChoice } from './listChoice';
import { useCatalogOptions } from './useCatalogOptions';
import { Button, IconButton } from '../../ui/Button';
import { Icon } from '../../ui/icons';
import { Spinner, StateView } from '../../ui/Feedback';
import { buttonClass } from '../../ui/buttonClass';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';

const classPath = (c: MyClass) => `/gv/lop/${c.class_id}`;

const COLUMNS: ColumnDef<ClassListRow>[] = [
  {
    key: 'class',
    label: 'Lớp',
    primary: true,
    locked: true,
    render: (c) => (
      <div className="flex items-stretch gap-2.5 py-1">
        {/* Vạch màu bên trái (artifact GV10): cam khi lớp đang học, xám khi không. */}
        <span
          aria-hidden="true"
          className={`w-1 shrink-0 rounded-full ${c.state === 'DANG_HOC' ? 'bg-brand-600' : 'bg-border-strong'}`}
        />
        <div>
          <Link
            to={classPath(c)}
            className="font-semibold text-fg underline-offset-2 hover:underline"
          >
            {c.class_name ?? c.subject_name ?? c.class_code}
          </Link>
          {c.grade_name && <span className="text-caption text-fg-muted"> · {c.grade_name}</span>}
          {/* Mã lớp KHÔNG bao giờ bẻ giữa mã (Chat 05:40 15/12: thang chữ #1393 làm «…-A-» / «001» xuống hai dòng). */}
          <div className="text-caption whitespace-nowrap text-fg-muted">{c.class_code}</div>
        </div>
      </div>
    ),
  },
  { key: 'subject', label: 'Môn', defaultVisible: false, render: (c) => c.subject_name ?? '—' },
  { key: 'grade', label: 'Khối', defaultVisible: false, render: (c) => c.grade_name ?? '—' },
  {
    key: 'branch',
    label: 'Cơ sở',
    // Tên cơ sở một dòng («Mỹ Đình», không «Mỹ / Đình»): Chat 05:40 15/12.
    render: (c) => <span className="whitespace-nowrap">{c.branch_name ?? '—'}</span>,
  },
  {
    key: 'slots',
    label: 'Lịch cố định',
    render: (c) =>
      c.slots.length === 0
        ? '—'
        : slotPreview(c).map((line) => {
            // Hai dòng như artifact: dòng trên các thứ, dòng dưới giờ («T2, T4 08:30–10:00»).
            const cut = line.lastIndexOf(' ');
            return (
              <div key={line} className="tabular whitespace-nowrap">
                {cut > 0 && /\d/.test(line.slice(cut)) ? (
                  <>
                    <div>{line.slice(0, cut)}</div>
                    <div className="text-caption text-fg-muted">{line.slice(cut + 1)}</div>
                  </>
                ) : (
                  line
                )}
              </div>
            );
          }),
  },
  {
    key: 'progress',
    label: 'Tiến độ',
    render: (c) => (
      <div className="flex min-w-28 flex-col gap-1">
        <span className="tabular">{progressText(c)} buổi</span>
        <span aria-hidden="true" className="h-1.5 overflow-hidden rounded-full bg-border">
          <span
            className="block h-full rounded-full bg-brand-600"
            style={{ width: `${sessionPercent(c)}%` }}
          />
        </span>
      </div>
    ),
  },
  {
    key: 'students',
    label: 'Sĩ số',
    numeric: true,
    render: (c) => classSizeText(c.student_count, c.on_hold_count, 0, 'em'),
  },
  {
    key: 'attendance',
    label: 'Chuyên cần',
    numeric: true,
    render: (c) => (
      <span className="inline-flex items-center gap-1.5">
        {c.attendance.rate !== null && (
          <span aria-hidden="true" className="size-1.5 rounded-full bg-success-solid" />
        )}
        {attendanceText(c)}
      </span>
    ),
  },
  {
    key: 'role',
    label: 'Vai trò',
    render: (c) => (
      <Tag tone={c.my_role === 'GIAO_VIEN' ? 'info' : 'neutral'}>{roleText(c.my_role)}</Tag>
    ),
  },
  {
    key: 'state',
    label: 'Trạng thái',
    render: (c) => {
      const t = stateTag(c.state);
      return (
        <Tag tone={t.tone} icon={t.icon}>
          {t.label}
        </Tag>
      );
    },
  },
  {
    key: 'open',
    label: '',
    render: (c) => (
      <Link
        to={classPath(c)}
        className={buttonClass({
          variant: 'secondary',
          size: 'sm',
          className: c.state === 'DANG_HOC' ? 'border-action text-brand-700' : '',
        })}
      >
        {c.state === 'DANG_HOC' && <Icon name="arrowRight" />}
        {c.state === 'DANG_HOC' ? 'Vào lớp' : 'Xem chi tiết'}
        <span className="sr-only"> {className(c)}</span>
      </Link>
    ),
  },
];

const EMPTY_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

/** GV10c: chip lọc «Tất cả · Đang học · Chưa khai giảng» kèm số lớp (số do máy chủ đếm, app.teacher_classes_overview). */
function StateChips({
  stats,
  value,
  onChange,
}: {
  stats: ClassStatsValue;
  value: string;
  onChange: (code: string) => void;
}) {
  const chips = [
    { code: '', label: 'Tất cả', n: stats.classes },
    { code: 'DANG_HOC', label: 'Đang học', n: stats.active },
    { code: 'CHUA_KHAI_GIANG', label: 'Chưa khai giảng', n: stats.classes - stats.active },
  ];
  return (
    <div role="group" aria-label="Lọc theo trạng thái lớp" className="flex flex-wrap gap-2">
      {chips.map((c) => (
        <Button
          key={c.code}
          aria-pressed={value === c.code}
          variant={value === c.code ? 'primary' : 'secondary'}
          onClick={() => onChange(c.code)}
        >
          {c.label} ({c.n})
        </Button>
      ))}
    </div>
  );
}

export function TeacherClassesPage() {
  const supabase = useDb();
  const navigate = useNavigate();
  const narrow = useMedia(NARROW_TABLE);
  const pageSize = useIntSetting('list_page_size_default');
  const subjects = useCatalogOptions('SUBJECT');
  const grades = useCatalogOptions('GRADE');
  const [state, setState] = useRememberedListState(EMPTY_STATE);
  const [chosen, setView] = useRememberedView('list');
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  // Dạng thẻ (kiểu «kanban» của khuôn) không có trên điện thoại: ở đó danh sách đã là thẻ.
  const cardView = chosen === 'kanban' && !narrow;
  const search = useDebounced(state.search);
  const params = classListParams(state, search, false);
  // Đổi bộ lọc thì về trang đầu.
  const pagingKey = JSON.stringify(params);
  const page = paging.key === pagingKey ? paging.page : 0;
  const offset = page * (pageSize ?? 0);
  const classes = useQuery({
    queryKey: ['gv-classes', params, offset, pageSize],
    queryFn: () =>
      rpc<ClassListResult>(supabase, 'teacher_my_classes', {
        ...params,
        p_limit: pageSize,
        p_offset: offset,
      }),
    enabled: Boolean(pageSize),
    placeholderData: keepPreviousData,
    refetchOnWindowFocus: true,
  });
  // Ba thẻ số đầu trang: một lời gọi riêng, số do máy chủ tính (mig 846); lỗi thì chỉ ẩn ba thẻ, danh sách vẫn dùng được.
  const overview = useQuery({
    queryKey: ['gv-classes-overview'],
    retry: false,
    queryFn: () => rpc<ClassStatsValue>(supabase, 'teacher_classes_overview'),
    refetchOnWindowFocus: true,
  });
  const config = useMemo(() => {
    const base = classListConfig(COLUMNS, subjects, grades);
    return narrow ? { ...base, views: ['list' as const] } : base;
  }, [subjects, grades, narrow]);

  const rows = classes.data?.rows ?? [];
  const total = classes.data?.total ?? 0;
  const groupBy = groupByOf(state, false);
  const forbidden = classes.isError && isForbidden(classes.error);
  if (forbidden)
    return (
      <div className="flex flex-col gap-4">
        <h1 className="text-h2">Lớp của tôi</h1>
        <GvForbidden kind="generic" />
      </div>
    );
  const loading = classes.isPending || classes.isPlaceholderData;
  // GV10b: tải lần đầu và lỗi tải có màn riêng theo artifact (không dùng thông báo chung của khuôn danh sách).
  if (classes.isError && !classes.data)
    return (
      <div className="flex flex-col gap-4">
        <h1 className="font-display text-h2">Lớp của tôi</h1>
        <div className="rounded-box border border-border bg-surface">
          <StateView
            kind="error"
            title="Không thể tải danh sách lớp"
            headingLevel={2}
            actions={
              <Button variant="primary" onClick={() => void classes.refetch()}>
                Thử lại
              </Button>
            }
          >
            Kiểm tra kết nối mạng rồi thử lại.
          </StateView>
        </div>
      </div>
    );
  if (classes.isPending)
    return (
      <div className="flex flex-col gap-4">
        <h1 className="font-display text-h2">Lớp của tôi</h1>
        <div className="rounded-box border border-border bg-surface py-10">
          <Spinner label="Đang tải danh sách lớp…" />
        </div>
      </div>
    );
  return (
    <div className="flex flex-col gap-4" data-fit-root="page">
      <header className="flex items-center gap-3 lg:pr-80">
        <span
          aria-hidden="true"
          className="flex size-12 shrink-0 items-center justify-center rounded-card bg-brand-50 text-brand-600"
        >
          <Icon name="classes" size={24} />
        </span>
        <div>
          <h1 className="font-display text-h1">Lớp của tôi</h1>
          <p className="text-fg-muted">Các lớp bạn được phân công giảng dạy</p>
        </div>
      </header>
      {overview.data && !cardView && <ClassStats stats={overview.data} />}
      {overview.data && cardView && (
        <StateChips
          stats={overview.data}
          value={state.quick.state?.[0] ?? ''}
          onChange={(code) =>
            setState({ ...state, quick: { ...state.quick, state: code === '' ? [] : [code] } })
          }
        />
      )}
      <ListScreen<ClassListRow>
        config={config}
        state={state}
        onStateChange={(next) => setState(singleChoice(state, next))}
        view={cardView ? 'kanban' : 'list'}
        viewLabels={{ kanban: 'Dạng thẻ' }}
        viewIcons={{ kanban: 'viewGrid' }}
        inlineFilters
        hideTitle
        onViewChange={setView}
        rows={rows}
        rowKey={(c) => c.class_id}
        rowLabel={(c) => c.class_code}
        loading={loading}
        error={classes.isError ? errorOf(classes.error).message : null}
        onRetry={() => void classes.refetch()}
        onRowClick={(c) => void navigate(classPath(c))}
        groupTree={
          groupBy && !cardView && classes.data ? classGroupTree(groupBy, classes.data) : undefined
        }
        groupsOpenByDefault
        cards={narrow && rows.length > 0 && !loading ? <ClassCards rows={rows} /> : undefined}
        hideColumns={narrow}
        kanban={<ClassCards rows={rows} grid />}
        emptyMessage={{
          title: 'Bạn chưa được phân công lớp nào',
          hint: 'Liên hệ quản lý cơ sở để được phân công lớp giảng dạy. Lớp đã kết thúc đang được ẩn: chọn «Hiện cả lớp đã kết thúc» ở Filters để xem.',
          action: { label: 'Gửi yêu cầu hỗ trợ', onClick: () => void navigate('/gv/ho-tro/tao') },
        }}
      />
      {/* Chân bảng theo artifact GV10: «Hiển thị 1 – N / N lớp» và ghi chú lớp không mở buổi; phân trang chỉ hiện khi còn trang khác. */}
      {rows.length > 0 && !cardView && (
        <div className="flex flex-wrap items-center justify-between gap-2 text-body text-fg-muted">
          <span className="tabular flex items-center gap-1" aria-live="polite">
            Hiển thị {offset + 1} – {offset + rows.length} / {total} lớp
            {page > 0 && (
              <IconButton
                icon="chevronLeft"
                label="Trang trước"
                onClick={() => setPaging({ key: pagingKey, page: page - 1 })}
              />
            )}
            {offset + rows.length < total && (
              <IconButton
                icon="chevronRight"
                label="Trang sau"
                onClick={() => setPaging({ key: pagingKey, page: page + 1 })}
              />
            )}
          </span>
          <span>Lớp tạm nghỉ vẫn xem được, không mở buổi.</span>
        </div>
      )}
    </div>
  );
}
