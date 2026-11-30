// Thứ tự ghi của nút Lưu ở màn Buổi dạy. Mỗi lần ghi, máy chủ xét tự Done ngay (R-GIO-06) và buổi Done thì từ chối lần ghi sau,
// nên phải ghi trước phần KHÔNG thể làm buổi đủ việc, và lần đầu hỏng thì dừng.
import { EXAM_FORM, type SessionOverview } from './sessionContent';

/**
 * Ghi nội dung trước khi máy chủ đã có nội dung, hoặc điểm danh trên máy chủ còn thiếu (ghi nội dung chưa thể làm buổi Done).
 * Chỉ khi điểm danh đã đủ mà chưa có nội dung thì ghi điểm danh trước (chưa có nội dung nên chưa Done).
 * Buổi Kiểm tra không đòi dòng nội dung (Q-252), điểm danh có thể làm Done ngay: luôn ghi nội dung trước.
 * Buổi thường chưa có nội dung mà bản nháp đang bị chặn: ghi điểm danh trước để không kẹt theo nội dung.
 */
export function contentGoesFirst(
  o: Pick<
    SessionOverview,
    'has_content' | 'attendance_marked' | 'attendance_total' | 'review_form'
  >,
  contentBlocked = false,
): boolean {
  if (o.review_form === EXAM_FORM) return true;
  if (o.has_content) return true;
  if (contentBlocked) return false;
  return o.attendance_marked < o.attendance_total;
}

/** Ghi lần lượt; mỗi việc trả true nếu đã ghi. Việc trước hỏng hoặc vướng xung đột thì không ghi việc sau. */
export async function runSaves(saves: (() => Promise<boolean>)[]): Promise<boolean> {
  for (const save of saves) {
    if (!(await save())) return false;
  }
  return true;
}
