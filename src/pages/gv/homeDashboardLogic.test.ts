import { describe, expect, it } from 'vitest';
import {
  classesAttendanceRate,
  focusSessionId,
  homeworkToGrade,
  sessionTarget,
  teachingTotals,
  TODAY_STATUS_TEXT,
  todayStatus,
} from './homeDashboardLogic';
import type { MyClass } from './classesLogic';
import type { MySession } from './todayLogic';

const now = new Date('2026-12-10T16:30:00+07:00');
const session = (id: string, start: string, end: string, more: Partial<MySession> = {}) =>
  ({
    session_id: id,
    session_date: '2026-12-10',
    start_time: `${start}:00`,
    end_time: `${end}:00`,
    status_code: 'DA_CHOT',
    ...more,
  }) as MySession;

describe('Trang chủ GV: trạng thái và nơi mở buổi', () => {
  const morning = session('sang', '08:30', '10:00');
  const running = session('dang', '16:00', '17:30', {
    progress: { review_done: 1, review_total: 3 },
  });
  const later = session('toi', '18:00', '19:30');
  const rows = [later, morning, running];

  it('tô nổi buổi đang diễn ra; ghi Còn thiếu, Đang diễn ra, Chưa bắt đầu', () => {
    const focus = focusSessionId(rows, now);
    expect(focus).toBe('dang');
    expect(todayStatus(morning, now, focus)).toBe('con_thieu');
    expect(todayStatus(running, now, focus)).toBe('dang');
    expect(todayStatus(later, now, focus)).toBe('chua');
  });

  it('V2: buổi đã hết giờ và đã làm đủ việc (work = DA_DU) ghi Đã đủ, không ghi Còn thiếu', () => {
    const full = {
      ...morning,
      fields: { work: { code: 'DA_DU', text: 'Đã đủ', tone: 'success' } },
    } as MySession;
    expect(todayStatus(full, now, null)).toBe('da_du');
    const partial = {
      ...morning,
      fields: { work: { code: 'CON_THIEU', text: 'Còn thiếu', tone: 'warning' } },
    } as MySession;
    expect(todayStatus(partial, now, null)).toBe('con_thieu');
  });

  it('Mig 1032: buổi đã chốt mà 0 em (work = KHONG_CO_EM) ghi «Không có em học», không ghi Còn thiếu', () => {
    const empty = {
      ...morning,
      fields: { work: { code: 'KHONG_CO_EM', text: 'Không có em học', tone: 'neutral' } },
    } as MySession;
    expect(todayStatus(empty, now, null)).toBe('khong_em');
    expect(TODAY_STATUS_TEXT.khong_em).toBe('Không có em học');
  });

  it('đang diễn ra, chưa nhận xét xong thì mở Buổi dạy', () => {
    expect(sessionTarget(running, now)).toBe('/gv/buoi/dang');
  });

  it('đã nhận xét xong, đã Hoàn thành, hoặc chưa vào thì mở Điểm danh', () => {
    const reviewed = { ...running, progress: { review_done: 3, review_total: 3 } };
    expect(sessionTarget(reviewed, now)).toBe('/gv/buoi/dang/diem-danh');
    expect(sessionTarget({ ...morning, status_code: 'DONE' }, now)).toBe('/gv/buoi/sang/diem-danh');
    expect(sessionTarget(later, now)).toBe('/gv/buoi/toi/diem-danh');
  });

  it('buổi Nháp, Huỷ mở Buổi dạy', () => {
    expect(sessionTarget({ ...later, status_code: 'NHAP' }, now)).toBe('/gv/buoi/toi');
    expect(sessionTarget({ ...later, status_code: 'HUY_CO_PHI' }, now)).toBe('/gv/buoi/toi');
  });

  it('đếm lớp còn dạy, học sinh và số bài BTVN còn chấm', () => {
    const cls = (state: string, student_count: number) => ({ state, student_count }) as MyClass;
    expect(teachingTotals([cls('DANG_HOC', 12), cls('DA_KET_THUC', 9)])).toEqual({
      classes: 1,
      students: 12,
    });
    const hw = { homework_state: 'CAN_CHAM', homework_total: 10, homework_done: 4 };
    expect(
      homeworkToGrade(
        [
          session('a', '16:00', '17:30', { progress: hw }),
          session('b', '18:00', '19:30', { progress: hw }),
        ],
        now,
      ),
    ).toBe(6);
  });
});

describe('V5: chuyên cần chung cùng nguồn Lớp của tôi', () => {
  const cls = (state: string, present: number, total: number) =>
    ({ state, attendance: { present, total, rate: null } }) as MyClass;
  it('tổng có mặt / tổng buổi điểm danh của lớp còn dạy, làm tròn', () => {
    expect(classesAttendanceRate([cls('DANG_HOC', 9, 10), cls('DANG_HOC', 8, 10)])).toBe(85);
    expect(classesAttendanceRate([cls('DANG_HOC', 9, 10), cls('DA_KET_THUC', 0, 10)])).toBe(90);
  });
  it('chưa có buổi điểm danh: null', () => {
    expect(classesAttendanceRate([cls('DANG_HOC', 0, 0)])).toBeNull();
  });
});
