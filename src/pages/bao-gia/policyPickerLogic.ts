// Hộp chọn ưu đãi của dòng báo giá, đơn hàng (anh 22:42 01/12): tìm gõ không dấu, lọc theo loại và theo cần duyệt. Logic thuần, không tính tiền:
// mức và trần do máy chủ kiểm (R-V2-45, R-V2-11).
import { foldText } from '../../lib/format';
import { percentText } from './quotePreview';
import type { DiscountPolicy } from './useQuoteData';

export type PolicyKindFilter = '' | 'PERCENT' | 'GIFT_HOURS' | 'FLEXIBLE';
export type PolicyApprovalFilter = '' | 'YES' | 'NO';
export type PolicyFilters = { kind: PolicyKindFilter; approval: PolicyApprovalFilter };
export const NO_POLICY_FILTERS: PolicyFilters = { kind: '', approval: '' };

export const POLICY_KIND_OPTIONS: { value: Exclude<PolicyKindFilter, ''>; label: string }[] = [
  { value: 'PERCENT', label: 'Giảm theo %' },
  { value: 'GIFT_HOURS', label: 'Tặng giờ' },
  { value: 'FLEXIBLE', label: 'Ưu đãi linh hoạt (tự điền %)' },
];

/** Loại để lọc: Ưu đãi linh hoạt tách riêng khỏi «Giảm theo %». */
export function policyKind(p: DiscountPolicy): Exclude<PolicyKindFilter, ''> {
  if (p.is_flexible === true) return 'FLEXIBLE';
  return p.kind;
}

/** Chính sách nhân viên tự điền mức (%): Ưu đãi linh hoạt và chính sách % không «áp đúng mức». */
export function needsValue(p: DiscountPolicy): boolean {
  return p.kind === 'PERCENT' && !p.fixed_value;
}

/** Mọi từ gõ vào đều phải có trong tên hoặc mã (không phân biệt dấu, thứ tự), cộng các bộ lọc đang chọn. */
export function filterPolicies(
  policies: DiscountPolicy[],
  query: string,
  filters: PolicyFilters,
): DiscountPolicy[] {
  const tokens = foldText(query).split(' ').filter(Boolean);
  return policies.filter((p) => {
    const haystack = foldText(`${p.code} ${p.name}`);
    return (
      (filters.kind === '' || policyKind(p) === filters.kind) &&
      (filters.approval === '' || p.requires_approval === (filters.approval === 'YES')) &&
      tokens.every((t) => haystack.includes(t))
    );
  });
}

/** Nhân viên tự gõ số %: Ưu đãi linh hoạt và mọi chính sách % không «áp đúng mức» (Giảm thương lượng, Ưu đãi riêng của cơ sở…). */
function isSelfFilled(p: DiscountPolicy): boolean {
  return p.is_flexible === true || (p.kind === 'PERCENT' && !p.fixed_value);
}

/** Dòng mức trong hộp Ưu đãi (anh duyệt 21:11 02/12): ba ưu đãi nhập tay cũng ghi «Tự điền %, tối đa X%» như Ưu đãi linh hoạt. */
export function amountText(p: DiscountPolicy): string {
  const max = percentText(p.max_value);
  if (isSelfFilled(p)) return `Tự điền %, tối đa ${max}%`;
  if (p.kind === 'PERCENT') return `Giảm ${max}%`;
  return p.fixed_value ? `Tặng ${max} giờ` : `Tặng tối đa ${max} giờ`;
}

export function kindText(p: DiscountPolicy): string {
  const approval = p.requires_approval ? 'cần duyệt' : 'không cần duyệt';
  if (p.is_flexible === true)
    return `Loại: ưu đãi linh hoạt, ai lên đơn cũng dùng được · ${approval}`;
  if (p.kind === 'PERCENT')
    return `Loại: giảm theo %${p.fixed_value ? '' : ' (tự điền)'} · ${approval}`;
  return `Loại: giờ tặng (tối đa một chính sách) · ${approval}`;
}
