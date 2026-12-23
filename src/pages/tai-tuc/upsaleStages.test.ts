import { describe, expect, it } from 'vitest';
import { lastAssignedAt, liveOrders, monthOf } from './upsaleStages';
import type { UpsaleEvent } from './upsaleTypes';

const event = (event_type: UpsaleEvent['event_type'], created_at: string): UpsaleEvent => ({
  id: created_at,
  event_type,
  from_stage: null,
  to_stage: null,
  note: null,
  created_at,
  created_by_name: null,
});

describe('upsaleStages (TT-02)', () => {
  it('Campaign là tháng/năm của ngày hết giờ dự kiến, chưa có ngày thì trống', () => {
    expect(monthOf('2027-03-15')).toBe('03/2027');
    expect(monthOf(null)).toBe('');
  });
  it('Ngày giao lấy lần giao mới nhất; chưa giao thì không có', () => {
    expect(lastAssignedAt([event('GIAO', 'a'), event('GIAO', 'b'), event('TAO', 'c')])).toBe('b');
    expect(lastAssignedAt([event('TAO', 'a')])).toBeNull();
  });
});

describe('Soi UX CSKH vòng hai dòng 1: phiếu đã có đơn thì nhắc, không chặn (R-GD-13)', () => {
  const o = (code: string, status_code: string) => ({
    id: code,
    code,
    status_code,
    total_amount: 0,
    created_at: '',
  });
  it('chỉ tính đơn khác Huỷ', () => {
    expect(
      liveOrders([o('DH1', 'DA_DUYET'), o('DH2', 'HUY'), o('DH3', 'NHAP')]).map((x) => x.code),
    ).toEqual(['DH1', 'DH3']);
  });
  it('chưa tải hoặc chưa có đơn: rỗng', () => {
    expect(liveOrders(undefined)).toEqual([]);
    expect(liveOrders([o('DH2', 'HUY')])).toEqual([]);
  });
});
