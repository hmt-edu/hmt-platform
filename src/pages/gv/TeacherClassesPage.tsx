// GV10 Lớp của tôi (cổng giáo viên, ưu tiên laptop; dưới 640px bảng tự thành thẻ): lớp của mình với buổi, sĩ số, chuyên cần, vai, trạng thái.
// Máy chủ quyết lớp nào hiện và tính mọi số (app.teacher_my_classes, R-GV-08, R-GV-26). Mặc định ẩn lớp đã kết thúc. Bấm lớp → Chi tiết lớp.
// Khuôn danh sách chung K03 (tìm, Filters, Group By, Favorites; Danh sách và Dạng thẻ, điện thoại chỉ Danh sách). Ba thẻ số đầu trang theo canvas 13/12.
import { useId, useMemo, useState } from 'react';
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { Link, useNavigate } from 'react-router';
import { ListScreen } from '../../list/ListScreen';
import type { ColumnDef, ListState, ViewMode } from '../../list/types';
import { errorOf, rpc, useDb, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { Code, Tag } from '../../ui/Data';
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
import { Button } from '../../ui/Button';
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
            {c.subject_name ?? c.class_code}
          </Link>
          {c.subject_name && c.grade_name && (
            <span className="text-caption text-fg-muted"> · {c.grade_name}</span>
          )}
          <div>
            <Code>{c.class_code}</Code>
          </div>
        </div>
      </div>
    ),
  },
  { key: 'subject', label: 'Môn', defaultVisible: false, render: (c) => c.subject_name ?? '—' },
  { key: 'grade', label: 'Khối', defaultVisible: false, render: (c) => c.grade_name ?? '—' },
  { key: 'branch', label: 'Cơ sở', render: (c) => c.branch_name ?? '—' },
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
  { key: 'students', label: 'Sĩ số', numeric: true, render: (c) => `${c.student_count} em` },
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
          className: c.state === 'DANG_HOC' ? 'border-action text-link' : '',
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

/** Chú thích của bảng Lớp của tôi, gập sau nút «?» (B5). */
function ClassListHelp() {
  const [open, setOpen] = useState(false);
  const id = useId();
  return (
    <div className="flex flex-wrap items-center gap-2">
      <Button
        size="sm"
        aria-label="Chú thích bảng Lớp của tôi"
        aria-expanded={open}
        aria-controls={id}
        onClick={() => setOpen(!open)}
      >
        ?
      </Button>
      <p id={id} hidden={!open} className="text-caption text-fg-muted">
        Chuyên cần là tỷ lệ có mặt (kể cả đi muộn) của cả lớp. Bấm tên lớp để mở chi tiết.
      </p>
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
  const [state, setState] = useState<ListState>(EMPTY_STATE);
  const [chosen, setView] = useState<ViewMode>('list');
  const [paging, setPaging] = useState({ key: '', page: 0 });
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
    <div className="flex flex-col gap-4">
      <header>
        <h1 className="font-display text-h2">Lớp của tôi</h1>
        <p className="text-fg-muted">Các lớp bạn được phân công giảng dạy</p>
      </header>
      {overview.data && <ClassStats stats={overview.data} />}
      <ListScreen<ClassListRow>
        config={config}
        state={state}
        onStateChange={(next) => setState(singleChoice(state, next))}
        view={cardView ? 'kanban' : 'list'}
        viewLabels={{ kanban: 'Dạng thẻ' }}
        hideTitle
        onViewChange={setView}
        rows={rows}
        rowKey={(c) => c.class_id}
        rowLabel={(c) => c.class_code}
        loading={loading}
        error={classes.isError ? errorOf(classes.error).message : null}
        onRetry={() => void classes.refetch()}
        onRefresh={() => classes.refetch()}
        onRowClick={(c) => void navigate(classPath(c))}
        groupTree={
          groupBy && !cardView && classes.data ? classGroupTree(groupBy, classes.data) : undefined
        }
        groupsOpenByDefault
        cards={narrow && rows.length > 0 && !loading ? <ClassCards rows={rows} /> : undefined}
        hideColumns={narrow}
        kanban={<ClassCards rows={rows} grid />}
        belowToolbar={
          // UX LH-5: bỏ link «Ticket của lớp tôi» (khung GV2-05_danh_sach_lop không có); cùng trang ở mục «Hỗ trợ» trên menu.
          <ClassListHelp />
        }
        pager={{
          from: total === 0 ? 0 : offset + 1,
          to: offset + rows.length,
          total,
          ...(page > 0 ? { onPrev: () => setPaging({ key: pagingKey, page: page - 1 }) } : {}),
          ...(offset + rows.length < total
            ? { onNext: () => setPaging({ key: pagingKey, page: page + 1 }) }
            : {}),
        }}
        emptyMessage={{
          title: 'Bạn chưa được phân công lớp nào',
          hint: 'Liên hệ quản lý cơ sở để được phân công lớp giảng dạy. Lớp đã kết thúc đang được ẩn: chọn «Hiện cả lớp đã kết thúc» ở Filters để xem.',
          action: { label: 'Gửi yêu cầu hỗ trợ', onClick: () => void navigate('/gv/ho-tro/tao') },
        }}
      />
    </div>
  );
}
