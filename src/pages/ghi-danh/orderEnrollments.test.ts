import { describe, expect, it, vi } from 'vitest';
import { orderEnrollmentSmartItem } from './orderEnrollments';

const base = { orderId: 'don-1', orderCode: 'DH-CS4-2612-0001', canView: true };

function opened(input: Parameters<typeof orderEnrollmentSmartItem>[0]) {
  const open = vi.fn();
  orderEnrollmentSmartItem({ ...input, open }).onOpen('list');
  return open.mock.calls[0]?.[0] as string | undefined;
}

describe('nút số đếm «Ghi danh» ở Phiếu thu và Đơn hàng', () => {
  it('một ghi danh thì mở thẳng bản ghi', () => {
    const data = { total: 1, onlyId: 'gd-1' };
    expect(orderEnrollmentSmartItem({ ...base, data, open: vi.fn() }).count).toBe(1);
    expect(opened({ ...base, data, open: vi.fn() })).toBe('/crm/ghi-danh/gd-1');
  });

  it('nhiều ghi danh thì mở danh sách lọc theo đơn', () => {
    expect(opened({ ...base, data: { total: 3, onlyId: null }, open: vi.fn() })).toBe(
      '/crm/ghi-danh?don=don-1&ma=DH-CS4-2612-0001',
    );
  });

  it('không có quyền xem hoặc chưa đọc được thì ẩn, không hiện 0', () => {
    expect(
      orderEnrollmentSmartItem({ ...base, canView: false, data: undefined, open: vi.fn() }).hidden,
    ).toBe(true);
    expect(orderEnrollmentSmartItem({ ...base, data: undefined, open: vi.fn() }).hidden).toBe(true);
  });

  it('phiếu không có đơn hiện «—» và không bấm được', () => {
    const item = orderEnrollmentSmartItem({
      orderId: undefined,
      orderCode: undefined,
      canView: true,
      data: undefined,
      open: vi.fn(),
    });
    expect(item.countText).toBe('—');
    expect(item.hidden).toBeUndefined();
    expect(item.unavailable).toBeDefined();
  });
});
