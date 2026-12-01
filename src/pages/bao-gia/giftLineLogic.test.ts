import { describe, expect, it } from 'vitest';
import { giftPercentPolicyFor, giftProductRow } from './giftLineLogic';
import type { DiscountPolicy, SellablePackage } from './useQuoteData';

const policy = (code: string, extra: Partial<DiscountPolicy> = {}): DiscountPolicy => ({
  id: code,
  code,
  name: code,
  kind: 'PERCENT',
  max_value: 100,
  fixed_value: true,
  requires_approval: false,
  package_type_codes: [],
  ...extra,
});
const pkg: SellablePackage = {
  id: 'p1',
  code: 'TOAN-LC-9',
  name: 'Toán lớp chung - Khối 9',
  package_type_code: 'LC',
  subject_code: 'TOAN',
  grade_from_code: 'K09',
  grade_to_code: null,
  unit_code: 'GIO',
  prices: { ONL: 120000, OFF: 220000 },
};

describe('Dòng tặng', () => {
  it('nhận chính sách Tặng: phần trăm, áp đúng mức 100, không linh hoạt, đúng loại sản phẩm', () => {
    const list = [
      policy('LO_TRINH', { max_value: 10 }),
      policy('CHON_MUC_100', { fixed_value: false }),
      policy('TANG_VIP', { package_type_codes: ['VIP'] }),
      policy('TANG_GIO', { kind: 'GIFT_HOURS', fixed_value: false }),
      policy('TANG'),
    ];
    expect(giftPercentPolicyFor(list, 'LC')?.code).toBe('TANG');
    expect(giftPercentPolicyFor(list, 'VIP')?.code).toBe('TANG_VIP');
    expect(giftPercentPolicyFor(list.slice(0, 4), 'LC')).toBeUndefined();
  });
  it('dòng tặng: dòng sản phẩm thường, gắn sẵn chính sách Tặng, hình thức đầu, chưa có số lượng', () => {
    const row = giftProductRow(pkg, { id: 'TANG', name: 'Tặng 100%' }, 'em1');
    expect(row).toMatchObject({
      kind: 'ENROL',
      studentId: 'em1',
      packageId: 'p1',
      packageName: 'Toán lớp chung - Khối 9',
      packageType: 'LC',
      modes: ['OFF', 'ONL'],
      mode: 'OFF',
      quantity: '',
      discounts: [{ policyId: 'TANG', name: 'Tặng 100%', value: '' }],
    });
  });
});
