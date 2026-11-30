import { describe, expect, it } from 'vitest';
import {
  homeworkSessions,
  classFacts,
  scoreText,
  shortDate,
  timelinessLabel,
  type ClassOverview,
  splitSessions,
} from './classOverviewLogic';

const ses = (id: string, homework: string | null) =>
  ({
    id,
    session_no: 1,
    session_date: '2026-10-24',
    start_time: '18:00:00',
    end_time: '19:30:00',
    status_code: 'DONE',
    type_code: 'CHINH',
    type_name: null,
    deadline_at: 'x',
    timeliness: null,
    homework_text: homework,
  }) as ClassOverview['sessions'][number];

describe('GV-11: chữ hiển thị', () => {
  it('điểm TB: một chữ số thập phân, dấu phẩy; null không phải 0 (R-GV-02)', () => {
    expect(scoreText(4)).toBe('TB 4,0');
    expect(scoreText(3.75)).toBe('TB 3,8');
    expect(scoreText(null)).toBe('Chưa có điểm');
  });
  it('nhãn hạn: chỉ Trễ hạn có chữ; buổi Done/còn hạn không nhãn', () => {
    expect(timelinessLabel('TRE_HAN')).toBe('Trễ hạn');
    expect(timelinessLabel(null)).toBeNull();
  });
  it('lịch, ngày, BTVN', () => {
    expect(shortDate('2026-10-24')).toBe('24/10');
    expect(
      homeworkSessions([ses('a', 'Bài 1'), ses('b', null), ses('c', '   ')]).map((x) => x.id),
    ).toEqual(['a']);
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
    timeliness: null,
    homework_text: null,
  });
  it('lịch sử chỉ gồm buổi đã qua giờ bắt đầu hoặc Done; buổi sắp tới gần nhất trước', () => {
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
});
