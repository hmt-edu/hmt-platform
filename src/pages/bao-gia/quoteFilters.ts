// Đổi trạng thái màn danh sách Báo giá (ListState) thành bộ lọc gửi list_quotations và export_quotations (một bộ lọc dùng chung).
// Hàm thuần, có kiểm thử. Cùng nhóm lọc nhanh là HOẶC, khác nhóm là VÀ (R-CRM-07).
import { datePresetInstants } from '../../lib/dateRange';
import { vnDayStartOf } from '../../lib/vnDay';
import type { Condition, ListState } from '../../list/types';
import type { SortState } from '../../ui/Data';

export type QuoteFilters = Record<string, unknown>;

const DAY_MS = 86_400_000; // allow-number: số mili giây trong một ngày (mốc "đến ngày" tính hết ngày)

/** Tình trạng hiển thị của lọc "Tình trạng" (Đ243): máy chủ nhận cả Đã chuyển đơn (tính từ dòng, không lưu) và nối các giá trị bằng HOẶC. */
const STATUS_CODES = ['NHAP', 'DA_GUI', 'DA_CHUYEN_DON', 'TU_CHOI', 'HUY'];

function valuesOf(cond: Condition): string[] {
  return (Array.isArray(cond.value) ? cond.value : [cond.value])
    .map((v) => v.trim())
    .filter(Boolean);
}

export function buildQuoteFilters(state: ListState, today: Date = new Date()): QuoteFilters {
  const filters: QuoteFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.q = q;

  const status = new Set<string>(
    (state.quick.status ?? []).filter((v) => STATUS_CODES.includes(v)),
  );
  if ((state.quick.mine ?? []).includes('mine')) filters.mine = true;
  if ((state.quick.valid ?? []).includes('expired')) filters.expired = true;

  for (const cond of state.conditions) {
    const values = valuesOf(cond);
    if (values.length === 0) continue;
    if (cond.field === 'status') {
      for (const v of values) if (STATUS_CODES.includes(v)) status.add(v);
    } else if (cond.field === 'branch' && cond.op === 'eq') {
      filters.branch_id = values[0];
    } else if (cond.field === 'created' && cond.op === 'from') {
      const start = vnDayStartOf(values[0] ?? '');
      if (start) filters.created_from = start.toISOString();
    } else if (cond.field === 'created' && cond.op === 'to') {
      const start = vnDayStartOf(values[0] ?? '');
      if (start) filters.created_to = new Date(start.getTime() + DAY_MS).toISOString();
    }
  }
  if (status.size > 0) filters.status = [...status];

  const range = datePresetInstants(state.datePreset, today);
  if (range && state.dateField === 'created') {
    filters.created_from = range.from.toISOString();
    filters.created_to = new Date(range.to.getTime() + 1).toISOString();
  }
  return filters;
}

/** Sắp xếp mặc định (Soi UX BH dòng 2, canvas BH01): mã mới nhất lên đầu, mũi tên hiện trên cột Mã. */
export const QUOTE_DEFAULT_SORT: NonNullable<SortState> = { key: 'code', direction: 'desc' };

/** Sắp xếp: các kiểu máy chủ hỗ trợ (theo mã, mới nhất, cũ nhất, tổng tiền giảm dần, hạn gần nhất); khác thì mặc định.
 *  Cột Mã sắp theo chính mã (mig 1026): báo giá nạp từ Sheet có thời điểm tạo là lúc nạp, không theo thứ tự mã. */
export function quoteSortParam(sort: SortState): string | undefined {
  if (!sort) return undefined;
  if (sort.key === 'code') return sort.direction === 'asc' ? 'code_asc' : 'code_desc';
  if (sort.key === 'created') return sort.direction === 'asc' ? 'created_asc' : 'created_desc';
  if (sort.key === 'total' && sort.direction === 'desc') return 'total_desc';
  if (sort.key === 'valid' && sort.direction === 'asc') return 'valid_asc';
  return undefined;
}

/** Chiều duy nhất máy chủ hỗ trợ của cột chỉ sắp một chiều. */
const ONE_WAY: Record<string, 'asc' | 'desc'> = { total: 'desc', valid: 'asc' };

/** Bấm tiêu đề cột: `next` là đề nghị của bảng (null khi bảng muốn bỏ sắp), `shown` là sắp đang hiện.
 *  Mã: đổi chiều qua lại. Cột một chiều: lần đầu sắp đúng chiều máy chủ có, bấm lại về mặc định. */
export function nextQuoteSort(next: SortState, shown: SortState = QUOTE_DEFAULT_SORT): SortState {
  const key = next?.key ?? shown?.key;
  if (!key) return QUOTE_DEFAULT_SORT;
  if (key === 'code' || key === 'created') {
    if (shown?.key === key) return { key, direction: shown.direction === 'asc' ? 'desc' : 'asc' };
    return { key, direction: 'desc' };
  }
  const only = ONE_WAY[key];
  if (!only || shown?.key === key) return QUOTE_DEFAULT_SORT;
  return { key, direction: only };
}

/** Trường nhóm của giao diện → tên trường của quotation_group_counts (Group By ở máy chủ, K1_nhom). */
export const QUOTE_GROUP_FIELD_OF: Record<string, string> = {
  status: 'status',
  branch: 'branch',
  // Canvas BH01: nhóm «Người lập» (migration 604).
  creator: 'creator',
};

/** Bộ lọc của một nhóm Group By để mở dòng của nhóm đó (khoá trống: nhóm «Chưa có», không lọc thêm). */
export function quoteGroupFilter(field: string, key: string): QuoteFilters {
  if (key === '') return {};
  if (field === 'status') return { status: [key] };
  if (field === 'branch') return { branch_id: key };
  if (field === 'creator') return { creator_id: key };
  return {};
}
