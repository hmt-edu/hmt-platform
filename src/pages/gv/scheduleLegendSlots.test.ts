import { describe, expect, it } from 'vitest';
import { legendSlots } from './scheduleLegendSlots';

const count = (view: string, monthly: boolean, narrow: boolean) => {
  const s = legendSlots(view, monthly, narrow);
  return Number(s.phone) + Number(s.toolbar);
};

describe('Chú giải «Viền trái theo nhãn» của Lịch dạy (lỗi hiện 2 lần)', () => {
  it('máy tính xem Tuần: đúng một bản, ở thanh công cụ', () => {
    expect(legendSlots('tuan', false, false)).toEqual({ phone: false, toolbar: true });
  });
  it('máy tính xem Tháng: đúng một bản, ở thanh công cụ', () => {
    expect(legendSlots('thang', true, false)).toEqual({ phone: false, toolbar: true });
  });
  it('điện thoại xem Tuần: đúng một bản, mở sẵn, không ở thanh công cụ', () => {
    expect(legendSlots('tuan', false, true)).toEqual({ phone: true, toolbar: false });
  });
  it('xem Ngày và các kiểu khác: không hiện chú giải; không kiểu nào hiện quá một bản', () => {
    expect(count('ngay', false, true)).toBe(0);
    expect(count('ngay', false, false)).toBe(0);
    for (const view of ['tuan', 'thang', 'ngay'])
      for (const monthly of [false, true])
        for (const narrow of [false, true])
          expect(count(view, monthly, narrow)).toBeLessThanOrEqual(1);
  });
});
