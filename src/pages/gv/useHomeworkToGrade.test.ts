import { describe, expect, it } from 'vitest';
import { groupByClass, type HomeworkToGradeRow } from './useHomeworkToGrade';

const row = (class_id: string, session_no: number): HomeworkToGradeRow => ({
  class_id,
  class_code: `L-${class_id}`,
  subject_name: 'Toán',
  session_id: `s${session_no}`,
  session_no,
  session_date: '2026-12-10',
  given_session_no: session_no - 1,
  given_session_date: '2026-12-03',
  to_grade: 1,
  total: 3,
  graded: 2,
});

describe('groupByClass', () => {
  it('gom các buổi liền nhau của cùng một lớp, giữ thứ tự máy chủ', () => {
    const groups = groupByClass([row('a', 5), row('a', 4), row('b', 9)]);
    expect(groups.map((g) => [g.classId, g.rows.length])).toEqual([
      ['a', 2],
      ['b', 1],
    ]);
  });
  it('không có dòng thì không có nhóm', () => {
    expect(groupByClass([])).toEqual([]);
  });
});
