// Logic thuần của thẻ «Bài tập về nhà buổi trước» trên màn Nhận xét từng em: bản nháp một em, ô thống kê, em đã xong phần BTVN.
// Luật: R-GV-11 (trạng thái, điểm), R-V2-35 (buổi trước không giao BTVN thì không tính).
import {
  draftError,
  initialDraft,
  isRowDirty,
  needsScore,
  type Draft,
  type GradingRow,
  type GradingSheet,
  type SaveItem,
} from './homework';

/** Bản nháp BTVN của một em; null nếu em không có trong danh sách chấm BTVN. */
export const draftOf = (sheet: GradingSheet, drafts: Record<string, Draft>, studentId: string) => {
  const row = sheet.students.find((r) => r.student_id === studentId);
  return row ? (drafts[studentId] ?? initialDraft(row)) : null;
};

/** Ô thống kê «BTVN buổi trước · đã chấm x/y em»; null khi buổi trước không giao BTVN hoặc lớp mới buổi đầu (không tính). */
export function homeworkProgress(
  sheet: GradingSheet | null,
  drafts: Record<string, Draft>,
): { done: number; total: number } | null {
  if (!sheet || sheet.state !== 'CAN_CHAM') return null;
  const done = sheet.students.filter((row) => {
    const draft = drafts[row.student_id] ?? initialDraft(row);
    return draft.status !== null && draftError(draft) === null;
  }).length;
  return { done, total: sheet.students.length };
}

/** Em đã xong phần BTVN: buổi trước không giao, em không trong danh sách chấm, hoặc đã chọn trạng thái (và điểm nếu cần). */
export function isHomeworkDone(
  sheet: GradingSheet | null,
  studentId: string,
  drafts: Record<string, Draft>,
): boolean {
  if (!sheet || sheet.state !== 'CAN_CHAM') return true;
  const draft = draftOf(sheet, drafts, studentId);
  return draft === null || (draft.status !== null && draftError(draft) === null);
}

/**
 * Các em BTVN để tự lưu: đã đổi và đã chọn đủ (trạng thái, điểm nếu trạng thái có điểm). Em đang chọn dở (chưa có điểm) chờ tới khi đủ,
 * không chặn các em khác.
 */
export function readyHomeworkItems(rows: GradingRow[], drafts: Record<string, Draft>): SaveItem[] {
  return rows.flatMap((row) => {
    const draft = drafts[row.student_id];
    if (!draft || !isRowDirty(row, draft) || draft.status === null || draftError(draft) !== null)
      return [];
    return [
      {
        student_id: row.student_id,
        status_code: draft.status,
        score: needsScore(draft.status) ? draft.score : null,
        note: draft.note.trim(),
        expected_version: row.result?.version ?? 0,
      },
    ];
  });
}
