// GV2-05 Chi tiết lớp, tab Học sinh: kiểu dữ liệu hàm app.teacher_class_student_stats (mig 745) và hàm hiển thị thuần.
// Máy chủ tính chuyên cần (R-GV-26), BTVN (R-GV-12), điểm nhận xét, xu hướng và lý do cần chú ý; tên em lấy từ app.teacher_class_overview. Không tính lại ở đây.
import type { TagTone } from '../../ui/Data';

export type StudentStat = {
  student_id: string;
  attendance: { present: number; total: number; rate: number | null };
  homework: { required: number; done: number; rate: number | null; avg_score: number | null };
  review_avg: number | null;
  trend: 'TANG' | 'GIAM' | 'NGANG' | null;
  attention: { code: string; text: string }[];
};

export type ClassStudentStats = { rows: StudentStat[] };

export type StudentRow = StudentStat & { full_name: string; no: number };

const ONE_DECIMAL = 1; // allow-number: số chữ số thập phân khi hiển thị điểm

/** Ghép tên vào số liệu, giữ thứ tự máy chủ (theo tên). Em chưa có tên trong danh sách lớp thì hiện «—». */
export function studentRows(
  stats: StudentStat[],
  students: { student_id: string; full_name: string }[],
): StudentRow[] {
  const names = new Map(students.map((s) => [s.student_id, s.full_name]));
  return stats.map((s, i) => ({ ...s, no: i + 1, full_name: names.get(s.student_id) ?? '—' }));
}

/** Tỷ lệ máy chủ đã tính, hiện số nguyên; chưa có dữ liệu thì «—», khác với 0%. */
export function percentText(rate: number | null): string {
  return rate === null ? '—' : `${Math.round(rate)}%`;
}

/** "3,5"; chưa có điểm thì «—» (ô trống không phải 0, R-GV-02). */
export function pointText(score: number | null): string {
  return score === null
    ? '—'
    : new Intl.NumberFormat('vi-VN', {
        minimumFractionDigits: ONE_DECIMAL,
        maximumFractionDigits: ONE_DECIMAL,
      }).format(score);
}

const TRENDS: Record<string, { label: string; tone: TagTone }> = {
  TANG: { label: 'Tăng', tone: 'success' },
  GIAM: { label: 'Giảm', tone: 'danger' },
  NGANG: { label: 'Giữ nguyên', tone: 'neutral' },
};

/** Máy chủ chỉ trả hướng (không trả mức chênh); chưa đủ buổi có điểm thì không có xu hướng. */
export function trendTag(trend: StudentStat['trend']): { label: string; tone: TagTone } | null {
  return trend ? (TRENDS[trend] ?? null) : null;
}
