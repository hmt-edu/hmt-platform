import { describe, expect, it } from 'vitest';
import {
  attendancePoints,
  commonMaxScore,
  groupPoints,
  homeworkPoints,
  segments,
} from './studentChartData';
import type { DashboardSession, ExamRow } from './studentDashboardData';

// Dữ liệu giả.
function s(over: Partial<DashboardSession>): DashboardSession {
  return {
    session_id: 's1',
    session_no: 1,
    session_date: '2026-11-02',
    attendance_code: 'CO_MAT',
    attendance_name: 'Có mặt',
    class_attendance: { present: 2, total: 3, rate: 66.7 },
    groups: { own: {}, class: {} },
    homework: null,
    ...over,
  };
}

describe('điểm vẽ biểu đồ hồ sơ học sinh', () => {
  it('nhóm tiêu chí: thiếu điểm là null, không phải 0', () => {
    const [p] = groupPoints([s({ groups: { own: {}, class: { THAI_DO: 3.5 } } })], 'THAI_DO');
    expect(p).toMatchObject({ label: 'B1', own: null, ref: 3.5, ownText: '—', refText: '3,5' });
  });
  it('đi học: vắng ở 0, đi học ở 100; trạng thái khác Có mặt luôn có chữ đánh dấu', () => {
    const points = attendancePoints([
      s({}),
      s({ attendance_code: 'DI_MUON', attendance_name: 'Đi muộn' }),
      s({ attendance_code: 'VANG_CO_PHEP' }),
      s({ attendance_code: 'VANG_KHONG_PHEP' }),
      s({ attendance_code: null, attendance_name: null, session_no: null }),
    ]);
    expect(points.map((p) => p.own)).toEqual([100, 100, 0, 0, null]);
    expect(points.map((p) => p.mark)).toEqual([undefined, 'M', 'P', 'K', undefined]);
    expect(points[4]).toMatchObject({ label: '02/11', ownText: 'Chưa điểm danh' });
  });
  it('BTVN: Không làm, Nộp sau, chưa có không vẽ chấm (R-GV-12)', () => {
    const hw = (status_code: string, score: number | null) => ({
      homework: { status_code, status_name: status_code, score, class_avg: null },
    });
    const points = homeworkPoints([
      s(hw('DA_CHAM', 4)),
      s(hw('LAM_CHUA_XONG', 3)),
      s(hw('KHONG_LAM', null)),
      s(hw('NOP_SAU', null)),
      s({}),
    ]);
    expect(points.map((p) => p.own)).toEqual([4, 3, null, null, null]);
    expect(points.map((p) => p.foot)).toEqual([undefined, undefined, '✕', '…', '–']);
    expect(points[1]?.mark).toBe('CX');
  });
  it('commonMaxScore và segments', () => {
    const row = (max_score: number) => ({ max_score }) as ExamRow;
    expect(commonMaxScore([row(10), row(10)])).toBe(10);
    expect(commonMaxScore([row(10), row(20)])).toBeNull();
    expect(commonMaxScore([])).toBeNull();
    expect(segments([1, 2, null, 3, null, null, 4])).toEqual([[0, 1], [3], [6]]);
  });
});
