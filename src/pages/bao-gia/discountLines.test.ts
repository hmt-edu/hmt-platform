import { describe, expect, it } from 'vitest';
import { discountLines } from './quoteRecord';

const base = {
  line_kind: 'ENROL' as const,
  gift_policy_name: null,
  discount_percent: 0,
  gifted_quantity: 0,
};

describe('Bản in: cột «Ưu đãi» ghi từng chính sách', () => {
  it('mỗi chính sách một dòng, kèm mức của nó', () => {
    expect(
      discountLines({
        ...base,
        discount_percent: 10,
        discounts: [
          { policy_name: 'Ưu đãi linh hoạt', kind: 'PERCENT', applied_value: 5 },
          { policy_name: 'Ưu đãi lộ trình', kind: 'PERCENT', applied_value: 5 },
          { policy_name: 'Tặng giờ', kind: 'GIFT_HOURS', applied_value: 2.5 },
        ],
      }),
    ).toEqual(['Ưu đãi linh hoạt 5%', 'Ưu đãi lộ trình 5%', 'Tặng giờ · tặng 2,5 giờ']);
  });
  it('tên chính sách đã ghi sẵn mức thì không lặp «5% 5%»', () => {
    expect(
      discountLines({
        ...base,
        discount_percent: 10,
        discounts: [
          { policy_name: 'Ưu đãi lộ trình 5%', kind: 'PERCENT', applied_value: 5 },
          { policy_name: 'Quà tặng theo mức', kind: 'PERCENT', applied_value: 50 },
        ],
      }),
    ).toEqual(['Ưu đãi lộ trình 5%', 'Quà tặng theo mức 50%']);
  });
  it('dòng quà ghi tên chính sách quà', () => {
    expect(
      discountLines({ ...base, line_kind: 'GIFT', gift_policy_name: 'Quà khai giảng' }),
    ).toEqual(['Quà khai giảng']);
  });
  it('chưa có chi tiết từng chính sách thì dùng chữ gộp, không ưu đãi thì rỗng', () => {
    expect(discountLines({ ...base, discount_percent: 10 })).toEqual(['10%']);
    expect(discountLines(base)).toEqual([]);
  });
});
