// Kiểu dữ liệu app.teacher_student_dashboard (mig 756) phần giao diện đang dùng, và cách đặt chữ. Máy chủ tính mọi số.
import type { TagTone } from '../../ui/Data';
import { pointText } from './studentStatText';

export type DashboardMessage = {
  session_id: string;
  session_no: number | null;
  session_date: string;
  exported_at: string;
  exported_by_name: string | null;
  is_substitute: boolean;
  parent_message: string | null;
};

export type ExamRow = {
  session_id: string;
  session_no: number | null;
  session_date: string;
  scope_text: string | null;
  max_score: number;
  entry_mode: 'TONG' | 'NHOM';
  max_memory: number;
  max_understand: number;
  max_apply: number;
  attendance_code: string | null;
  score: {
    total: number;
    memory: number | null;
    understand: number | null;
    apply: number | null;
  } | null;
  class_avg: number | null;
  diff: number | null;
  rank: number | null;
  graded_count: number;
  comment: string | null;
};

export type ExamBin = { low: number | null; high: number | null; count: number };

export type StudentExams = {
  summary: {
    count: number;
    avg: number | null;
    class_avg: number | null;
    max_score: number | null;
  };
  distribution: {
    session_id: string;
    graded_count: number;
    own_bin: number | null;
    bins: ExamBin[];
  } | null;
  rows: ExamRow[];
};

export type GroupCode = 'THAI_DO' | 'TIEP_THU' | 'VAN_DUNG';

export type DashboardSession = {
  session_id: string;
  session_no: number | null;
  session_date: string;
  attendance_code: string | null;
  attendance_name: string | null;
  class_attendance: { present: number; total: number; rate: number | null } | null;
  groups: {
    own: Partial<Record<GroupCode, number | null>>;
    class: Partial<Record<GroupCode, number | null>>;
  };
  homework: {
    status_code: string | null;
    status_name: string | null;
    score: number | null;
    class_avg: number | null;
  } | null;
};

export type CriterionAvg = {
  group_code: string;
  name: string;
  sort_order: number;
  own_avg: number | null;
  class_avg: number | null;
};

/** Ba tỷ lệ của một khoảng (app.student_period_rates, mig 841); chưa có số thì null. */
export type PeriodRates = {
  attendance_rate: number | null;
  homework_rate: number | null;
  review_avg: number | null;
};

/** Khoá `compare` của app.teacher_student_dashboard: so với khoảng liền trước cùng độ dài. null khi khoảng lọc không có đủ hai đầu. */
export type PeriodCompare = {
  prev_from: string;
  prev_to: string;
  current: PeriodRates;
  prev: PeriodRates;
};

/** Một tiêu chí của «So sánh với lớp» (app.student_criteria_compare, mig 841). band do máy chủ quyết theo tham số cấu hình. */
export type CriterionCompare = {
  criterion_id: string;
  name: string;
  group_code: string;
  sort_order: number;
  own_avg: number | null;
  class_avg: number | null;
  band: 'CAO_HON' | 'TUONG_DUONG' | 'THAP_HON' | null;
};

/** Một dòng «Hoạt động gần đây» (app.teacher_student_activity, mig 841). Chữ do giao diện ghép từ kind, code, score. */
export type StudentActivity = {
  kind: 'NHAN_XET' | 'BTVN' | 'KIEM_TRA' | 'DIEM_DANH';
  session_id: string;
  session_no: number | null;
  session_date: string;
  code: string | null;
  score: number | null;
};

export type StudentDashboard = {
  attendance_counts: Record<string, { count: number; session_nos: number[] } | undefined>;
  absent_streak: { count: number; session_nos: number[] };
  review_change: { window: number; trend: 'TANG' | 'GIAM' | 'NGANG' | null; diff: number | null };
  sessions: DashboardSession[];
  criteria: CriterionAvg[];
  exams: StudentExams;
  messages: DashboardMessage[];
  /** Có từ mig 841; thiếu hoặc null thì không hiện mũi tên so sánh. */
  compare?: PeriodCompare | null;
};

/** "Buổi 3, 11"; không có buổi nào thì «—». */
export function numbersText(nos: number[]): string {
  return nos.length === 0 ? '—' : `Buổi ${nos.join(', ')}`;
}

