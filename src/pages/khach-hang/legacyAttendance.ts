// Lớp dữ liệu tab «Điểm danh trước khi chuyển hệ thống» của hồ sơ học sinh (Q-196, mig 1102, hàm app.student_legacy_attendance).
// Chỉ xem: không trừ giờ, không vào tiền, báo cáo. Quyền do máy chủ kiểm (STUDENT · Xem Toàn hệ thống hoặc Cơ sở; giáo viên, phụ huynh bị chặn).
// Giao diện tab chờ khung Design SOI2_KH05_diem_danh_cu: file này chỉ có kiểu, hàm gọi và hàm trình bày thuần.
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { formatDate, formatMonth } from '../../lib/format';

/** Một dòng lịch sử: BUOI là một buổi của lớp riêng, THANG là tổng một tháng của lớp chung. */
export interface LegacyAttendanceRow {
  id: string;
  record_kind: 'BUOI' | 'THANG';
  occurred_on: string;
  session_date: string | null;
  start_time: string | null;
  subject_code: string | null;
  session_kind: string | null;
  teacher_text: string | null;
  class_name_legacy: string | null;
  symbol: string | null;
  note: string | null;
  year_month: string | null;
  present_count: number | null;
  absent_count: number | null;
}

/** Kết quả hàm đọc: đếm tính trên mọi dòng của em, không chỉ trang đang xem. */
export interface LegacyAttendancePage {
  total: number;
  symbol_counts: Record<string, number>;
  month_totals: { present: number; absent: number };
  rows: LegacyAttendanceRow[];
}

export const LEGACY_ATTENDANCE_KEY = 'student-legacy-attendance';

/** Trang lịch sử điểm danh cũ của một em; phân trang ở máy chủ. limit null (chưa đọc được tham số) thì chưa gọi. */
export function useStudentLegacyAttendance(
  studentId: string | undefined,
  offset: number,
  limit: number | null,
  enabled = true,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: [LEGACY_ATTENDANCE_KEY, studentId, offset, limit],
    enabled: enabled && studentId !== undefined && limit !== null,
    retry: false,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<LegacyAttendancePage>(supabase, 'student_legacy_attendance', {
        p_student_id: studentId,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

/** Thời điểm của dòng: buổi «dd/mm/yyyy hh:mm» (không có giờ thì chỉ ngày), tháng «mm/yyyy». */
export function legacyWhen(
  row: Pick<LegacyAttendanceRow, 'record_kind' | 'session_date' | 'start_time' | 'year_month'>,
): string {
  if (row.record_kind === 'THANG') return formatMonth(row.year_month);
  const day = formatDate(row.session_date);
  const time = row.start_time ? row.start_time.slice(0, 5) : '';
  return time ? `${day} ${time}` : day;
}

/** Đếm theo ký hiệu, nhiều nhất trước, bằng nhau thì theo ký hiệu. Ký hiệu giữ nguyên chữ của hệ thống cũ (không diễn giải). */
export function legacySymbolCounts(
  counts: Record<string, number>,
): { symbol: string; count: number }[] {
  return Object.entries(counts)
    .map(([symbol, count]) => ({ symbol, count }))
    .sort((a, b) => b.count - a.count || a.symbol.localeCompare(b.symbol, 'vi'));
}

/** Có dòng tháng (lớp chung) thì mới hiện tổng đi, nghỉ theo tháng. */
export function hasMonthTotals(page: Pick<LegacyAttendancePage, 'month_totals'>): boolean {
  return page.month_totals.present + page.month_totals.absent > 0;
}
