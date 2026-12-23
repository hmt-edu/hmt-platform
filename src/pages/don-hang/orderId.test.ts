import { describe, expect, it } from 'vitest';
import { isOrderId } from './useOrderData';

describe('isOrderId (địa chỉ /crm/don-hang/<id>)', () => {
  it('nhận mã định danh uuid', () => {
    expect(isOrderId('3f2b8c1e-5a4d-4e7b-9c3a-1d2e3f4a5b6c')).toBe(true);
  });
  it('không nhận mã đơn DH-… (trước đây máy chủ trả 400)', () => {
    expect(isOrderId('DH-CS4-2612-0006')).toBe(false);
    expect(isOrderId('')).toBe(false);
  });
});
