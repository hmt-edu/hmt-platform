import { describe, expect, it } from 'vitest';
import {
  addDays,
  endsAt,
  formatDayComma,
  formatDayHeading,
  formatDeadline,
  sessionTitle,
  type MySession,
  sessionState,
} from './todayLogic';

const base: MySession = {
  session_id: 'x',
  class_id: 'c',
  class_code: 'CS5-2627-HINH-K09-CB-A-001',
  subject_name: 'Hình học',
  session_no: 6,
  session_date: '2026-10-24',
  start_time: '14:00:00',
  end_time: '15:30:00',
  type_code: 'CHINH',
  status_code: 'DA_CHOT',
  my_role: 'GIAO_VIEN',
  has_content: false,
  deadline_at: '2026-10-24T16:30:00Z',
  pending_reason: null,
};

describe('GV-02: chữ hiển thị', () => {
  it('tiêu đề ngày có thứ', () => {
    expect(formatDayHeading('2026-10-24')).toBe('Thứ Bảy 24/10');
    expect(formatDayHeading('2026-10-25')).toBe('Chủ Nhật 25/10');
    expect(formatDayComma('2026-12-05')).toBe('Thứ Bảy, 05/12');
  });
  it('cộng ngày qua tháng', () => {
    expect(addDays('2026-10-31', 1)).toBe('2026-11-01');
    expect(addDays('2026-11-10', 60)).toBe('2027-01-09');
  });
  it('tên buổi: môn, mã lớp, số buổi', () => {
    expect(sessionTitle(base)).toBe('Hình học · CS5-2627-HINH-K09-CB-A-001 · Buổi 6');
    expect(sessionTitle({ ...base, subject_name: null, session_no: null })).toBe(
      'CS5-2627-HINH-K09-CB-A-001',
    );
  });
  it('hạn cùng ngày chỉ ghi giờ, sang ngày khác ghi cả ngày (giờ Việt Nam)', () => {
    // 16:30Z = 23:30 giờ Việt Nam ngày 24/10; 20:30Z = 03:30 ngày 25/10.
    expect(formatDeadline('2026-10-24T16:30:00Z', '2026-10-24')).toBe('hạn 23:30');
    expect(formatDeadline('2026-10-24T20:30:00Z', '2026-10-24')).toBe('hạn 25/10 03:30');
  });
});

describe('thời điểm của buổi', () => {
  // Kết thúc 15:30 giờ Việt Nam = 08:30Z.
  it('ghép ngày và giờ kết thúc thành thời điểm theo giờ Việt Nam', () => {
    expect(endsAt(base).toISOString()).toBe('2026-10-24T08:30:00.000Z');
  });
});

describe('Nhãn buổi trên cổng giáo viên (C-27-27)', () => {
  const at = (status_code: string) => ({
    session_date: '2026-11-29',
    start_time: '18:00:00',
    status_code,
  });
  const before = new Date('2026-11-29T17:59:00+07:00');
  const started = new Date('2026-11-29T18:00:00+07:00');

  it('chưa tới giờ bắt đầu là sắp diễn ra, không phải «Cần hoàn tất»', () => {
    expect(sessionState(at('DA_CHOT'), before)).toBe('SAP_DIEN_RA');
  });
  it('đã qua giờ bắt đầu mà chưa Hoàn thành thì cần hoàn tất', () => {
    expect(sessionState(at('DA_CHOT'), started)).toBe('CAN_HOAN_TAT');
  });
  it('Hoàn thành và Huỷ không bao giờ cần hoàn tất', () => {
    expect(sessionState(at('DONE'), before)).toBe('DA_XONG');
    expect(sessionState(at('HUY_CO_PHI'), started)).toBe('DA_HUY');
    expect(sessionState(at('HUY_KHONG_PHI'), before)).toBe('DA_HUY');
  });
});
