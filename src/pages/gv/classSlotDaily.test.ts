import { describe, expect, it } from 'vitest';
import { slotSummary } from './classesLogic';

const slots = (days: number[]) =>
  days.map((weekday) => ({ weekday, start_time: '18:00:00', end_time: '19:30:00' }));

describe('B5: lịch cố định rút gọn', () => {
  it('đủ bảy ngày cùng giờ ghi «Hằng ngày»', () => {
    expect(slotSummary({ slots: slots([1, 2, 3, 4, 5, 6, 0]) })).toEqual(['Hằng ngày 18:00–19:30']);
  });
  it('thiếu một ngày thì vẫn liệt kê', () => {
    expect(slotSummary({ slots: slots([1, 2, 3, 4, 5, 6]) })).toEqual([
      'T2, T3, T4, T5, T6, T7 18:00–19:30',
    ]);
  });
});
