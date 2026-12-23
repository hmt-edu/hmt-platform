import { describe, expect, it } from 'vitest';
import {
  classFacts,
  classSessionProgress,
  scoreText,
  shortDate,
  splitSessions,
  sessionToOpen,
  sessionPath,
  sessionByOtherTeacher,
} from './classOverviewLogic';

describe('GV-11: chữ hiển thị', () => {
  it('điểm TB: một chữ số thập phân, dấu phẩy; null không phải 0 (R-GV-02)', () => {
    expect(scoreText(4)).toBe('TB 4,0');
    expect(scoreText(3.75)).toBe('TB 3,8');
    expect(scoreText(null)).toBe('Chưa có điểm');
  });
  it('ngày ngắn', () => {
    expect(shortDate('2026-10-24')).toBe('24/10');
  });
});

describe('classFacts (Thông tin lớp)', () => {
  const slot = (room: string | null, teacher: string | null, assistant: string | null) => ({
    weekday: 1,
    start_time: '18:00:00',
    end_time: '19:30:00',
    room_name: room,
    teacher_name: teacher,
    assistant_name: assistant,
  });
  it('mỗi phòng, mỗi người một lần; trống thì bỏ', () => {
    expect(
      classFacts({ slots: [slot('P302', 'Cô Mai', null), slot('P302', 'Cô Mai', 'Thầy Anh')] }),
    ).toEqual({ rooms: 'P302', teachers: 'Cô Mai', assistants: 'Thầy Anh' });
    expect(classFacts({ slots: [] })).toEqual({ rooms: '', teachers: '', assistants: '' });
  });
});

describe('Lịch sử buổi và «Sắp tới» (C-27-27)', () => {
  const row = (id: string, session_date: string, status_code = 'DA_CHOT') => ({
    id,
    session_no: 1,
    session_date,
    start_time: '18:00:00',
    end_time: '19:30:00',
    status_code,
    type_code: 'CHINH',
    type_name: null,
    deadline_at: '2026-12-31T00:00:00Z',
    deadline: null,
    homework_text: null,
  });
  it('lịch sử chỉ gồm buổi đã qua giờ bắt đầu hoặc Hoàn thành; buổi sắp tới gần nhất trước', () => {
    const { past, upcoming } = splitSessions(
      [
        row('xa', '2026-12-13'),
        row('gan', '2026-12-06'),
        row('homNay', '2026-11-29'),
        row('done', '2026-11-30', 'DONE'),
        row('cu', '2026-11-22'),
      ],
      new Date('2026-11-29T18:30:00+07:00'),
    );
    expect(past.map((s) => s.id)).toEqual(['homNay', 'done', 'cu']);
    expect(upcoming.map((s) => s.id)).toEqual(['gan', 'xa']);
  });
  it('F3: «Buổi x/y» một chuẩn cho Chi tiết lớp và Hồ sơ học sinh: số buổi Done / tổng (không theo buổi đã qua giờ)', () => {
    const sessions = [
      row('a', '2026-11-22', 'DONE'),
      row('b', '2026-11-29'),
      row('c', '2026-12-06'),
    ];
    expect(classSessionProgress({ class: { total_sessions: 8 } as never, sessions })).toBe('1/8');
    expect(classSessionProgress({ class: { total_sessions: null } as never, sessions })).toBe('1');
  });
});

describe('GV11: buổi cho nút «Mở buổi»', () => {
  const s = (id: string, status_code: string, session_date: string) => ({
    id,
    status_code,
    session_date,
    start_time: '18:00:00',
  });
  const now = new Date('2026-12-10T05:00:00Z');
  it('ưu tiên buổi sắp tới gần nhất, bỏ buổi huỷ', () => {
    const rows = [
      s('xa', 'DA_CHOT', '2026-12-20'),
      s('huy', 'HUY', '2026-12-11'),
      s('gan', 'DA_CHOT', '2026-12-12'),
    ];
    expect(sessionToOpen(rows, now)).toBe('gan');
  });
  it('đang trong giờ học: mở đúng buổi hôm nay, không nhảy sang buổi tuần sau', () => {
    const during = new Date('2026-12-10T11:30:00Z'); // 18:30 giờ Việt Nam, buổi bắt đầu 18:00
    const rows = [s('tuan-sau', 'DA_CHOT', '2026-12-17'), s('hom-nay', 'DA_CHOT', '2026-12-10')];
    expect(sessionToOpen(rows, during)).toBe('hom-nay');
  });
  it('buổi hôm nay đã Done thì lấy buổi sắp tới; buổi cũ còn nợ không chặn buổi sắp tới', () => {
    const rows = [
      s('xong', 'DONE', '2026-12-10'),
      s('no', 'DA_CHOT', '2026-12-01'),
      s('sap', 'DA_CHOT', '2026-12-17'),
    ];
    expect(sessionToOpen(rows, new Date('2026-12-10T11:30:00Z'))).toBe('sap');
  });
  it('hết buổi sắp tới thì lấy buổi đã qua mà chưa Done; không có thì null', () => {
    expect(
      sessionToOpen([s('no', 'DA_CHOT', '2026-12-01'), s('ok', 'DONE', '2026-12-02')], now),
    ).toBe('no');
    expect(sessionToOpen([s('ok', 'DONE', '2026-12-02')], now)).toBeNull();
  });
});

describe('V2: đích khi bấm một buổi ở tab Buổi học', () => {
  it('Hoàn thành mở Điểm danh; Nháp và Đã chốt mở Buổi dạy', () => {
    expect(sessionPath({ id: 'x', status_code: 'DONE' })).toBe('/gv/buoi/x/diem-danh');
    expect(sessionPath({ id: 'x', status_code: 'NHAP' })).toBe('/gv/buoi/x');
    expect(sessionPath({ id: 'x', status_code: 'DA_CHOT' })).toBe('/gv/buoi/x');
  });
});

describe('V1: khoá buổi của giáo viên khác', () => {
  it('chỉ khoá khi máy chủ báo is_mine = false; buổi Huỷ của mình hay thiếu cờ không khoá', () => {
    expect(sessionByOtherTeacher({ is_mine: false })).toBe(true);
    expect(sessionByOtherTeacher({ is_mine: true })).toBe(false);
    expect(sessionByOtherTeacher({})).toBe(false);
  });
});
