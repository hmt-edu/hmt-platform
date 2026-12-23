// LOP-02 tab Học sinh, Buổi học (khung SOI2_LOP02): gọi dữ liệu và hàm thuần.
import { formatNumber } from '../../lib/format';
import type { SessionRow } from '../buoi/sessionTypes';
import { useClassStudentPage, type ClassStudentRow } from './classStudents';

/** Số dòng một tab tải (bằng trần phân trang của danh sách). */
export const TAB_LIMIT = 100; // allow-number: trần phân trang danh sách (CLAUDE.md «tối đa 100»), không phải số nghiệp vụ

/** Chỉ em còn trong lớp (như mặc định LOP-09). */
const CURRENT = { state: ['DANG_HOC'] };

export function useClassStudentsTab(classId: string) {
  return useClassStudentPage(classId, CURRENT, 'hours_asc', 0, TAB_LIMIT);
}

/** Nhãn tab «Học sinh»: kèm số em sắp hết giờ (khung LOP02: «Học sinh · 2 sắp hết giờ»). */
export function expiringCount(rows: ClassStudentRow[] | undefined): number {
  return (rows ?? []).filter((r) => r.below_threshold === true).length;
}

/** «Có mặt» của một buổi: chỉ buổi Done có số chốt; buổi khác để trống. */
export function presentText(r: SessionRow): string {
  const p = r.progress;
  if (r.status_code !== 'DONE' || !p || p.attendance_total === undefined) return '';
  // app.session_progress: review_total = số em có mặt, attendance_total = sĩ số buổi.
  return `${formatNumber(p.review_total ?? 0)}/${formatNumber(p.attendance_total)}`;
}
