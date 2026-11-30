import { describe, expect, it } from 'vitest';
import { customRange } from './studentDashboardLogic';
import type { CriterionAvg, DashboardSession } from './studentDashboardData';
import type { ProfileSession } from './studentProfileLogic';
import { highlightText, homeworkRows, missedHomework, reviewMatrix } from './studentTabsLogic';

// Dữ liệu giả lớp Toán.
function session(n: number, scores: [string, number | null][]): ProfileSession {
  return {
    session_id: `s${n}`,
    session_no: n,
    session_date: `2026-11-0${n}`,
    status_code: 'DONE',
    attendance_code: 'CO_MAT',
    attendance_name: 'Có mặt',
    criteria: scores.map(([name, score]) => ({
      name,
      score,
      state: score === null ? null : 'DA_DANH_GIA',
    })),
    homework: null,
  };
}
const criterion = (name: string, group_code: string, own_avg: number): CriterionAvg => ({
  name,
  group_code,
  own_avg,
  class_avg: own_avg,
  sort_order: 1,
});

describe('reviewMatrix', () => {
  const list = [
    session(3, [
      ['Tập trung', 4],
      ['Tính toán', 2],
    ]),
    session(2, [['Tập trung', null]]),
    session(1, [
      ['Tập trung', 3],
      ['Tên cũ', 5],
    ]),
  ];
  const matrix = reviewMatrix(list, [
    criterion('Tập trung', 'THAI_DO', 3.5),
    criterion('Tính toán', 'VAN_DUNG', 2),
  ]);

  it('chỉ lấy buổi có điểm, cũ trước, và không đổi danh sách gốc', () => {
    expect(matrix.columns.map((c) => c.session.session_no)).toEqual([1, 3]);
    expect(list.map((s) => s.session_no)).toEqual([3, 2, 1]);
  });
  it('xếp tiêu chí theo nhóm, ô trống là null, giữ điểm của tiêu chí tên cũ', () => {
    expect(matrix.groups.map((g) => g.title)).toEqual([
      'Thái độ',
      'Năng lực vận dụng',
      'Tiêu chí khác',
    ]);
    expect(matrix.groups[1]?.rows[0]).toEqual({ name: 'Tính toán', cells: [null, 2], avg: 2 });
    expect(matrix.groups[2]?.rows[0]?.cells).toEqual([5, null]);
  });
  it('điểm TB buổi tính trên các ô có điểm', () => {
    expect(matrix.columns.map((c) => c.avg)).toEqual([4, 3]);
  });
});

describe('highlightText', () => {
  it('nêu nhóm cao nhất và thấp nhất, bằng nhau thì nói đều', () => {
    expect(highlightText({ THAI_DO: 4, TIEP_THU: 3, VAN_DUNG: 3.5 })).toBe(
      'Cao: Thái độ · Thấp: Tiếp thu',
    );
    expect(highlightText({ THAI_DO: 3, TIEP_THU: 3 })).toBe('Đều các nhóm');
    expect(highlightText({ THAI_DO: 3 })).toBe('—');
    expect(highlightText(undefined)).toBe('—');
  });
});

describe('BTVN', () => {
  const hw = (n: number, status: string | null): DashboardSession => ({
    session_id: `s${n}`,
    session_no: n,
    session_date: `2026-11-0${n}`,
    attendance_code: 'CO_MAT',
    attendance_name: 'Có mặt',
    class_attendance: null,
    groups: { own: {}, class: {} },
    homework: { status_code: status, status_name: status, score: null, class_avg: null },
  });
  const list = [hw(1, 'KHONG_LAM'), hw(2, 'DA_CHAM'), hw(3, 'NOP_SAU'), hw(4, null)];

  it('bảng xếp mới trước và lọc theo trạng thái', () => {
    const numbers = (f: Parameters<typeof homeworkRows>[1]) =>
      homeworkRows(list, f).map((s) => s.session_no);
    expect(numbers('tat-ca')).toEqual([4, 3, 2, 1]);
    expect(numbers('chua-cham')).toEqual([4, 3]);
    expect(numbers('khong-lam')).toEqual([1]);
  });
  it('đếm bài không làm', () => {
    expect(missedHomework(list)).toEqual({ count: 1, session_nos: [1] });
  });
});

describe('customRange', () => {
  it('chỉ nhận ngày đúng dạng, để trống là không chặn', () => {
    expect(customRange('2026-11-01', '')).toMatchObject({ from: '2026-11-01', to: null });
    expect(customRange('hôm qua', null)).toMatchObject({ from: null, to: null });
  });
});
