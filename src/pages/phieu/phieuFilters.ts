// Đổi trạng thái màn danh sách phiếu (ListState) thành bộ lọc gửi app.list_ticket_tasks. Hàm thuần, có kiểm thử.
import type { ListState } from '../../list/types';
import type { GroupCounts } from '../lead/leadTypes';
import { TASK_STATUS_LABEL, TASK_TYPE_LABEL, type TaskFilters } from './phieuTypes';

export const EMPTY_TASK_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

const only = (values: string[] | undefined, allowed: string[]) => {
  const ok = (values ?? []).filter((v) => allowed.includes(v));
  return ok.length === 1 ? ok[0] : undefined;
};

/** `typeCodes`, `statusCodes`: mã hợp lệ; mã lạ bị bỏ để không gửi lên máy chủ. Nhóm «Hàng chờ» chỉ nhận một giá trị mỗi lần. */
export function buildTaskFilters(
  state: ListState,
  typeCodes: string[],
  statusCodes: string[],
): TaskFilters {
  const filters: TaskFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.q = q;
  const type = only(state.quick.type, typeCodes);
  if (type) filters.task_type = type;
  const status = only(state.quick.status, statusCodes);
  if (status) filters.status_code = status;
  const queue = only(state.quick.queue, ['cho_toi', 'cho_ke_toan', 'cho_thuc_hien']);
  // «Đã duyệt, chờ thực hiện» (canvas CSN-05) là bộ lọc trạng thái Đã duyệt; hai hàng chờ kia do máy chủ tính.
  if (queue === 'cho_thuc_hien') filters.status_code = 'DA_DUYET';
  else if (queue) filters[queue] = true;
  for (const cond of state.conditions) {
    const value = (Array.isArray(cond.value) ? cond.value[0] : cond.value)?.trim() ?? '';
    if (value !== '' && cond.field === 'branch' && cond.op === 'eq') filters.branch_id = value;
  }
  return filters;
}

/** Trường nhóm của giao diện (khoá cấu hình) → tên trường của app.ticket_task_group_counts (mig 964). */
export const TASK_GROUP_FIELD_OF: Record<string, string> = {
  type: 'type',
  status: 'status',
  branch: 'branch',
  creator: 'creator',
};

/** Bộ lọc của MỘT nhóm (mở nhóm thì tải dòng bằng list_ticket_tasks). Mọi trường nhóm luôn có giá trị nên không có nhóm «Chưa có». */
export function taskGroupFilter(field: string, key: string): TaskFilters {
  if (key === '') return {};
  if (field === 'type') return { task_type: key };
  if (field === 'status') return { status_code: key };
  if (field === 'branch') return { branch_id: key };
  if (field === 'creator') return { created_by: key };
  return {};
}

/** Nhãn Loại phiếu, Trạng thái gắn ở giao diện (chữ chỉ nằm ở phieuTypes.ts); máy chủ gắn nhãn Cơ sở, Người tạo. */
export function labelTaskGroups(counts: GroupCounts, fields: string[]): GroupCounts {
  const name = (field: string | undefined, key: string | null, label: string | null) => {
    if (key === null || key === '') return label;
    if (field === 'type') return TASK_TYPE_LABEL[key] ?? key;
    if (field === 'status') return TASK_STATUS_LABEL[key] ?? key;
    return label ?? key;
  };
  return {
    ...counts,
    groups: counts.groups.map((g) => ({
      ...g,
      l1: name(fields[0], g.k1, g.l1) ?? '',
      l2: g.k2 === null ? g.l2 : name(fields[1], g.k2, g.l2),
    })),
  };
}
