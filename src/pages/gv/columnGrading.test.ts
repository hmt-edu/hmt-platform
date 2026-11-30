import { describe, expect, it } from 'vitest';
import { cellOf, EMPTY_DRAFT, setCell, type ReviewStudent } from './review';
import { fillBlankCells, gridColumns, typedLevel, visibleRows } from './columnGrading';

const criterion = (id: string, group: string, enabled = true) => ({
  criterion_id: id,
  name: id,
  group_code: group,
  enabled,
  hint: null,
  levels: null,
});
const criteria = [
  criterion('vd', 'VAN_DUNG'),
  criterion('td', 'THAI_DO'),
  criterion('tat', 'TIEP_THU', false),
];

function student(id: string, extra: Partial<ReviewStudent> = {}): ReviewStudent {
  return {
    student_id: id,
    full_name: id,
    attendance_code: 'CO_MAT',
    attendance_name: 'Có mặt',
    scores: {},
    comment: null,
    improvement: null,
    average: null,
    ...extra,
  };
}

describe('Chấm theo cột', () => {
  it('cột xếp theo nhóm, bỏ tiêu chí tắt', () => {
    expect(gridColumns(EMPTY_DRAFT, criteria).map((c) => c.criterion_id)).toEqual(['td', 'vd']);
  });

  it('điền ô trống không đè ô đã chấm, không chạm em vắng (R-GV-04)', () => {
    const students = [student('a'), student('b', { attendance_code: 'VANG_CO_PHEP' })];
    const typed = setCell(EMPTY_DRAFT, 'a', 'td', { state: 'DA_DANH_GIA', score: 5 });
    const next = fillBlankCells(typed, students, gridColumns(typed, criteria), 3);
    expect(cellOf(next, students[0]!, 'td').score).toBe(5);
    expect(cellOf(next, students[0]!, 'vd').score).toBe(3);
    expect(cellOf(next, students[1]!, 'vd').state).toBe('CHUA_DANH_GIA');
  });

  it('«Chỉ em còn thiếu» bỏ em chấm đủ và em vắng', () => {
    const done = { state: 'DA_DANH_GIA' as const, score: 4 };
    const students = [
      student('du', { scores: { td: done, vd: done } }),
      student('thieu', { scores: { td: done } }),
      student('vang', { attendance_code: 'VANG_KHONG_PHEP' }),
    ];
    expect(visibleRows(students, criteria, true).map((s) => s.student_id)).toEqual(['thieu']);
    expect(visibleRows(students, criteria, false)).toHaveLength(3);
  });

  it('chỉ nhận mức 1 đến 5', () => {
    expect([
      typedLevel('4'),
      typedLevel('45'),
      typedLevel('6'),
      typedLevel('a'),
      typedLevel(''),
    ]).toEqual([4, 5, null, null, null]);
  });
});
