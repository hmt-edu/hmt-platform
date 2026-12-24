import { describe, expect, it } from 'vitest';
import { calendarWindowVn, eventScrollTop, vnToday, vnWall } from './calendarLogic';

// A26 (R-HT-07): cửa sổ tải của Calendar theo 00:00 giờ Việt Nam, không theo múi giờ máy. Chạy với TZ=UTC, America/Los_Angeles, Asia/Tokyo: kết quả như nhau.
// 18/11/2026 23:30 giờ Việt Nam = 16:30 UTC cùng ngày; 19/11/2026 01:00 giờ Việt Nam = 18/11 18:00 UTC (lúc ngày UTC còn hôm trước).
describe('vnToday', () => {
  it('23:30 giờ VN ngày 18 vẫn là ngày 18; 01:00 giờ VN ngày 19 là ngày 19 (dù UTC còn ngày 18)', () => {
    const a = vnToday(new Date('2026-11-18T16:30:00Z'));
    const b = vnToday(new Date('2026-11-18T18:00:00Z'));
    expect([a.getFullYear(), a.getMonth() + 1, a.getDate()]).toEqual([2026, 11, 18]);
    expect([b.getFullYear(), b.getMonth() + 1, b.getDate()]).toEqual([2026, 11, 19]);
  });
});

describe('calendarWindowVn (cửa sổ tải theo ngày giờ Việt Nam)', () => {
  const anchor19 = new Date(2026, 10, 19); // ngày lịch 19/11/2026
  it('chế độ Ngày: từ 00:00 VN ngày 19 (17:00 UTC ngày 18) đến 00:00 VN ngày 20', () => {
    const w = calendarWindowVn('day', anchor19);
    expect(w.from.toISOString()).toBe('2026-11-18T17:00:00.000Z');
    expect(w.to.toISOString()).toBe('2026-11-19T17:00:00.000Z');
  });
  it('chế độ Tuần: thứ Hai 16/11 đến hết chủ nhật 22/11 giờ VN', () => {
    const w = calendarWindowVn('week', anchor19);
    expect(w.from.toISOString()).toBe('2026-11-15T17:00:00.000Z');
    expect(w.to.toISOString()).toBe('2026-11-22T17:00:00.000Z');
  });
  it('chế độ Tháng: lưới sáu tuần phủ tháng 11/2026', () => {
    const w = calendarWindowVn('month', anchor19);
    expect(w.to.getTime() - w.from.getTime()).toBe(42 * 86_400_000); // 6 tuần
    expect(w.from.getTime()).toBeLessThanOrEqual(new Date('2026-10-31T17:00:00Z').getTime());
  });
});

describe('vnWall (sự kiện Calendar theo giờ treo tường Việt Nam, Q-172)', () => {
  it('00:30 VN ngày 19 (17:30 UTC ngày 18) vẫn ở ngày 19, giờ 00:30, dù máy ở múi giờ nào', () => {
    const w = vnWall(new Date('2026-11-18T17:30:00Z'));
    expect([w.getFullYear(), w.getMonth() + 1, w.getDate(), w.getHours(), w.getMinutes()]).toEqual([
      2026, 11, 19, 0, 30,
    ]);
  });
  it('23:30 VN ngày 18 (16:30 UTC cùng ngày) ở ngày 18, giờ 23:30', () => {
    const w = vnWall(new Date('2026-11-18T16:30:00Z'));
    expect([w.getDate(), w.getHours(), w.getMinutes()]).toEqual([18, 23, 30]);
  });
});

// Soi UX 2 (khung SOI2_TS05_lich_tuan, Chat 15:12 23/12): mở sẵn sao cho thấy phiếu muộn nhất; vừa khung thì thấy cả sớm nhất.
describe('eventScrollTop', () => {
  const ev = (h: number, m = 0, len = 60) => {
    const start = new Date(2026, 11, 21, h, m);
    return { start, end: new Date(start.getTime() + len * 60_000) };
  };
  it('sớm nhất và muộn nhất vừa khung: sớm nhất ở mép trên', () => {
    // 14:00–20:00 = 6 giờ = 288px, khung 512px.
    expect(eventScrollTop([ev(19), ev(14), ev(16)], 7, 48, 512)).toBe(7 * 48);
  });
  it('không vừa khung: cuộn để phiếu muộn nhất chạm mép dưới', () => {
    // 08:00 tới 23:00 không vừa khung 512px; đáy phiếu 22:00–23:00 ở (23 − 7) × 48 = 768px.
    expect(eventScrollTop([ev(8), ev(22)], 7, 48, 512)).toBe(768 - 512);
  });
  // Kiểm staging 20:05 23/12: phiếu 23:54–00:54 có giờ kết thúc 0 nên bị bỏ qua, lịch dừng ở phiếu 18:30.
  it('phiếu qua nửa đêm vẫn là phiếu muộn nhất: cuộn tới đáy lưới', () => {
    // 09:00 tới 24:00 không vừa khung 512px; đáy ở (24 − 7) × 48 = 816px.
    expect(eventScrollTop([ev(9), ev(18, 30), ev(23, 54)], 7, 48, 512)).toBe(816 - 512);
  });
  it('không có sự kiện: không cuộn', () => {
    expect(eventScrollTop([], 7, 48, 512)).toBe(0);
  });
});
