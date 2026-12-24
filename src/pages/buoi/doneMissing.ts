// BUOI-02 khung SOI2_BUOI02_done_thieu: mỗi điều còn thiếu để Done kèm liên kết tới chỗ làm.
// Máy chủ (app.session_missing, mig 907) trả câu chữ, chưa trả mã điều kiện: nhận biết theo chữ trong câu; câu lạ thì không có liên kết.
export type MissingTarget = 'attendance' | 'review' | null;

export function missingTarget(text: string): MissingTarget {
  const t = text.toLowerCase();
  if (t.includes('điểm danh')) return 'attendance';
  if (t.includes('nhận xét') || t.includes('chấm') || t.includes('btvn')) return 'review';
  return null;
}

/** Chữ liên kết theo khung: «Mở Điểm danh», «Mở nhận xét». */
export const MISSING_LINK_LABEL: Record<Exclude<MissingTarget, null>, string> = {
  attendance: 'Mở Điểm danh',
  review: 'Mở nhận xét',
};
