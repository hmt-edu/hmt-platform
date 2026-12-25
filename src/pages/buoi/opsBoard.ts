// BUOI-03 Điểm danh một buổi theo khung SOI2_BUOI15_* (Soi UX 2, Chat 14:59): hàm thuần cho bảng «bấm là lưu».
// Mỗi lần bấm gửi app.set_attendance_ops đúng các em vừa đổi; «Hoàn tác» gửi lại trạng thái trước đó (một bước).
import type { OpsEntry } from './useSessionData';
import type { OpsStudent } from './sessionTypes';

/** Mã trạng thái «Có mặt» trong danh mục ATTENDANCE_STATUS (cùng mã nút «Còn lại: Có mặt» dùng). */
export const PRESENT_CODE = 'CO_MAT';
/** Hai trạng thái vắng: dòng tự mở ô Lý do liên hệ và Ghi chú (khung BUOI15_dang_diem). */
export const ABSENT_CODES: readonly string[] = ['VANG_CO_PHEP', 'VANG_KHONG_PHEP'];

/** Trạng thái đang hiện của một em: bản vừa bấm (chưa kịp tải lại) đè bản máy chủ. */
export type StatusOverlay = Record<string, string | null>;
export const statusOf = (s: OpsStudent, overlay: StatusOverlay): string | null =>
  s.student_id in overlay ? (overlay[s.student_id] ?? null) : s.ops_status_code;

/** Câu tóm tắt dưới nút «Còn lại: Có mặt»: «12 có mặt, 1 muộn, 2 vắng · còn 3 chưa điểm danh». */
export function attendanceSummary(statuses: (string | null)[]): string {
  const n = (code: string) => statuses.filter((x) => x === code).length;
  const absent = statuses.filter((x) => x !== null && ABSENT_CODES.includes(x)).length;
  const rest = statuses.filter((x) => x === null).length;
  const parts = [
    n(PRESENT_CODE) > 0 ? `${n(PRESENT_CODE)} có mặt` : '',
    n('DI_MUON') > 0 ? `${n('DI_MUON')} muộn` : '',
    absent > 0 ? `${absent} vắng` : '',
  ].filter((x) => x !== '');
  const text = [parts.join(', '), rest > 0 ? `còn ${rest} chưa điểm danh` : '']
    .filter((x) => x !== '')
    .join(' · ');
  return text === '' ? '' : text.charAt(0).toUpperCase() + text.slice(1);
}

/** Một lần đổi trạng thái: gửi `next`, giữ `prev` để Hoàn tác. */
export type StatusChange = { next: OpsEntry[]; prev: OpsEntry[] };

/** Bấm một nút: đổi trạng thái một em. Bấm lại nút đang chọn thì không làm gì (vận hành không xoá về trống). */
export function changeOne(
  s: OpsStudent,
  overlay: StatusOverlay,
  code: string,
): StatusChange | null {
  const before = statusOf(s, overlay);
  if (before === code) return null;
  return {
    next: [{ student_id: s.student_id, status_code: code }],
    prev: [{ student_id: s.student_id, status_code: before }],
  };
}

/** «Còn lại: Có mặt»: mọi em chưa điểm danh thành Có mặt; em đã chọn giữ nguyên. */
export function markRestPresent(
  students: OpsStudent[],
  overlay: StatusOverlay,
): StatusChange | null {
  const rest = students.filter((s) => statusOf(s, overlay) === null);
  if (rest.length === 0) return null;
  return {
    next: rest.map((s) => ({ student_id: s.student_id, status_code: PRESENT_CODE })),
    prev: rest.map((s) => ({ student_id: s.student_id, status_code: null })),
  };
}

/** Trạng thái vận hành khác ô giáo viên (cả hai đã có): dòng ghi «Lệch»; giống nhau thì hết lệch ngay. */
export const isMismatch = (s: OpsStudent, overlay: StatusOverlay): boolean => {
  const mine = statusOf(s, overlay);
  return s.teacher_status_code !== null && mine !== null && mine !== s.teacher_status_code;
};

/**
 * Em đã có ghi chú ở màn Điểm danh một buổi: ghi chú vận hành hoặc «Ghi chú gửi giáo viên» (Tester dòng 15, staging 25/12:
 * biểu tượng ghi chú của em đã có ghi chú gửi GV trông như chưa có). Ghi chú gửi GV chỉ có chữ trắng thì coi như chưa có.
 */
export function hasOpsNote(s: OpsStudent, visibleNote: string | null | undefined): boolean {
  return (s.ops_note !== null && s.ops_note.trim() !== '') || (visibleNote ?? '').trim() !== '';
}
