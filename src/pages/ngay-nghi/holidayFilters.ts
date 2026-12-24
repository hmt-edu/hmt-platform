// Đổi trạng thái màn Ngày nghỉ lễ (khuôn K03, mig 1062) thành bộ lọc gửi list_holidays. Hàm thuần, có kiểm thử.
import { datePresetRange } from '../../lib/dateRange';
import { toIsoDate } from '../../lib/dateText';
import type { Condition, ListState } from '../../list/types';
import type { SortState } from '../../ui/Data';

export type HolidayFilters = Record<string, unknown>;

export const HOLIDAY_STATUSES = ['DANG_DUNG', 'NGUNG'] as const;
/** Giá trị của ô «Áp dụng cho» khi chọn Mọi cơ sở. */
export const SCOPE_ALL = 'ALL';

export const EMPTY_HOLIDAY_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

function valuesOf(cond: Condition): string[] {
  return (Array.isArray(cond.value) ? cond.value : [cond.value])
    .map((v) => v.trim())
    .filter(Boolean);
}

export function buildHolidayFilters(state: ListState, today: Date = new Date()): HolidayFilters {
  const filters: HolidayFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.q = q;
  const status = (state.quick.status ?? []).filter((v) =>
    (HOLIDAY_STATUSES as readonly string[]).includes(v),
  );
  if (status.length > 0) filters.status = status;
  for (const cond of state.conditions) {
    const values = valuesOf(cond);
    if (values.length === 0) continue;
    if (cond.field === 'scope' && cond.op === 'eq') filters.scope = values[0];
    else if (cond.field === 'date' && cond.op === 'from') filters.from = values[0];
    else if (cond.field === 'date' && cond.op === 'to') filters.to = values[0];
  }
  const range = datePresetRange(state.datePreset, today);
  if (range && state.dateField === 'date') {
    filters.from = toIsoDate(range.from);
    filters.to = toIsoDate(range.to);
  }
  return filters;
}

/** Cột sắp được ở máy chủ → p_sort (mig 1062). Mặc định ngày sớm trước. */
export function holidaySortParam(sort: SortState): string | null {
  if (sort?.key === 'date') return sort.direction === 'desc' ? 'date_desc' : 'date_asc';
  if (sort?.key === 'name') return 'name_asc';
  return null;
}
