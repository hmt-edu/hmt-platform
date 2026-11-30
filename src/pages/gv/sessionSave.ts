// Thứ tự ghi của nút Lưu ở màn Buổi dạy. Mỗi lần ghi, máy chủ xét tự Done ngay (R-GIO-06) và buổi Done thì từ chối lần ghi sau,
// nên phải ghi trước phần KHÔNG thể làm buổi đủ việc, và lần đầu hỏng thì dừng.
import type { SessionOverview } from './sessionContent';

/**
 * Ghi nội dung trước khi máy chủ đã có nội dung, hoặc điểm danh trên máy chủ còn thiếu (ghi nội dung chưa thể làm buổi Done).
 * Chỉ khi điểm danh đã đủ mà chưa có nội dung thì ghi điểm danh trước (chưa có nội dung nên chưa Done).
 */
export function contentGoesFirst(
  o: Pick<SessionOverview, 'has_content' | 'attendance_marked' | 'attendance_total'>,
): boolean {
  return o.has_content || o.attendance_marked < o.attendance_total;
}

/** Ghi lần lượt; mỗi việc trả true nếu đã ghi. Việc trước hỏng hoặc vướng xung đột thì không ghi việc sau. */
export async function runSaves(saves: (() => Promise<boolean>)[]): Promise<boolean> {
  for (const save of saves) {
    if (!(await save())) return false;
  }
  return true;
}
