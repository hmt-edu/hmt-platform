// GV2-05 Chi tiết lớp, tab Học sinh: kiểu dữ liệu hàm app.teacher_class_student_stats (mig 745) và hàm hiển thị thuần.
// Máy chủ tính chuyên cần (R-GV-26), BTVN (R-GV-12), điểm nhận xét, xu hướng và lý do cần chú ý; tên em lấy từ app.teacher_class_overview. Không tính lại ở đây.
import type { TagTone } from '../../ui/Data';

export type StudentStat = {
  student_id: string;
  attendance: { present: number; total: number; rate: number | null };
  homework: { required: number; done: number; rate: number | null; avg_score: number | null };
  review_avg: number | null;
  trend: 'TANG' | 'GIAM' | 'NGANG' | null;
  /** Mức chênh có dấu, máy chủ làm tròn một chữ số (migration 752). */
  trend_diff: number | null;
  attention: { code: string; text: string }[];
};

export type ClassStudentStats = {
  /** Dòng cả lớp máy chủ tính cùng công thức với từng em. */
  class?: {
    attendance: StudentStat['attendance'];
    homework: StudentStat['homework'];
    review_avg: number | null;
  };
  rows: StudentStat[];
};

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

/** «Tăng 0,2», «Giảm 1,0», «Giữ nguyên». Chưa đủ buổi có điểm thì không có xu hướng. Hướng và mức chênh do máy chủ tính. */
export function trendTag(
  trend: StudentStat['trend'],
  diff: number | null = null,
): { label: string; tone: TagTone } | null {
  const t = trend ? TRENDS[trend] : undefined;
  if (!t) return null;
  if (trend === 'NGANG' || diff === null) return t;
  return { ...t, label: `${t.label} ${pointText(Math.abs(diff))}` };
}

/** Chữ cảnh báo do máy chủ ghép sẵn có số thập phân dấu chấm («giảm 2.4 mức»): đổi sang dấu phẩy kiểu vi-VN. */
export function viDecimals(text: string): string {
  return text.replace(/(\d)\.(\d)/g, '$1,$2');
}

export type StudentStatus = 'TOT' | 'CAN_QUAN_TAM' | 'DIEM_GIAM';

const STATUS_TAGS: Record<StudentStatus, { label: string; tone: TagTone }> = {
  TOT: { label: 'Tốt', tone: 'success' },
  CAN_QUAN_TAM: { label: 'Cần quan tâm', tone: 'warning' },
  DIEM_GIAM: { label: 'Điểm giảm', tone: 'danger' },
};

/**
 * Trạng thái một em ở tab Học sinh (artifact GV11): xu hướng GIẢM → «Điểm giảm»; còn lại, máy chủ có cảnh báo «cần chú ý» →
 * «Cần quan tâm»; không có gì → «Tốt». Chỉ gom hai tín hiệu máy chủ đã tính (trend, attention), không tính lại ở đây.
 */
export function studentStatus(s: Pick<StudentStat, 'trend' | 'attention'>): StudentStatus {
  if (s.trend === 'GIAM') return 'DIEM_GIAM';
  return s.attention.length > 0 ? 'CAN_QUAN_TAM' : 'TOT';
}

export const studentStatusTag = (status: StudentStatus) => STATUS_TAGS[status];
export const STUDENT_STATUS_OPTIONS = (Object.keys(STATUS_TAGS) as StudentStatus[]).map((v) => ({
  value: v,
  label: STATUS_TAGS[v].label,
}));

/** Lọc danh sách em theo ô tìm (không dấu, không phân biệt hoa thường) và trạng thái; trạng thái rỗng là tất cả. */
export function filterStudents(rows: StudentRow[], search: string, status: string): StudentRow[] {
  const fold = (t: string) =>
    t
      .toLowerCase()
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .replace(/đ/g, 'd');
  const q = fold(search.trim());
  return rows.filter(
    (r) =>
      (q === '' || fold(r.full_name).includes(q)) && (status === '' || studentStatus(r) === status),
  );
}

/** Mã cảnh báo của app.student_attention theo từng tab (Nhận xét: điểm nhận xét giảm; BTVN: bỏ bài). */
export const ATTENTION_CODES = { review: 'NHAN_XET_GIAM', homework: 'BO_BTVN' } as const;

export type AttentionItem = { row: StudentRow; reason: string; status: StudentStatus };

/**
 * «Học sinh cần chú ý» của một tab (artifact GV11): các em có cảnh báo thuộc tab đó, lý do là chữ máy chủ đã ghép sẵn.
 * Tab Nhận xét thêm em có xu hướng điểm GIẢM (trạng thái «Điểm giảm»), em khác là «Cần quan tâm». Không tính lại số ở đây.
 */
export function attentionItems(rows: StudentRow[], kind: 'review' | 'homework'): AttentionItem[] {
  return rows.flatMap((row) => {
    const reasons = row.attention
      .filter((a) => a.code === ATTENTION_CODES[kind])
      .map((a) => viDecimals(a.text));
    const dropped = kind === 'review' && row.trend === 'GIAM';
    if (reasons.length === 0 && !dropped) return [];
    const reason = reasons.join('; ') || 'Điểm nhận xét giảm';
    return [{ row, reason, status: dropped ? ('DIEM_GIAM' as const) : ('CAN_QUAN_TAM' as const) }];
  });
}
