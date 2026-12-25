import { describe, expect, it } from 'vitest';
import { hasMonthTotals, legacySymbolCounts, legacyWhen } from './legacyAttendance';

describe('lịch sử điểm danh trước khi chuyển hệ thống (mig 1102)', () => {
  it('dòng buổi hiện ngày và giờ bắt đầu, bỏ giây', () => {
    expect(
      legacyWhen({
        record_kind: 'BUOI',
        session_date: '2026-03-04',
        start_time: '18:30:00',
        year_month: null,
      }),
    ).toBe('04/03/2026 18:30');
  });

  it('dòng buổi không có giờ thì chỉ hiện ngày', () => {
    expect(
      legacyWhen({
        record_kind: 'BUOI',
        session_date: '2026-03-04',
        start_time: null,
        year_month: null,
      }),
    ).toBe('04/03/2026');
  });

  it('dòng tháng của lớp chung hiện tháng/năm', () => {
    expect(
      legacyWhen({
        record_kind: 'THANG',
        session_date: null,
        start_time: null,
        year_month: '2026-05-01',
      }),
    ).toBe('05/2026');
  });

  it('đếm ký hiệu: nhiều nhất trước, bằng nhau theo ký hiệu, giữ nguyên chữ cũ', () => {
    expect(legacySymbolCounts({ P: 2, X: 5, K: 2 })).toEqual([
      { symbol: 'X', count: 5 },
      { symbol: 'K', count: 2 },
      { symbol: 'P', count: 2 },
    ]);
    expect(legacySymbolCounts({})).toEqual([]);
  });

  it('chỉ hiện tổng theo tháng khi có số đi hoặc nghỉ', () => {
    expect(hasMonthTotals({ month_totals: { present: 0, absent: 0 } })).toBe(false);
    expect(hasMonthTotals({ month_totals: { present: 0, absent: 1 } })).toBe(true);
  });
});
