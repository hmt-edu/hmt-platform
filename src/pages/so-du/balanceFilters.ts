// Đổi trạng thái màn danh sách Số dư khách hàng (ListState) thành bộ lọc gửi list_customer_balances. Hàm thuần, có kiểm thử.
import type { Condition, ListState } from '../../list/types';

export type BalanceFilters = Record<string, unknown>;

function valuesOf(cond: Condition): string[] {
  return (Array.isArray(cond.value) ? cond.value : [cond.value])
    .map((v) => v.trim())
    .filter(Boolean);
}

export function buildBalanceFilters(state: ListState): BalanceFilters {
  const filters: BalanceFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.q = q;
  // Lọc nhanh Nợ/Thừa (mig 987): chọn đúng một phía thì gửi «sign»; chọn cả hai là không lọc. Giá trị cũ «positive» (đã nhớ) = Thu thừa.
  const sides = new Set((state.quick.balance ?? []).map((v) => (v === 'positive' ? 'THUA' : v)));
  if (sides.size === 1) filters.sign = [...sides][0];
  for (const cond of state.conditions) {
    const values = valuesOf(cond);
    if (values.length === 0) continue;
    if (cond.field === 'branch' && cond.op === 'eq') filters.branch_id = values[0];
  }
  return filters;
}