/** Nhãn xu hướng điểm nhận xét: hướng do máy chủ quyết (ngưỡng là tham số cấu hình); chưa có đợt trước thì không có nhãn. */
export function reviewChangeTag(
  change: StudentDashboard['review_change'],
): { text: string; tone: TagTone } | null {
  const { trend, diff } = change;
  if (trend === null || diff === null) return null;
  if (trend === 'NGANG') return { text: 'Giữ nguyên', tone: 'neutral' };
  return trend === 'TANG'
    ? { text: `Tăng ${pointText(Math.abs(diff))}`, tone: 'success' }
    : { text: `Giảm ${pointText(Math.abs(diff))}`, tone: 'warning' };
}

/** "Xuất bởi Tên" hoặc "Xuất bởi Tên (xuất thay)"; dòng cũ không lưu người xuất thì không ghi. */
export function exporterText(
  m: Pick<DashboardMessage, 'exported_by_name' | 'is_substitute'>,
): string | null {
  if (!m.exported_by_name) return null;
  return `Xuất bởi ${m.exported_by_name}${m.is_substitute ? ' (xuất thay)' : ''}`;
}

/** Điểm kiểm tra: ít nhất một, nhiều nhất hai chữ số thập phân ("7,0", "7,25"); chưa có thì «—». */
export function examNumber(n: number | null): string {
  return n === null
    ? '—'
    : new Intl.NumberFormat('vi-VN', { minimumFractionDigits: 1, maximumFractionDigits: 2 }).format(
        // allow-number: số chữ số thập phân hiển thị
        n,
      );
}

/** Chênh so với TB lớp của một bài: "Cao hơn 0,3", "Thấp hơn 0,4", "Bằng lớp". */
export function diffTag(diff: number | null): { text: string; tone: TagTone } | null {
  if (diff === null) return null;
  if (diff === 0) return { text: 'Bằng lớp', tone: 'neutral' };
  return diff > 0
    ? { text: `Cao hơn ${examNumber(diff)}`, tone: 'success' }
    : { text: `Thấp hơn ${examNumber(-diff)}`, tone: 'warning' };
}

/** Điểm của một phần khi chấm theo 3 nhóm: "2,5/3"; bài nhập điểm tổng thì không có phần:
 * chỉ cột đầu (Nhận biết) ghi «Nhập điểm tổng», hai cột kia «—» (UX HS-3, khung GV2-05_ho_so_tab_kiem_tra). */
export function partText(row: ExamRow, part: 'memory' | 'understand' | 'apply'): string {
  if (row.entry_mode !== 'NHOM') return part === 'memory' ? 'Nhập điểm tổng' : '—';
  const value = row.score?.[part] ?? null;
  return value === null ? '—' : `${examNumber(value)}/${row[`max_${part}`]}`;
}

/** Vì sao bài chưa có điểm: em vắng buổi kiểm tra (không tự nhận 0, R-GV-04) hoặc chưa chấm. */
export function noScoreText(row: Pick<ExamRow, 'attendance_code'>): string {
  return row.attendance_code?.startsWith('VANG') ? 'Vắng, không có điểm' : 'Chưa chấm';
}

/** Tên một khoảng phổ điểm theo khung: "Dưới 5", "5 – 6,4", "9 – 10". */
export function binLabel(bin: ExamBin, max: number): string {
  const whole = (n: number) => new Intl.NumberFormat('vi-VN').format(n);
  const STEP = 0.1; // allow-number: bước hiển thị cận trên của khoảng, theo khung
  if (bin.low === null) return `Dưới ${whole(bin.high ?? max)}`;
  if (bin.high === null) return `${whole(bin.low)} – ${whole(max)}`;
  return `${whole(bin.low)} – ${whole(Math.round((bin.high - STEP) * 10) / 10)}`; // allow-number: làm tròn một chữ số
}

/** Chữ cho thẻ «Điểm kiểm tra TB» (tab này và tab Tổng quan). */
export function examSummaryCard(summary: StudentExams['summary']): {
  value: string;
  note: string;
} {
  if (summary.count === 0) return { value: '—', note: 'Chưa có bài kiểm tra có điểm' };
  if (summary.avg === null)
    return { value: '—', note: `${summary.count} bài khác thang điểm, không tính trung bình` };
  return {
    value: `${examNumber(summary.avg)}/${summary.max_score}`,
    note: `${summary.count} bài · lớp ${examNumber(summary.class_avg)}`,
  };
}

