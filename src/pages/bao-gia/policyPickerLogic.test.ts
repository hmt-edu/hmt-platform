import { describe, expect, it } from 'vitest';
import {
  NO_POLICY_FILTERS,
  amountText,
  filterPolicies,
  kindText,
  needsValue,
  policyKind,
} from './policyPickerLogic';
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

describe('Nhãn mức trong hộp Ưu đãi (anh duyệt 21:11 02/12)', () => {
  const by = (code: string) => all.find((p) => p.code === code)!;
  it('Ưu đãi linh hoạt và các % nhập tay đều ghi «Tự điền %, tối đa X%»', () => {
    expect(amountText(by('UU_DAI_LINH_HOAT'))).toBe('Tự điền %, tối đa 5%');
    expect(
      amountText(policy('CK_CS', 'Ưu đãi riêng của cơ sở', { fixed_value: false, max_value: 10 })),
    ).toBe('Tự điền %, tối đa 10%');
    expect(amountText(by('GIAM_THUONG_LUONG'))).toBe('Tự điền %, tối đa 5%');
  });
  it('% áp đúng mức vẫn «Giảm X%»; giờ tặng giữ «Tặng tối đa X giờ»', () => {
    expect(amountText(by('GIAM_6_THANG'))).toBe('Giảm 5%');
    expect(amountText(by('TANG_GIO'))).toBe('Tặng tối đa 4 giờ');
  });
  it('dòng loại: % tự điền có «(tự điền)», áp đúng mức thì không; vẫn nêu cần duyệt', () => {
    expect(kindText(by('GIAM_THUONG_LUONG'))).toBe('Loại: giảm theo % (tự điền) · cần duyệt');
    expect(kindText(by('GIAM_6_THANG'))).toBe('Loại: giảm theo % · không cần duyệt');
    expect(kindText(by('UU_DAI_LINH_HOAT'))).toContain('ưu đãi linh hoạt');
  });
});
