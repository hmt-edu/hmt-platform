import { describe, expect, it } from 'vitest';
import {
  countdown,
  durationText,
  nextSessionOf,
  progressLine,
  progressTiles,
  myOpenTickets,
} from './homeLogic';
import type { TicketRow } from './ticketLogic';
import type { MySession } from './todayLogic';

const s = (id: string, extra: Partial<MySession> = {}): MySession => ({
  session_id: id,
  class_id: 'c',
  class_code: 'L1',
  subject_name: 'Toán',
  session_no: 2,
  session_date: '2026-11-30',
  start_time: '19:45:00',
  end_time: '21:15:00',
  type_code: 'CHINH',
  status_code: 'DA_CHOT',
  my_role: 'GIAO_VIEN',
  has_content: false,
  deadline_at: '2026-11-30T22:15:00Z',
  pending_reason: null,
  ...extra,
});
const at = (time: string) => new Date(`2026-11-30T${time}:00+07:00`);

describe('GV2-04 Trang chủ', () => {
  it('buổi tiếp theo bỏ buổi Hoàn thành và buổi đã hết giờ, buổi đang diễn ra vẫn tính', () => {
    const rows = [
      s('xong', { status_code: 'DONE' }),
      s('het-gio', { start_time: '17:00:00', end_time: '18:30:00' }),
      s('dang-day'),
      s('mai', { session_date: '2026-12-01' }),
    ];
    expect(nextSessionOf(rows, at('19:55'))?.session_id).toBe('dang-day');
    expect(nextSessionOf(rows, at('21:15'))?.session_id).toBe('mai');
    expect(nextSessionOf([], at('19:55'))).toBeNull();
  });

  it('đếm ngược tới giờ bắt đầu, tới giờ rồi thì đếm tới lúc hết', () => {
    expect(countdown(s('a'), at('19:55'))).toEqual({
      label: 'Kết thúc sau',
      value: '1 giờ 20 phút',
    });
    expect(countdown(s('a'), at('19:00'))).toEqual({ label: 'Bắt đầu sau', value: '45 phút' });
    expect(durationText(19 * 3_600_000)).toBe('19 giờ');
  });

  it('ô tiến độ: nhận xét chỉ đếm sau giờ dạy; không phải chấm BTVN thì để trống; buổi chưa có số liệu thì không có ô', () => {
    const progress = {
      attendance_done: 5,
      attendance_total: 8,
      content_done: true,
      review_done: 0,
      review_total: 8,
      homework_state: 'KHONG_GIAO',
      homework_done: 0,
      homework_total: 0,
    };
    const during = progressTiles(s('a', { progress }), at('19:55'));
    expect(during.map((t) => t.value)).toEqual(['5/8', 'Đã nhập', '—', '—', '—']);
    expect(during[0]?.note).toBe('Còn 3 em');
    expect(during[2]?.note).toBe('Sau giờ dạy');
    expect(progressTiles(s('a', { progress }), at('21:30'))[2]?.value).toBe('0/8');
    expect(progressTiles(s('a', { progress: null }), at('19:55'))).toEqual([]);
    expect(progressLine(s('a', { progress }), at('19:55'))).toBe('ĐD 5/8');
    expect(progressLine(s('a', { progress }), at('21:30'))).toBe('ĐD 5/8 · NX 0/8');
  });
});

describe('yêu cầu của tôi', () => {
  const ticket = (id: string, status_code: string, can_open: boolean) =>
    ({ id, status_code, can_open }) as TicketRow;

  it('chỉ lấy ba yêu cầu chưa đóng mà mình mở được, giữ thứ tự máy chủ', () => {
    const rows = [
      ticket('a', 'DANG_XU_LY', true),
      ticket('b', 'DA_GIAO', false),
      ticket('c', 'DA_DONG', true),
      ticket('d', 'DA_XU_LY', true),
      ticket('e', 'MOI', true),
      ticket('f', 'CHO_THONG_TIN', true),
    ];
    expect(myOpenTickets(rows).map((r) => r.id)).toEqual(['a', 'd', 'e']);
  });
});