/** Mũi tên so với khoảng liền trước ở thẻ số: "↑ 2%", "↓ 0,2"; bằng nhau «— không đổi»; thiếu một đầu thì không có nhãn. */
export function deltaTag(
  current: number | null | undefined,
  prev: number | null | undefined,
  unit: 'PERCENT' | 'POINT',
): { text: string; tone: TagTone } | null {
  if (current == null || prev == null) return null;
  const diff = current - prev;
  const shown =
    unit === 'PERCENT' ? Math.round(Math.abs(diff)) : Math.round(Math.abs(diff) * 10) / 10; // allow-number: làm tròn hiển thị
  if (shown === 0) return { text: '— không đổi', tone: 'neutral' };
  const body = unit === 'PERCENT' ? `${shown}%` : pointText(shown);
  return diff > 0 ? { text: `↑ ${body}`, tone: 'success' } : { text: `↓ ${body}`, tone: 'warning' };
}

/** Nhãn «Cao hơn lớp / Tương đương / Thấp hơn lớp» theo band của máy chủ; chưa đủ điểm thì không có nhãn. */
export function bandTag(band: CriterionCompare['band']): { text: string; tone: TagTone } | null {
  if (band === 'CAO_HON') return { text: 'Cao hơn lớp', tone: 'success' };
  if (band === 'THAP_HON') return { text: 'Thấp hơn lớp', tone: 'warning' };
  if (band === 'TUONG_DUONG') return { text: 'Tương đương', tone: 'neutral' };
  return null;
}

const ACTIVITY_KIND: Record<StudentActivity['kind'], string> = {
  NHAN_XET: 'Nhận xét',
  BTVN: 'BTVN',
  KIEM_TRA: 'Kiểm tra',
  DIEM_DANH: 'Điểm danh',
};
const ACTIVITY_TONE: Record<StudentActivity['kind'], TagTone> = {
  NHAN_XET: 'brand',
  BTVN: 'success',
  KIEM_TRA: 'info',
  DIEM_DANH: 'neutral',
};
// Tên trạng thái điểm danh và BTVN (danh mục hệ thống, mã không đổi); mã lạ thì không ghi trạng thái.
const ACTIVITY_CODE: Record<string, string> = {
  CO_MAT: 'Có mặt',
  DI_MUON: 'Đi muộn',
  VANG_CO_PHEP: 'Vắng có phép',
  VANG_KHONG_PHEP: 'Vắng không phép',
  DA_CHAM: 'Đã chấm',
  LAM_CHUA_XONG: 'Làm chưa xong',
  KHONG_LAM: 'Không làm',
  NOP_SAU: 'Nộp sau',
};

/** Chữ một dòng hoạt động: tiêu đề, dòng phụ, nhãn loại. Điểm và số buổi lấy từ máy chủ, giao diện chỉ ghép chữ. */
export function activityText(a: StudentActivity): {
  title: string;
  detail: string;
  kind: string;
  tone: TagTone;
} {
  const session = a.session_no === null ? 'buổi' : `buổi ${a.session_no}`;
  const status = a.code === null ? null : (ACTIVITY_CODE[a.code] ?? null);
  const score = a.score === null ? null : examNumber(a.score);
  const title =
    a.kind === 'NHAN_XET'
      ? `Nhận xét ${session}`
      : a.kind === 'BTVN'
        ? `BTVN ${session}`
        : a.kind === 'KIEM_TRA'
          ? `Điểm kiểm tra ${score ?? '—'}`
          : `${status ?? 'Điểm danh'} ${session}`;
  const parts = [
    a.session_date.slice(8, 10) + '/' + a.session_date.slice(5, 7), // allow-number: cắt chuỗi yyyy-mm-dd
    a.kind === 'BTVN' ? status : null,
    a.kind === 'BTVN' || a.kind === 'NHAN_XET' ? (score === null ? null : `Điểm ${score}`) : null,
  ].filter((x): x is string => x !== null);
  return {
    title,
    detail: parts.join(' · '),
    kind: ACTIVITY_KIND[a.kind],
    tone: ACTIVITY_TONE[a.kind],
  };
}
