// Điền nhanh ở bảng nhận xét cả lớp (canvas «Cổng Giáo viên» S07): logic thuần trên bản nháp.
import {
  cellOf,
  isEnabled,
  isPresent,
  isRated,
  setCell,
  type ReviewCriterion,
  type ReviewDraft,
  type ReviewStudent,
} from './review';

const rated = (level: number) => ({ state: 'DA_DANH_GIA', score: level }) as const;

/** Một mức cho mọi tiêu chí đang bật của một nhóm, một em. */
export function fillStudent(
  draft: ReviewDraft,
  student: ReviewStudent,
  criteria: ReviewCriterion[],
  level: number,
): ReviewDraft {
  return criteria
    .filter((c) => isEnabled(draft, c))
    .reduce((d, c) => setCell(d, student.student_id, c.criterion_id, rated(level)), draft);
}

/** «Điền cả lớp»: chỉ điền ô còn trống của em có mặt, không đè mức đã chấm (R-GV-04: em vắng không chấm). */
export function fillClass(
  draft: ReviewDraft,
  students: ReviewStudent[],
  criteria: ReviewCriterion[],
  level: number,
): ReviewDraft {
  return students
    .filter(isPresent)
    .reduce(
      (d, s) =>
        criteria
          .filter((c) => isEnabled(d, c) && !isRated(cellOf(d, s, c.criterion_id)))
          .reduce((next, c) => setCell(next, s.student_id, c.criterion_id, rated(level)), d),
      draft,
    );
}
