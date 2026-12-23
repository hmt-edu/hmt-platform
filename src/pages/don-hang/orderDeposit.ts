// Tiền cọc và hạn phần còn lại nhập riêng trên đơn Nháp (R-TIEN-07, migration 780). Hàm thuần, có kiểm thử. Giao diện KHÔNG tính tiền đợt:
// lịch đợt do máy chủ lập lại sau khi lưu, và máy chủ kiểm lại mọi giới hạn.
import { formatMoney } from '../../lib/format';
import type { OrderInstallment } from './orderTypes';
import type { TermOption } from './useOrderData';

/** Điều khoản nhập được số riêng: đúng hai đợt, đợt 1 là số tiền cố định. */
export type DepositTerm = { amount: number; maxDays: number };

/** Hai số riêng của đơn; null = theo điều khoản. */
export type DepositPick = { amount: number | null; days: number | null };

export const NO_PICK: DepositPick = { amount: null, days: null };

export function depositTermOf(terms: TermOption[], termId: string): DepositTerm | null {
  const list = [...(terms.find((t) => t.id === termId)?.installments ?? [])].sort(
    (a, b) => a.seq - b.seq,
  );
  const [first, rest, extra] = list;
  if (!first || !rest || extra || first.fixed_amount === null) return null;
  return { amount: first.fixed_amount, maxDays: rest.due_days };
}

/** Đợt 1 và số ngày của đợt cuối trên lịch đơn hiện có (hai đợt); không đủ hai đợt thì null. */
export function currentDeposit(
  installments: OrderInstallment[],
): { amount: number; days: number } | null {
  const [first, rest, extra] = [...installments].sort((a, b) => a.seq - b.seq);
  return first && rest && !extra ? { amount: first.amount, days: rest.due_days } : null;
}

/** Ô điền sẵn khi mở Sửa: chỉ những số đang khác điều khoản (bằng điều khoản thì để trống). */
export function pickOf(installments: OrderInstallment[], term: DepositTerm | null): DepositPick {
  const now = currentDeposit(installments);
  if (!term || !now) return NO_PICK;
  return {
    amount: now.amount === term.amount ? null : now.amount,
    days: now.days === term.maxDays ? null : now.days,
  };
}

export const samePick = (a: DepositPick, b: DepositPick) =>
  a.amount === b.amount && a.days === b.days;

export const isEmptyPick = (p: DepositPick) => samePick(p, NO_PICK);

export function depositAmountError(amount: number | null, min: number | null): string | null {
  return amount !== null && min !== null && amount < min
    ? `Tiền cọc tối thiểu ${formatMoney(min)}.`
    : null;
}

export function depositDaysError(days: number | null, term: DepositTerm): string | null {
  return days !== null && (days < 0 || days > term.maxDays)
    ? `Nhập từ 0 đến ${term.maxDays} ngày.`
    : null;
}
