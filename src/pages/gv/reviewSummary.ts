// Ô «Nhận xét» của bảng học sinh ở màn Buổi dạy (khung GV2-01): tiến độ từng em và chữ trên nút mở màn Chấm nhận xét.
import {
  EMPTY_DRAFT,
  isPresent,
  progressOfStudent,
  type ReviewCriterion,
  type ReviewStudent,
} from './review';

export type ReviewSummary = {
  text: string;
  note: string | null;
  tone: 'done' | 'partial' | 'none';
  /** null: không mở màn chấm (em vắng hoặc chưa điểm danh). */
  action: 'Nhận xét' | 'Sửa' | 'Xem' | null;
};

export function reviewSummary(
  student: ReviewStudent,
  criteria: ReviewCriterion[],
  editable: boolean,
): ReviewSummary {
  const blank = { note: null, tone: 'none' as const };
  if (student.attendance_code === null) {
    return { ...blank, text: 'Chờ điểm danh', action: null };
  }
  // Luật R-GV-04: em vắng không phải chấm.
  if (!isPresent(student)) return { ...blank, text: 'Không cần', action: null };
  const { done, total } = progressOfStudent(EMPTY_DRAFT, student, criteria);
  if (total > 0 && done === total) {
    const average =
      student.average === null
        ? null
        : `Điểm TB nhận xét ${student.average.toLocaleString('vi-VN', { maximumFractionDigits: 1 })}`;
    return {
      text: `Đủ ${done}/${total}`,
      note: average,
      tone: 'done',
      action: editable ? 'Sửa' : 'Xem',
    };
  }
  const action = editable ? 'Nhận xét' : 'Xem';
  if (done === 0) return { ...blank, text: 'Chưa nhận xét', action };
  return { text: `Mới ${done}/${total}`, note: 'Chưa đủ tiêu chí', tone: 'partial', action };
}
