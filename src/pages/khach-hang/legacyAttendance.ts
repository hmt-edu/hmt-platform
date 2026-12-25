// Lớp dữ liệu tab «Điểm danh cũ» của hồ sơ học sinh (Q-196; khung SOI2_KH05_diem_danh_cu; mig 1102, 1104 hàm app.student_legacy_attendance_tab).
// Chỉ xem: không trừ giờ, không vào tiền, báo cáo. Quyền, lọc, tổng và phân trang do máy chủ tính.
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { formatMonth } from '../../lib/format';

/** Trạng thái của ký hiệu cũ theo tham số legacy_attendance_present_symbols / _absent_symbols; null là ký hiệu khác (hiện nguyên chữ). */
export type LegacyState = 'CO_MAT' | 'NGHI' | null;

/** Một buổi của lớp riêng. */
export interface LegacyPrivateRow {
  id: string;
  session_date: string;
  start_time: string | null;
  subject_code: string | null;
  subject_name: string | null;
  session_kind: string | null;
  teacher_text: string | null;
  class_name_legacy: string | null;
  symbol: string;
  state: LegacyState;
  /** Nghỉ không phép theo tham số legacy_attendance_unexcused_symbols (mig 1108, mặc định KP): tô đỏ như khung. */
  unexcused: boolean;
  note: string | null;
}

/** Tổng một tháng của lớp chung. */
export interface LegacySharedRow {
  id: string;
  year_month: string;
  class_name_legacy: string;
  present_count: number;
  absent_count: number;
}

export interface LegacyCount {
  present: number;
  absent: number;
}
export interface LegacyTotals {
  private: LegacyCount;
  shared: LegacyCount;
}

/** Kết quả hàm đọc tab. totals_all trên mọi dòng của em; totals_filtered theo bộ lọc (Môn chỉ áp Lớp riêng). */
export interface LegacyAttendanceTab {
  first_month: string | null;
  kinds: { private: number; shared: number };
  months: string[];
  subjects: { code: string; name: string }[];
  totals_all: LegacyTotals;
  totals_filtered: LegacyTotals;
  private: { total: number; rows: LegacyPrivateRow[] };
  shared: { total: number; rows: LegacySharedRow[] };
}

export interface LegacyQuery {
  month: string;
  subject: string;
  privatePage: number;
  sharedPage: number;
}

export const LEGACY_ATTENDANCE_KEY = 'student-legacy-attendance';

/** Dữ liệu tab của một em. pageSize null (chưa đọc được tham số) thì chưa gọi. */
export function useLegacyAttendanceTab(studentId: string, q: LegacyQuery, pageSize: number | null) {
  const supabase = useDb();
  return useQuery({
    queryKey: [LEGACY_ATTENDANCE_KEY, studentId, q, pageSize],
    enabled: pageSize !== null,
    retry: false,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<LegacyAttendanceTab>(supabase, 'student_legacy_attendance_tab', {
        p_student_id: studentId,
        p_month: q.month || null,
        p_subject: q.subject || null,
        p_private_limit: pageSize,
        p_private_offset: (q.privatePage - 1) * (pageSize ?? 0),
        p_shared_limit: pageSize,
        p_shared_offset: (q.sharedPage - 1) * (pageSize ?? 0),
      }),
  });
}

/** Chữ ở cột Điểm danh (Chat 12:16 mục 4): Có mặt; Nghỉ (ký hiệu); ký hiệu khác giữ nguyên chữ của tệp. */
/** Màu nhãn cột Điểm danh (khung SOI2_KH05_diem_danh_cu): Có mặt xanh; nghỉ không phép đỏ; nghỉ khác vàng; ký hiệu khác xám. */
export function legacyStateTone(
  row: Pick<LegacyPrivateRow, 'state' | 'unexcused'>,
): 'success' | 'danger' | 'warning' | 'neutral' {
  if (row.state === 'CO_MAT') return 'success';
  if (row.state === 'NGHI') return row.unexcused ? 'danger' : 'warning';
  return 'neutral';
}

export function legacyStateLabel(row: Pick<LegacyPrivateRow, 'state' | 'symbol'>): string {
  if (row.state === 'CO_MAT') return 'Có mặt';
  if (row.state === 'NGHI') return `Nghỉ (${row.symbol})`;
  return row.symbol;
}

/** Giờ bắt đầu «hh:mm» (máy chủ trả hh:mm:ss). */
export function legacyTime(value: string | null): string {
  return value ? value.slice(0, 5) : '';
}

/**
 * Nhãn dòng tổng thứ hai (đang lọc). Chỉ ghi tháng như khung («Tháng 10/2026»); tên môn đứng cạnh nhóm Lớp riêng vì lọc Môn
 * không áp Lớp chung (Chat 13:19 25/12). Chỉ lọc Môn thì «Đang lọc». Không lọc thì rỗng (không hiện dòng).
 */
export function legacyFilterLabel(month: string, subjectName: string | null): string {
  if (month) return `Tháng ${formatMonth(month)}`;
  return subjectName ? 'Đang lọc' : '';
}

/** Ô lọc tháng: «Tháng mm/yyyy», giá trị là ngày 1 của tháng. */
export function legacyMonthOptions(months: string[]): { value: string; label: string }[] {
  return months.map((m) => ({ value: m, label: `Tháng ${formatMonth(m)}` }));
}

/** «Tổng từ tháng 6/2026»: tháng không có số 0 đầu như khung. */
export function legacySinceLabel(firstMonth: string | null): string {
  if (!firstMonth) return 'Tổng';
  const [mm, yyyy] = formatMonth(firstMonth).split('/');
  return `Tổng từ tháng ${Number(mm)}/${yyyy}`;
}
