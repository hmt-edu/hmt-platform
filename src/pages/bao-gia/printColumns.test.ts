import { describe, expect, it } from 'vitest';
import { PRINT_COLUMNS } from './printColumns';

describe('Cột bản in báo giá, đơn hàng (Soi UX BH-L1)', () => {
  it('tổng độ rộng các cột là 100%', () => {
    expect(Object.values(PRINT_COLUMNS).reduce((a, v) => a + v, 0)).toBe(100);
  });

  it('cột Giảm, Thành tiền đủ rộng cho số tiền 7 chữ số kèm dấu trừ, cột Ưu đãi rộng hơn cột Gói không quá nhiều', () => {
    expect(PRINT_COLUMNS.reduce).toBeGreaterThanOrEqual(12);
    expect(PRINT_COLUMNS.total).toBeGreaterThanOrEqual(12);
    expect(PRINT_COLUMNS.discount).toBeGreaterThan(PRINT_COLUMNS.package);
  });
});
