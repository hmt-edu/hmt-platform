// Soi UX 2 (SOI2_YC02_form): lịch tháng theo ngày đã chọn; chỉ kiểm trùng giờ khi đủ ngày, giờ bắt đầu, giờ kết thúc hợp lệ.
import { describe, expect, it } from 'vitest';
import { plannerCalendar, plannerMonth, plannerTime } from './plannerLogic';

describe('biểu mẫu tạo yêu cầu buổi: lịch và gợi ý', () => {
  it('tháng của lịch theo ngày đã chọn, chưa chọn thì tháng hôm nay', () => {
    expect(plannerMonth('2026-12-26', '2027-01-05')).toBe('2026-12-01');
    expect(plannerMonth('', '2027-01-05')).toBe('2027-01-01');
    expect(plannerMonth('2026-1', '2027-01-05')).toBe('2027-01-01');
  });
  it('lịch tháng 12/2026 bắt đầu thứ Ba (ô thứ Hai trống), đủ 31 ngày', () => {
    const m = plannerCalendar('2026-12-01');
    expect(m?.label).toBe('Tháng 12/2026');
    expect(m?.weeks[0]?.[0]).toBeNull();
    expect(m?.weeks[0]?.[1]).toBe('2026-12-01');
    expect(m?.weeks.flat().filter((d) => d !== null)).toHaveLength(31);
  });
  it('đủ ngày giờ thì gửi kiểm trùng; giờ kết thúc không sau giờ bắt đầu thì không', () => {
    expect(plannerTime('2026-12-26', '18:30', '20:00')).toEqual({
      date: '2026-12-26',
      start: '18:30',
      end: '20:00',
    });
    expect(plannerTime('2026-12-26', '20:00', '18:30')).toEqual({
      date: '2026-12-26',
      start: null,
      end: null,
    });
    expect(plannerTime('', '18:30', '20:00')).toEqual({ date: null, start: null, end: null });
  });
});
