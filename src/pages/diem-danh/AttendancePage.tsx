// Màn «Điểm danh» (BUOI-11, R-DD-07, anh Trường 28/11): MỘT bảng khuôn K03, mỗi dòng một học sinh trong một buổi. Xem cần Buổi học · Xem,
// ghi cần Điểm danh · Sửa. Không theo công tắc DIEM_DANH_TRONG_NGAY. Lọc, nhóm, phân trang ở máy chủ.
import { useMemo, useState } from 'react';
import { errorOf, useIntSetting } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { useDebounced } from '../../lib/useDebounced';
import { vnDayBounds } from '../../lib/vnDay';
import { listForbiddenOf } from '../../list/forbiddenSpec';
import { ListScreen } from '../../list/ListScreen';
import type { ListState } from '../../list/types';
import { useAccess } from '../../nav/AccessContext';
import { AttendanceLegend } from '../../ui/AttendanceStatus';
import { Button } from '../../ui/Button';
import { BulkActionBar } from '../../ui/Data';
import { cn } from '../../ui/cn';
import { useToast } from '../../ui/toastContext';
import { useLeadCatalogs } from '../lead/useCatalogs';
import { buildAttendanceConfig, COLUMN_KEYS } from './attendanceConfig';
import {
  activePreset,
  attendanceFilters,
  boardGroups,
  classGroupLabel,
  PRESETS,
  presetDateKey,
  rowKey,
  toggleQuick,
} from './attendanceLogic';
import { useBoard, useBulkOps } from './useAttendanceData';

const INITIAL: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: ['date', 'class'],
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
  // Mặc định lọc theo cơ sở đang chọn ở thanh trên (như trước).
  const [state, setState] = useState<ListState>(() =>
    access.selectedBranch !== 'all'
      ? {
          ...INITIAL,
          conditions: [{ id: 'branch', field: 'branch', op: 'eq', value: access.selectedBranch }],
        }
      : INITIAL,
  );
  const [paging, setPaging] = useState({ key: '', page: 0 });
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const bulk = useBulkOps();

  // Ô tìm chờ người dùng gõ xong mới gửi máy chủ.
  const search = useDebounced(state.search);
  const filters = attendanceFilters({ ...state, search }, today);
  // Đổi bộ lọc thì về trang đầu.
  const pagingKey = JSON.stringify(filters);
  const page = paging.key === pagingKey ? paging.page : 0;
  const offset = page * (pageSize ?? 0);
  const board = useBoard(filters, offset, pageSize);
  const statuses = catalogs.options('ATTENDANCE_STATUS');
  const reasons = catalogs.options('ATTENDANCE_CONTACT_REASON');
  const data = board.data;
  const rows = data?.rows ?? [];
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
      }),
    // eslint-disable-next-line react-hooks/exhaustive-deps -- danh sách lựa chọn so theo nội dung (optionsKey)
    [statuses, reasons, canEdit, optionsKey],
  );
  // Chỉ gán cho dòng còn trên trang và buổi chưa khoá.
  const chosen = rows.filter((r) => !r.locked && selected.has(rowKey(r)));
  const groupLabel = (field: string, key: string) => {
    if (field === 'date') return formatDate(key);
    if (field === 'class' && key !== '') return classGroupLabel(rows, key);
    return key === '' ? 'Chưa có' : key;
  };
  const preset = activePreset(state.datePreset, today);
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
      <div role="group" aria-label="Chọn nhanh ngày" className="flex flex-wrap gap-1">
        {PRESETS.map((p) => (
          <Button
            key={p.key}
            variant="secondary"
            aria-pressed={preset === p.key}
            className={cn(preset === p.key && 'bg-selected font-semibold text-on-selected')}
            onClick={() => setState({ ...state, datePreset: presetDateKey(p.key, today) })}
          >
            {p.label}
          </Button>
        ))}
      </div>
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
      <AttendanceLegend statuses={statuses} />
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
      onRefresh={() => board.refetch()}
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
