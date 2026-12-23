import { describe, expect, it } from 'vitest';
import { combineVn, parseTime, pickActivity, quickDays, vnToday } from './appointmentTime';

const labels = (now: string) =>
  quickDays(new Date(now)).map((d) => `${d.label}|${d.date.getDate()}/${d.date.getMonth() + 1}`);

describe('chọn nhanh ngày (theo ngày lịch Việt Nam)', () => {
  it('thứ Tư 14/10/2026: Hôm nay, Ngày mai, Ngày kia, rồi đủ từng ngày tới Tuần sau', () => {
    // 10:00 giờ Việt Nam thứ Tư 14/10/2026.
    expect(labels('2026-10-14T03:00:00Z')).toEqual([
      'Hôm nay|14/10',
      'Ngày mai|15/10',
      'Ngày kia|16/10',
      'T7 17/10|17/10',
      'CN 18/10|18/10',
      'T2 19/10|19/10',
      'T3 20/10|20/10',
      'Tuần sau|21/10',
    ]);
  });

  // Soi UX 22/12 (TS dòng 59): hôm nay T3 22/12 thì dãy cũ thiếu T6 25/12.
  it('thứ Ba 22/12/2026: không bỏ ngày nào (có T6 25/12)', () => {
    expect(labels('2026-12-22T03:00:00Z')).toEqual([
      'Hôm nay|22/12',
      'Ngày mai|23/12',
      'Ngày kia|24/12',
      'T6 25/12|25/12',
      'T7 26/12|26/12',
      'CN 27/12|27/12',
      'T2 28/12|28/12',
      'Tuần sau|29/12',
    ]);
  });
  it('00:30 sáng giờ Việt Nam (còn là hôm trước ở UTC) vẫn tính theo ngày Việt Nam', () => {
    const today = vnToday(new Date('2026-10-13T17:30:00Z'));
    expect([today.getFullYear(), today.getMonth() + 1, today.getDate()]).toEqual([2026, 10, 14]);
  });
  it('thứ Sáu: các ngày liên tiếp không trùng, kết thúc ở Tuần sau', () => {
    const out = labels('2026-10-16T03:00:00Z');
    expect(out.slice(0, 3)).toEqual(['Hôm nay|16/10', 'Ngày mai|17/10', 'Ngày kia|18/10']);
    expect(new Set(out).size).toBe(out.length);
    expect(out.slice(3)).toEqual([
      'T2 19/10|19/10',
      'T3 20/10|20/10',
      'T4 21/10|21/10',
      'T5 22/10|22/10',
      'Tuần sau|23/10',
    ]);
  });
});

describe('giờ và ghép ngày giờ theo giờ Việt Nam', () => {
  it('đọc giờ HH:mm; sai dạng thì null', () => {
    expect(parseTime('08:30')).toBe(510);
    expect(parseTime('00:00')).toBe(0);
    expect(parseTime('24:00')).toBeNull();
    expect(parseTime('8:30')).toBeNull();
    expect(parseTime('')).toBeNull();
  });
  it('ngày 15/10/2026 giờ 09:00 là 02:00 UTC (không theo múi giờ trình duyệt)', () => {
    expect(combineVn(new Date(2026, 9, 15), '09:00')?.toISOString()).toBe(
      '2026-10-15T02:00:00.000Z',
    );
    expect(combineVn(new Date(2026, 9, 15), '00:00')?.toISOString()).toBe(
      '2026-10-14T17:00:00.000Z',
    );
  });
  it('thiếu ngày hoặc giờ thì chưa có thời điểm', () => {
    expect(combineVn(null, '09:00')).toBeNull();
    expect(combineVn(new Date(2026, 9, 15), '')).toBeNull();
  });
});

describe('pickActivity', () => {
  const options = [{ value: 'GOI_DIEN' }, { value: 'ZALO' }];
  it('chưa chọn thì lấy mục đầu của danh sách hiện có', () => {
    expect(pickActivity('', options)).toBe('GOI_DIEN');
  });
  it('danh mục tải sau: lúc đầu rỗng, có danh sách rồi thì có mặc định (lỗi cũ: kẹt ở rỗng)', () => {
    expect(pickActivity('', [])).toBe('');
    expect(pickActivity('', options)).toBe('GOI_DIEN');
  });
  it('giữ mục đã chọn nếu còn trong danh sách, không thì về mục đầu', () => {
    expect(pickActivity('ZALO', options)).toBe('ZALO');
    expect(pickActivity('KHONG_CO', options)).toBe('GOI_DIEN');
  });
});

// Soi UX 22/12 (TS-L8 dòng 23, 47): «Gọi điện · Gọi điện» khi lịch không có tiêu đề riêng.
describe('tiêu đề lịch hẹn', () => {
  it('không lặp tên loại khi tiêu đề trùng hoặc trống', async () => {
    const { appointmentHeading } = await import('./appointmentTime');
    expect(appointmentHeading('Gọi điện', 'Gọi điện')).toBe('Gọi điện');
    expect(appointmentHeading('Gọi điện', '')).toBe('Gọi điện');
    expect(appointmentHeading('Gọi điện', null)).toBe('Gọi điện');
    expect(appointmentHeading('Gọi điện', 'Hỏi lịch học Toán')).toBe(
      'Gọi điện · Hỏi lịch học Toán',
    );
  });
});
