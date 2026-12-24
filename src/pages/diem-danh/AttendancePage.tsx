// Màn «Điểm danh» (BUOI-11, R-DD-07, anh Trường 28/11): MỘT bảng khuôn K03, mỗi dòng một học sinh trong một buổi. Xem cần Buổi học · Xem,
// ghi cần Điểm danh · Sửa. Không theo công tắc DIEM_DANH_TRONG_NGAY. Lọc, nhóm, phân trang ở máy chủ.
import { withViewBranch } from '../../nav/viewBranch';
import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { useMemo, useState } from 'react';
import { isPlainObject, useListMemory, useRememberedListState } from '../../list/listMemory';
import { errorOf, useIntSetting } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { useDebounced } from '../../lib/useDebounced';
import { vnDayBounds } from '../../lib/vnDay';
import { listForbiddenOf } from '../../list/forbiddenSpec';
import { ListScreen } from '../../list/ListScreen';
import type { ListState } from '../../list/types';
import { useAccess } from '../../nav/AccessContext';
import { Button } from '../../ui/Button';
import { BulkActionBar } from '../../ui/Data';
import { Alert } from '../../ui/Feedback';
import { cn } from '../../ui/cn';
import { useToast } from '../../ui/toastContext';
import { useLeadCatalogs } from '../lead/useCatalogs';
import { buildAttendanceConfig, COLUMN_KEYS, DEFAULT_GROUP } from './attendanceConfig';
import {
  attendanceFilters,
  boardGroups,
  classGroupLabel,
  rowKey,
  toggleQuick,
} from './attendanceLogic';
import { useBoard, useBulkOps, useVisibleNotes } from './useAttendanceData';

const INITIAL: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: DEFAULT_GROUP,
  columns: COLUMN_KEYS,
  dateField: 'session_date',
  datePreset: 'today',
};

/** Số đếm dưới thanh công cụ; số có mã lọc nhanh thì bấm được để lọc. */
const COUNTS = [
  ['Có mặt', 'present', null],
  ['Đi muộn', 'late', 'DI_MUON'],
  ['Vắng', 'absent', 'VANG'],
  ['Chưa điểm danh', 'unmarked', 'CHUA_DIEM_DANH'],
  ['Lệch', 'mismatch', 'LECH'],
  ['Chưa vào lớp', 'not_in_class', 'CHUA_VAO_LOP'],
] as const;

