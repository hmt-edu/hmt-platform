import { describe, expect, it } from 'vitest';
import {
  GIFT_PERCENT_OPTIONS,
  giftPercentPolicyFor,
  giftPolicyForPercent,
  giftProductRow,
} from './giftLineLogic';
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
  it('mức quà: 5 đến 100 bước 5, mặc định chọn nhanh đủ 20 mức', () => {
    expect(GIFT_PERCENT_OPTIONS).toHaveLength(20);
    expect(GIFT_PERCENT_OPTIONS[0]).toBe(5);
    expect(GIFT_PERCENT_OPTIONS[GIFT_PERCENT_OPTIONS.length - 1]).toBe(100);
    expect(GIFT_PERCENT_OPTIONS.every((v) => v % 5 === 0)).toBe(true);
  });
  it('chính sách theo mức: 100 là Tặng, 5–95 là Quà tặng theo mức, thiếu thì undefined', () => {
    const level = policy('QUA_TANG_MUC', { max_value: 95, fixed_value: false });
    const list = [policy('TANG'), level];
    expect(giftPolicyForPercent(list, 'LC', 100)?.code).toBe('TANG');
    expect(giftPolicyForPercent(list, 'LC', 50)?.code).toBe('QUA_TANG_MUC');
    expect(giftPolicyForPercent([policy('TANG')], 'LC', 50)).toBeUndefined();
    expect(giftPolicyForPercent([level], 'LC', 100)).toBeUndefined();
    expect(
      giftPolicyForPercent([{ ...level, package_type_codes: ['VIP'] }], 'LC', 50),
    ).toBeUndefined();
  });
  it('dòng quà theo mức: mức ghi vào chip; 100 để trống (áp đúng mức)', () => {
    const row50 = giftProductRow(pkg, { id: 'QUA_TANG_MUC', name: 'Quà tặng theo mức' }, 'em1', 50);
    expect(row50.discounts).toEqual([
      { policyId: 'QUA_TANG_MUC', name: 'Quà tặng theo mức', value: '50' },
    ]);
    expect(giftProductRow(pkg, { id: 'TANG', name: 'Tặng' }, 'em1').discounts[0]?.value).toBe('');
  });
});
