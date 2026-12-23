import { describe, expect, it } from 'vitest';
import { cellOf, EMPTY_DRAFT, type ReviewCriterion, type ReviewStudent } from './review';
import { fillClass, fillStudent } from './reviewFill';

const criterion = (id: string): ReviewCriterion => ({
  criterion_id: id,
  name: id,
  group_code: 'THAI_DO',
  enabled: true,
  hint: null,
  levels: null,
});
const student = (id: string, attendance: string, scored?: number): ReviewStudent => ({
  student_id: id,
  full_name: id,
  attendance_code: attendance,
  attendance_name: null,
  scores: scored ? { a: { state: 'DA_DANH_GIA', score: scored } } : {},
  comment: null,
  improvement: null,
  average: null,
});

describe('điền nhanh bảng nhận xét (S07)', () => {
  const criteria = [criterion('a'), criterion('b')];
  it('«Điền cả lớp» chỉ điền ô trống của em có mặt, không đè mức đã chấm', () => {
    const students = [student('1', 'CO_MAT', 2), student('2', 'VANG_CO_PHEP')];
    const next = fillClass(EMPTY_DRAFT, students, criteria, 4);
    expect(cellOf(next, students[0]!, 'a').score).toBe(2);
    expect(cellOf(next, students[0]!, 'b').score).toBe(4);
    expect(cellOf(next, students[1]!, 'a').score).toBeNull();
  });
  it('điền một em thì ghi cả nhóm, kể cả ô đã chấm', () => {
    const one = student('1', 'DI_MUON', 2);
    const next = fillStudent(EMPTY_DRAFT, one, criteria, 5);
    expect([cellOf(next, one, 'a').score, cellOf(next, one, 'b').score]).toEqual([5, 5]);
  });
});
