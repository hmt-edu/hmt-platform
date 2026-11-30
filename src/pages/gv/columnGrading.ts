// Logic thuần của «Chấm theo cột» ở màn Buổi dạy (khung GV2-01_cham_theo_cot, GHI_CHU_CHO_CODE mục f).
import {
  applyClassLevel,
  EMPTY_DRAFT,
  GROUP_ORDER,
  isEnabled,
  isPresent,
  missingCriteria,
  type ReviewCriterion,
  type ReviewDraft,
  type ReviewStudent,
} from './review';

/** Cột của bảng: tiêu chí đang bật, xếp theo ba nhóm. */
export function gridColumns(draft: ReviewDraft, criteria: ReviewCriterion[]): ReviewCriterion[] {
  return GROUP_ORDER.flatMap((group) => criteria.filter((c) => c.group_code === group)).filter(
    (c) => isEnabled(draft, c),
  );
}

/** «Điền ô trống với mức N» cho các cột chọn: không đè ô đã chấm, không chạm em vắng hay chưa điểm danh. */
export function fillBlankCells(
  draft: ReviewDraft,
  students: ReviewStudent[],
  columns: ReviewCriterion[],
  level: number,
): ReviewDraft {
  return columns.reduce(
    (next, column) => applyClassLevel(next, students, column.criterion_id, level),
    draft,
  );
}

/** «Chỉ em còn thiếu»: xét theo bản ĐÃ LƯU để dòng không biến mất ngay lúc đang gõ. */
export function visibleRows(
  students: ReviewStudent[],
  criteria: ReviewCriterion[],
  onlyMissing: boolean,
): ReviewStudent[] {
  if (!onlyMissing) return students;
  return students.filter(
    (s) => isPresent(s) && missingCriteria(EMPTY_DRAFT, s, criteria).length > 0,
  );
}

/** Mức gõ vào ô: lấy ký tự cuối nếu là 1–5, còn lại bỏ qua. */
export function typedLevel(text: string): number | null {
  const last = text.slice(-1);
  return /^[1-5]$/.test(last) ? Number(last) : null;
}
