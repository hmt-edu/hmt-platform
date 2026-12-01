import { describe, expect, it } from 'vitest';
import { NO_POLICY_FILTERS, filterPolicies, needsValue, policyKind } from './policyPickerLogic';
import type { DiscountPolicy } from './useQuoteData';

const policy = (
  code: string,
  name: string,
  extra: Partial<DiscountPolicy> = {},
): DiscountPolicy => ({
  id: code,
  code,
  name,
  kind: 'PERCENT',
  max_value: 5,
  fixed_value: true,
  requires_approval: false,
  package_type_codes: [],
  ...extra,
});
const all = [
  policy('GIAM_6_THANG', 'Giảm khi đóng lộ trình'),
  policy('GIAM_THUONG_LUONG', 'Giảm thương lượng', { fixed_value: false, requires_approval: true }),
  policy('TANG_GIO', 'Tặng giờ học', { kind: 'GIFT_HOURS', fixed_value: false, max_value: 4 }),
  policy('UU_DAI_LINH_HOAT', 'Ưu đãi linh hoạt', { fixed_value: false, is_flexible: true }),
];
const codes = (q: string, f = NO_POLICY_FILTERS) => filterPolicies(all, q, f).map((p) => p.code);

describe('Hộp chọn ưu đãi', () => {
  it('chưa gõ, chưa lọc: đủ mọi chính sách', () => {
    expect(codes('')).toHaveLength(4);
  });
  it('gõ không dấu theo tên hoặc mã', () => {
    expect(codes('linh hoat')).toEqual(['UU_DAI_LINH_HOAT']);
    expect(codes('tang_gio')).toEqual(['TANG_GIO']);
    expect(codes('giam')).toEqual(['GIAM_6_THANG', 'GIAM_THUONG_LUONG']);
    expect(codes('khong co')).toEqual([]);
  });
  it('lọc loại: Ưu đãi linh hoạt tách khỏi Giảm theo %', () => {
    expect(codes('', { ...NO_POLICY_FILTERS, kind: 'FLEXIBLE' })).toEqual(['UU_DAI_LINH_HOAT']);
    expect(codes('', { ...NO_POLICY_FILTERS, kind: 'PERCENT' })).toEqual([
      'GIAM_6_THANG',
      'GIAM_THUONG_LUONG',
    ]);
    expect(codes('', { ...NO_POLICY_FILTERS, kind: 'GIFT_HOURS' })).toEqual(['TANG_GIO']);
  });
  it('lọc cần duyệt', () => {
    expect(codes('', { kind: '', approval: 'YES' })).toEqual(['GIAM_THUONG_LUONG']);
    expect(codes('', { kind: '', approval: 'NO' })).toHaveLength(3);
  });
  it('ô nhập % chỉ cho chính sách % không áp đúng mức (có Ưu đãi linh hoạt)', () => {
    expect(all.filter(needsValue).map((p) => p.code)).toEqual([
      'GIAM_THUONG_LUONG',
      'UU_DAI_LINH_HOAT',
    ]);
    expect(all.map(policyKind)).toEqual(['PERCENT', 'PERCENT', 'GIFT_HOURS', 'FLEXIBLE']);
  });
});
