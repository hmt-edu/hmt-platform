// Số liệu phụ của ngăn kéo nhận xét một em (khung GV2-01_ngan_keo): radar «So với trung bình n buổi trước» và «BTVN buổi trước».
// Buổi này lấy từ ô đang chấm (chưa lưu cũng hiện); các buổi trước và BTVN lấy từ app.teacher_student_dashboard (mig 756), không gọi thêm hàm.
// Số buổi so sánh là tham số teacher_trend_review_window, máy chủ trả trong review_change.window.
import {
  cellOf,
  GROUP_ORDER,
  isEnabled,
  type ReviewCriterion,
  type ReviewDraft,
  type ReviewStudent,
} from './review';
import type { DashboardSession, GroupCode } from './studentDashboardData';

export type GroupAverages = Record<GroupCode, number | null>;

function mean(values: number[]): number | null {
  return values.length === 0 ? null : values.reduce((a, b) => a + b, 0) / values.length;
}

/** Điểm trung bình từng nhóm tiêu chí của buổi đang chấm: chỉ ô Đã đánh giá ở tiêu chí đang bật (R-GV-04). */
export function currentGroupAverages(
  draft: ReviewDraft,
  student: ReviewStudent,
  criteria: ReviewCriterion[],
): GroupAverages {
  const out = {} as GroupAverages;
  for (const group of GROUP_ORDER as GroupCode[]) {
    const scores = criteria
      .filter((c) => c.group_code === group && isEnabled(draft, c))
      .map((c) => cellOf(draft, student, c.criterion_id))
      .filter((cell) => cell.state === 'DA_DANH_GIA' && cell.score !== null)
      .map((cell) => cell.score as number);
    out[group] = mean(scores);
  }
  return out;
}

/** Các buổi trước buổi đang mở, mới nhất trước. */
function sessionsBefore(
  sessions: DashboardSession[],
  sessionId: string,
  sessionDate: string,
): DashboardSession[] {
  return sessions
    .filter((s) => s.session_id !== sessionId && s.session_date <= sessionDate)
    .sort((a, b) =>
      a.session_date < b.session_date ? 1 : a.session_date > b.session_date ? -1 : 0,
    );
}

/**
 * Trung bình từng nhóm trên `window` buổi gần nhất trước buổi này mà em có điểm nhóm đó (buổi vắng, buổi chưa chấm bỏ qua).
 * `used` là số buổi có ít nhất một nhóm có điểm.
 */
export function previousGroupAverages(
  sessions: DashboardSession[],
  sessionId: string,
  sessionDate: string,
  window: number,
): { averages: GroupAverages; used: number } {
  const scored = sessionsBefore(sessions, sessionId, sessionDate)
    .filter((s) => (GROUP_ORDER as GroupCode[]).some((g) => s.groups.own[g] != null))
    .slice(0, Math.max(window, 0));
  const averages = {} as GroupAverages;
  for (const group of GROUP_ORDER as GroupCode[]) {
    averages[group] = mean(
      scored.map((s) => s.groups.own[group]).filter((v): v is number => v != null),
    );
  }
  return { averages, used: scored.length };
}

/**
 * Kết quả BTVN của em ở buổi liền trước (R-GV-12: BTVN tính ở buổi giao); null khi không có buổi trước.
 * Trạng thái rỗng KHÔNG có nghĩa là không giao: app.homework_result chỉ có dòng khi đã chấm, nên bài đã giao mà chưa chấm
 * cũng rỗng (Ra soát 01:06 01/12). Giao diện ghi «Chưa có kết quả BTVN buổi trước.», không khẳng định không giao.
 */
export function previousHomework(
  sessions: DashboardSession[],
  sessionId: string,
  sessionDate: string,
): DashboardSession['homework'] {
  const prev = sessionsBefore(sessions, sessionId, sessionDate)[0];
  return prev?.homework ?? null;
}
