// GV2-05 Lớp học (cổng giáo viên, ưu tiên laptop; dưới 640px bảng tự thành thẻ): lớp của mình với buổi, sĩ số, chuyên cần, vai, trạng thái.
// Máy chủ quyết lớp nào hiện và tính mọi số (app.teacher_my_classes, R-GV-08, R-GV-26). Mặc định ẩn lớp đã kết thúc. Bấm lớp → Chi tiết lớp.
// Khuôn danh sách chung K03 (tìm, Filters, Group By, Favorites; Danh sách và Kanban chỉ xem, điện thoại chỉ Danh sách).
import { useId, useMemo, useState } from 'react';
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { Link, useNavigate } from 'react-router';
import { KanbanBoard } from '../../list/Kanban';
import { ListScreen } from '../../list/ListScreen';
import type { ColumnDef, ListState, ViewMode } from '../../list/types';
import { errorOf, rpc, useDb, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { Code, Tag } from '../../ui/Data';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { ClassCards } from './ClassCards';
import {
  attendanceText,
  className,
  progressText,
  roleText,
  slotPreview,
  stateTag,
  type MyClass,
} from './classesLogic';
import {
  classGroupTree,
  classKanbanColumns,
  classListConfig,
  classListParams,
  groupByOf,
  type ClassListResult,
  type ClassListRow,
} from './classesList';
import { singleChoice } from './listChoice';
import { useCatalogOptions } from './useCatalogOptions';
import { Button } from '../../ui/Button';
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
      <div className="py-1">
        <Link
          to={classPath(c)}
          className="font-semibold text-fg underline-offset-2 hover:underline"
        >
          {className(c)}
        </Link>
        <div>
          <Code>{c.class_code}</Code>
        </div>
      </div>
    ),
  },
  { key: 'subject', label: 'Môn', render: (c) => c.subject_name ?? '—' },
  { key: 'grade', label: 'Khối', render: (c) => c.grade_name ?? '—' },
  { key: 'branch', label: 'Cơ sở', render: (c) => c.branch_name ?? '—' },
  {
    key: 'slots',
    label: 'Lịch cố định',
    render: (c) =>
      c.slots.length === 0
        ? '—'
        : slotPreview(c).map((line) => (
            <div key={line} className="tabular whitespace-nowrap">
              {line}
            </div>
          )),
  },
  { key: 'progress', label: 'Buổi', numeric: true, render: progressText },
  { key: 'students', label: 'Sĩ số', numeric: true, render: (c) => `${c.student_count} em` },
  { key: 'attendance', label: 'Chuyên cần', numeric: true, render: attendanceText },
  { key: 'role', label: 'Vai của tôi', render: (c) => roleText(c.my_role) },
  {
    key: 'state',
    label: 'Trạng thái lớp',
    render: (c) => {
      const t = stateTag(c.state);
      return (
        <Tag tone={t.tone} icon={t.icon}>
          {t.label}
        </Tag>
      );
    },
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

/** Chú thích của bảng Lớp học, gập sau nút «?» (B5). */
function ClassListHelp() {
  const [open, setOpen] = useState(false);
  const id = useId();
  return (
    <div className="flex flex-wrap items-center gap-2">
      <Button
        size="sm"
        aria-label="Chú thích bảng Lớp học"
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
  // Kanban không có trên điện thoại (khung GV2).
  const kanban = chosen === 'kanban' && !narrow;
  const search = useDebounced(state.search);
  const params = classListParams(state, search, kanban);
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
  const config = useMemo(() => {
    const base = classListConfig(COLUMNS, subjects, grades);
    return narrow ? { ...base, views: ['list' as const] } : base;
  }, [subjects, grades, narrow]);

  const rows = classes.data?.rows ?? [];
  const total = classes.data?.total ?? 0;
  const groupBy = groupByOf(state, kanban);
  const forbidden = classes.isError && isForbidden(classes.error);
  if (forbidden)
    return (
      <div className="flex flex-col gap-4">
        <h1 className="text-h2">Lớp học</h1>
        <GvForbidden kind="generic" />
      </div>
    );
  const loading = classes.isPending || classes.isPlaceholderData;
  return (
    <ListScreen<ClassListRow>
      config={config}
      state={state}
      onStateChange={(next) => setState(singleChoice(state, next))}
      view={kanban ? 'kanban' : 'list'}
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
        groupBy && !kanban && classes.data ? classGroupTree(groupBy, classes.data) : undefined
      }
      groupsOpenByDefault
      cards={narrow && rows.length > 0 && !loading ? <ClassCards rows={rows} /> : undefined}
      hideColumns={narrow}
      kanban={
        <KanbanBoard
          readOnly
          columns={classes.data && groupBy ? classKanbanColumns(groupBy, classes.data) : []}
          cardKey={(c) => c.class_id}
          cardLabel={(c) => c.class_code}
          renderCard={(c) => <KanbanClassCard row={c} />}
          note="Kanban chỉ xem. Cột theo trường đang Group By; số đầu cột đếm cả lớp ở trang khác."
        />
      }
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
        title: 'Không có lớp đang dạy',
        hint: 'Lớp đã kết thúc đang được ẩn. Chọn «Hiện cả lớp đã kết thúc» ở Filters để xem.',
      }}
    />
  );
}

function KanbanClassCard({ row: c }: { row: ClassListRow }) {
  return (
    <div className="flex flex-col gap-1">
      <Link
        to={classPath(c)}
        draggable={false}
        className="font-semibold text-fg underline-offset-2 hover:underline"
      >
        {className(c)}
      </Link>
      <Code>{c.class_code}</Code>
      <p className="text-caption tabular text-fg-muted">
        Buổi {progressText(c)} · {c.student_count} em · Chuyên cần {attendanceText(c)}
      </p>
      <p className="text-caption text-fg-muted">{roleText(c.my_role)}</p>
    </div>
  );
}
