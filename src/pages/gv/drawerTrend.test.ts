import { describe, expect, it } from 'vitest';
import { currentGroupAverages, previousGroupAverages, previousHomework } from './drawerTrend';
import { EMPTY_DRAFT, type ReviewCriterion, type ReviewStudent } from './review';
import type { DashboardSession } from './studentDashboardData';

const crit = (id: string, group: string, enabled = true): ReviewCriterion => ({
  criterion_id: id,
  name: id,
  group_code: group,
  enabled,
  hint: null,
  levels: null,
});

const student: ReviewStudent = {
  student_id: 'e1',
  full_name: 'Em giả',
  attendance_code: 'CO_MAT',
  attendance_name: 'Có mặt',
  scores: {
    a: { state: 'DA_DANH_GIA', score: 4 },
    b: { state: 'DA_DANH_GIA', score: 2 },
    c: { state: 'CHUA_DU_CAN_CU', score: null },
    d: { state: 'DA_DANH_GIA', score: 5 },
  },
  comment: null,
  improvement: null,
  average: null,
};

const ses = (
  id: string,
  date: string,
  own: DashboardSession['groups']['own'],
  homework: DashboardSession['homework'] = null,
): DashboardSession => ({
  session_id: id,
  session_no: null,
  session_date: date,
  attendance_code: null,
  attendance_name: null,
  class_attendance: null,
  groups: { own, class: {} },
  homework,
});

describe('ngăn kéo nhận xét: radar và BTVN buổi trước', () => {
  it('buổi này: TB từng nhóm chỉ từ ô Đã đánh giá ở tiêu chí đang bật', () => {
    const criteria = [
      crit('a', 'THAI_DO'),
      crit('b', 'THAI_DO'),
      crit('c', 'TIEP_THU'),
      crit('d', 'VAN_DUNG', false),
    ];
    expect(currentGroupAverages(EMPTY_DRAFT, student, criteria)).toEqual({
      THAI_DO: 3,
      TIEP_THU: null,
      VAN_DUNG: null,
    });
  });

  it('TB n buổi trước: bỏ buổi đang mở, buổi sau, buổi không có điểm; lấy n buổi gần nhất', () => {
    const sessions = [
      ses('s1', '2026-11-02', { THAI_DO: 1, TIEP_THU: 1, VAN_DUNG: 1 }),
      ses('s2', '2026-11-09', { THAI_DO: 3, TIEP_THU: 4 }),
      ses('s3', '2026-11-16', {}),
      ses('s4', '2026-11-23', { THAI_DO: 5, TIEP_THU: 2, VAN_DUNG: 3 }),
      ses('now', '2026-11-30', { THAI_DO: 1 }),
      ses('s6', '2026-12-07', { THAI_DO: 1 }),
    ];
    const r = previousGroupAverages(sessions, 'now', '2026-11-30', 2);
    expect(r.used).toBe(2);
    expect(r.averages).toEqual({ THAI_DO: 4, TIEP_THU: 3, VAN_DUNG: 3 });
    expect(previousGroupAverages(sessions, 'now', '2026-11-30', 0).used).toBe(0);
  });

  it('BTVN buổi trước: BTVN giao ở buổi liền trước, không có thì null', () => {
    const hw = { status_code: 'DA_CHAM', status_name: 'Đã chấm', score: 4, class_avg: 3.5 };
    const sessions = [
      ses('s1', '2026-11-16', {}),
      ses('s2', '2026-11-23', {}, hw),
      ses('now', '2026-11-30', {}),
    ];
    expect(previousHomework(sessions, 'now', '2026-11-30')).toEqual(hw);
    expect(previousHomework(sessions, 's1', '2026-11-16')).toBeNull();
  });

  it('BTVN buổi trước: đã giao mà chưa chấm thì trạng thái rỗng (không phải «không giao»)', () => {
    const pending = { status_code: null, status_name: null, score: null, class_avg: null };
    const sessions = [ses('s1', '2026-11-23', {}, pending), ses('now', '2026-11-30', {})];
    expect(previousHomework(sessions, 'now', '2026-11-30')?.status_code).toBeNull();
  });
});