export function AttendancePage() {
  const access = useAccess();
  const toast = useToast();
  const catalogs = useLeadCatalogs();
  const pageSize = useIntSetting('list_page_size_default');
  const canEdit = access.can('ATTENDANCE', 'SUA');
  const today = vnDayBounds().dateKey;
  const [state, setState] = useRememberedListState(INITIAL);
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const bulk = useBulkOps();

  // Ô tìm chờ người dùng gõ xong mới gửi máy chủ.
  const search = useDebounced(state.search);
  // UX-K02: ô «Cơ sở đang xem» ở thanh trên là phạm vi của bảng (đổi ô thì bảng đổi theo), như Lead, Lớp, Ghi danh.
  // Trước đây ô trên chỉ được chép một lần vào bộ lọc lúc mở màn, đổi ô sau đó bảng không theo.
  const viewBranch = access.branchFilter;
  const filters = withViewBranch(attendanceFilters({ ...state, search }, today), viewBranch);
  // Đổi bộ lọc thì về trang đầu.
  const pagingKey = JSON.stringify(filters);
  const page = paging.key === pagingKey ? paging.page : 0;
  const offset = page * (pageSize ?? 0);
  const board = useBoard(filters, offset, pageSize);
  const statuses = catalogs.options('ATTENDANCE_STATUS');
  const reasons = catalogs.options('ATTENDANCE_CONTACT_REASON');
  const data = board.data;
  const boardRows = data?.rows ?? [];
  const notes = useVisibleNotes([...new Set(boardRows.map((r) => r.session_id))].sort());
  const rows = boardRows.map((r) => ({
    ...r,
    ops_visible_note: notes.data && (notes.data.get(rowKey(r)) ?? null),
  }));
  const total = data?.total ?? 0;
  const branchOptions = access.viewableBranches.map((b) => ({
    value: b.id,
    label: `${b.code} ${b.name}`,
  }));
  // Lựa chọn Lớp, Giáo viên, Phụ trách do máy chủ trả theo khoảng ngày và cơ sở đang xem.
  const classOptions = (data?.classes ?? []).map((c) => ({ value: c.id, label: c.code }));
  const teacherOptions = (data?.teachers ?? []).map((t) => ({ value: t.id, label: t.name }));
  const ownerOptions = (data?.owners ?? []).map((o) => ({ value: o.id, label: o.name }));
  const optionsKey = JSON.stringify([classOptions, teacherOptions, ownerOptions, branchOptions]);
  const groupKey = state.group.join(',');
  const multiDay = filters.from !== filters.to;
  const config = useMemo(
    () =>
      buildAttendanceConfig({
        statuses,
        reasons,
        canEdit,
        filters: {
          branches: branchOptions,
          classes: classOptions,
          teachers: teacherOptions,
          owners: ownerOptions,
        },
        groupBy: state.group,
        multiDay,
      }),
    // eslint-disable-next-line react-hooks/exhaustive-deps -- danh sách lựa chọn so theo nội dung (optionsKey)
    [statuses, reasons, canEdit, optionsKey, groupKey, multiDay],
  );
  // Chỉ gán cho dòng còn trên trang và buổi chưa khoá.
  const chosen = rows.filter((r) => !r.locked && selected.has(rowKey(r)));
  const groupLabel = (field: string, key: string) => {
    if (field === 'date') return formatDate(key);
    if (field === 'class' && key !== '') return classGroupLabel(rows, key);
    // Lớp chưa giao người phụ trách: cùng chữ với cột Phụ trách.
    if (field === 'cskh' && key === '') return 'Chưa giao';
    return key === '' ? 'Chưa có' : key;
  };
  const quickOn = state.quick.quick ?? [];

  async function assign(status: string) {
    try {
      await bulk.mutateAsync(
        chosen.map((r) => ({
          session_id: r.session_id,
          student_id: r.student_id,
          status_code: status,
        })),
      );
      setSelected(new Set());
    } catch (e) {
      toast({ tone: 'danger', title: errorOf(e).message });
    }
  }

  const toolbar = (
    <div className="flex flex-col gap-2">
      <ViewBranchChip branchId={viewBranch} />
      {notes.isError && (
        <Alert tone="danger">Không tải được ghi chú gửi giáo viên. Bấm Làm mới để thử lại.</Alert>
      )}
      {data && (
        <div role="group" aria-label="Số đếm" className="flex flex-wrap gap-x-2 gap-y-1 text-body">
          {COUNTS.map(([label, field, code]) => {
            const value = data.summary[field];
            const body = (
              <>
                <span className="text-caption text-fg-muted">{label}</span>
                <span className="tabular font-semibold">{value}</span>
              </>
            );
            return code ? (
              <button
                key={label}
                type="button"
                aria-pressed={quickOn.includes(code)}
                title={`Lọc: ${label}`}
                onClick={() => setState(toggleQuick(state, code))}
                className={cn(
                  'focus-ring flex items-baseline gap-1 rounded-control px-2 py-1 hover:bg-hover',
                  quickOn.includes(code) && 'bg-selected text-on-selected',
                )}
              >
                {body}
              </button>
            ) : (
              <div key={label} className="flex items-baseline gap-1 px-2 py-1">
                {body}
              </div>
            );
          })}
        </div>
      )}
    </div>
  );

  return (
    <ListScreen
      config={config}
      state={state}
      onStateChange={setState}
      view="list"
      onViewChange={() => undefined}
      rows={rows}
      rowKey={rowKey}
      rowLabel={(r) => `${r.student_name} ${r.class_code}`}
      loading={board.isPending}
      error={board.isError ? errorOf(board.error).message : null}
      forbidden={listForbiddenOf(board.error, 'điểm danh', 'Đào tạo')}
      onRetry={() => void board.refetch()}
      onRefresh={() => Promise.all([board.refetch(), notes.refetch()])}
      belowToolbar={toolbar}
      groupTree={
        state.group.length > 0
          ? boardGroups(rows, data?.groups ?? [], state.group, groupLabel)
          : undefined
      }
      groupsOpenByDefault
      selected={canEdit ? selected : undefined}
      onSelectedChange={canEdit ? setSelected : undefined}
      bulk={
        canEdit ? (
          <BulkActionBar count={chosen.length} onClear={() => setSelected(new Set())}>
            <span className="text-caption">Gán cùng lúc:</span>
            {statuses.map((s) => (
              <Button
                key={s.value}
                loading={bulk.isPending && bulk.variables?.[0]?.status_code === s.value}
                disabled={bulk.isPending}
                onClick={() => void assign(s.value)}
              >
                {s.label}
              </Button>
            ))}
          </BulkActionBar>
        ) : undefined
      }
      emptyMessage={{
        title: 'Không có dòng nào khớp',
        hint: 'Đổi khoảng ngày hoặc bỏ bớt bộ lọc.',
      }}
      pager={
        total > 0
          ? {
              from: offset + 1,
              to: offset + rows.length,
              total,
              ...(page > 0 ? { onPrev: () => setPaging({ key: pagingKey, page: page - 1 }) } : {}),
              ...(offset + rows.length < total
                ? { onNext: () => setPaging({ key: pagingKey, page: page + 1 }) }
                : {}),
            }
          : undefined
      }
    />
  );
}
