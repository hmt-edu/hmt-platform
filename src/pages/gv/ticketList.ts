// GV2-06 Hỗ trợ theo khuôn danh sách chung K03: cấu hình và đổi trạng thái khuôn thành tham số của app.teacher_ticket_list
// (migration 762; tìm, lọc, nhóm, phân trang đều ở máy chủ).
import type { ListConfig, ListState } from '../../list/types';
import { datePresetDateKeys } from '../../lib/dateRange';
import type { ServerGroup } from './listChoice';
import {
  KANBAN_STATUSES,
  statusName,
  typeName,
  type TicketFilter,
  type TicketRow,
} from './ticketLogic';

export type TicketListRow = TicketRow & { group_key?: string | null };
export type TicketListResult = {
  total: number;
  rows: TicketListRow[];
  status_counts?: Record<string, number>;
  groups?: ServerGroup[];
};

/** Bộ lọc được chọn nhiều giá trị (máy chủ nhận mảng). */
export const MULTI_FILTERS = ['status'];

type Option = { value: string; label: string };

export function ticketListConfig(
  columns: ListConfig<TicketListRow>['columns'],
  options: { priorities: Option[]; categoryGroups: Option[]; classes: Option[] },
): ListConfig<TicketListRow> {
  const byKey = (c: TicketListRow) => c.group_key ?? '';
  return {
    screenCode: 'GV-206', // mã lưu bộ lọc: DB chỉ nhận «CHỮ-SỐ» (khung GV2-06)
    title: 'Hỗ trợ',
    searchPlaceholder: 'Tìm mã, tiêu đề, tên học sinh…',
    columns,
    quickGroups: [
      {
        key: 'status',
        label: 'Trạng thái',
        options: KANBAN_STATUSES.map((code) => ({ value: code, label: statusName(code) })),
      },
      {
        key: 'type',
        label: 'Loại',
        options: (['GV', 'DN', 'KN'] as const).map((t) => ({ value: t, label: typeName(t) })),
      },
      { key: 'priority', label: 'Mức độ', options: options.priorities },
      { key: 'category', label: 'Nhóm', options: options.categoryGroups },
      { key: 'class', label: 'Lớp', options: options.classes },
    ].filter((group) => group.options.length > 0),
    filterFields: [],
    groupFields: [
      { key: 'STATUS', label: 'Trạng thái', value: byKey },
      { key: 'GROUP', label: 'Nhóm', value: byKey },
      { key: 'CLASS', label: 'Lớp', value: byKey },
      { key: 'PRIORITY', label: 'Mức độ', value: byKey },
    ],
    dateFields: [{ key: 'created_at', label: 'Ngày tạo' }],
    views: ['list', 'kanban'],
    // Hàm máy chủ chỉ nhận một trường nhóm (Chat quyết giữ một cấp, 20/12).
    maxGroupLevels: 1, // allow-number: số trường nhóm hàm máy chủ nhận
  };
}

export function ticketListParams(
  state: ListState,
  search: string,
  chip: TicketFilter | null,
  kanban: boolean,
  today: Date,
) {
  const one = (key: string) => state.quick[key]?.[0] ?? null;
  const statuses = state.quick.status ?? [];
  const range = datePresetDateKeys(state.datePreset, today);
  return {
    p_filter: chip,
    p_search: search.trim() || null,
    p_ticket_type: one('type'),
    p_group_code: one('category'),
    p_status_codes: statuses.length > 0 ? statuses : null,
    p_priority_code: one('priority'),
    p_class_id: one('class'),
    p_from: range?.from ?? null,
    p_to: range?.to ?? null,
    // Kanban đã chia cột theo trạng thái nên không gửi trường nhóm.
    p_group_by: kanban ? null : (state.group[0] ?? null),
  };
}

export function ticketGroupLabel(by: string, group: ServerGroup): string {
  if (by === 'STATUS') return statusName(group.key ?? '');
  return group.name || 'Chưa có';
}
