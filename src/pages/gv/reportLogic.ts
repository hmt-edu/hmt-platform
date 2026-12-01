// GV2-07 Báo cáo của tôi: kiểu dữ liệu bốn hàm đọc (migration 738, 739) và phần đặt chữ. Mọi số do máy chủ tính; ở đây chỉ chọn dòng và viết chữ.
import { dayChip } from './scheduleLogic';
import { hoursText } from './hoursLogic';

/** Buổi gọi tên trong ô số: «Lý K08 · Buổi 3». */
export type SessionRef = { class_code: string; session_no: number | null };

/** Kết quả một khâu (migration 738): null = khâu không áp dụng cho buổi. */
export type StageState = 'DUNG_HAN' | 'TRE_HAN' | 'CHUA_XONG' | 'CHUA_TOI_HAN' | null;
export type StageCounts = { on_time: number; late: number; missing: number; pending: number };
export type StageKey = 'attendance' | 'review' | 'homework';

export type ReportSummary = {
  month: string;
  hours: {
    sessions: number;
    hours: number;
    by_type: { type_code: string; type_name: string | null; sessions: number; hours: number }[];
    /** Migration 753 (không có khoá = máy chủ cũ). */
    substitute?: number;
    cancelled?: number;
    not_done?: { sessions: number; first: SessionRef | null };
  };
  on_time: {
    sessions: number;
    on_time: number;
    late: number;
    late_hours: number;
    unstamped: number;
    /** Migration 753. */
    max_late?: (SessionRef & { hours: number; session_id: string }) | null;
    overdue_open?: { sessions: number; first: SessionRef | null };
    stages: Record<StageKey | 'class_report', StageCounts>;
  };
  class_report: {
    sessions: number;
    exported: number;
    exported_on_time: number;
    /** Migration 753: phiếu từng em đã xuất trên số lượt em có mặt. */
    slips_exported?: number;
    slips_total?: number;
    rate: number | null;
  };
};

export type ReportSession = {
  session_id: string;
  session_date: string;
  start_time: string;
  end_time: string;
  class_id: string;
  class_code: string;
  subject_name: string | null;
  session_no: number | null;
  type_code: string;
  type_name: string | null;
  my_role: 'GIAO_VIEN' | 'TRO_GIANG';
  hours: number;
  late: boolean | null;
  late_hours: number | null;
  attendance_state: StageState;
  review_state: StageState;
  homework_state: StageState;
  class_report_exported_at: string | null;
  class_report_state: StageState;
};

type Rate = { rate: number | null };
export type ReportClass = {
  class_id: string;
  class_code: string;
  subject_name: string | null;
  /** Migration 753. */
  subject_code?: string;
  substitute?: number;
  sessions: number;
  hours: number;
  attendance: Rate & { present: number; total: number };
  homework: Rate & { required: number; done: number; avg_score: number | null };
  review_avg: { THAI_DO: number | null; TIEP_THU: number | null; VAN_DUNG: number | null };
  class_report: Rate & {
    sessions: number;
    exported: number;
    slips_exported?: number;
    slips_total?: number;
  };
};

export type ReportStudent = {
  student_id: string;
  student_code: string;
  full_name: string;
  class_id: string;
  class_code: string;
  attention: { code: string; text: string }[];
};

export type Page<Row> = { month: string; total: number; rows: Row[] };

/** Tên tab theo khung GV2-07 (GHI_CHU mục 1.3: tab cuối là «Xuất báo cáo»). */
export const REPORT_TABS = [
  { value: 'gio-day', label: 'Giờ dạy' },
  { value: 'dung-han', label: 'Đúng hạn' },
  { value: 'lop-hoc', label: 'Lớp học' },
  { value: 'hoc-sinh', label: 'Học sinh' },
  { value: 'xuat-bao-cao', label: 'Xuất báo cáo' },
] as const;
export type ReportTab = (typeof REPORT_TABS)[number]['value'];

export function reportTab(value: string | null): ReportTab {
  return REPORT_TABS.find((t) => t.value === value)?.value ?? 'gio-day';
}

const ONE_DECIMAL = new Intl.NumberFormat('vi-VN', {
  minimumFractionDigits: 1, // allow-number: số lẻ khi hiện
  maximumFractionDigits: 1, // allow-number: số lẻ khi hiện
});

/** "91,2%"; chưa có mẫu số thì "—". */
export function pctText(rate: number | null | undefined): string {
  return rate === null || rate === undefined ? '—' : `${ONE_DECIMAL.format(rate)}%`;
}

/** Điểm 1–5: "3,9"; chưa có thì "—". */
export function scoreText(score: number | null | undefined): string {
  return score === null || score === undefined ? '—' : ONE_DECIMAL.format(score);
}

/** "51,0 giờ" như khung. */
export function hoursLabel(h: number): string {
  return `${ONE_DECIMAL.format(h)} giờ`;
}

/** "T4 18/11" (quy ước GHI_CHU mục 3: tên buổi kèm thứ và ngày). */
export function dayText(dateKey: string): string {
  return `${dayChip(dateKey).weekday} ${dateKey.slice(8, 10)}/${dateKey.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd
}

/** "Toán K08 · Buổi 2" (mã lớp khi chưa có tên môn). */
export function sessionText(s: Pick<ReportSession, 'class_code' | 'session_no'>): string {
  return s.session_no === null ? s.class_code : `${s.class_code} · Buổi ${s.session_no}`;
}

/** Tỉ lệ «x/y» kèm phần trăm của một khâu: chỉ đếm buổi khâu đã tới hạn hoặc đã xong (không đếm Chưa tới hạn). */
export function stageRatio(c: StageCounts): { done: number; total: number; rate: number | null } {
  const total = c.on_time + c.late + c.missing;
  return { done: c.on_time, total, rate: total === 0 ? null : (c.on_time / total) * 100 }; // allow-number: phần trăm
}

/** Ba khâu ở bảng «Đúng hạn theo từng khâu» (GHI_CHU mục 2: không có khâu xuất báo cáo lớp, xem tab Xuất báo cáo). */
export const STAGES: { key: StageKey; label: string; due: string }[] = [
  { key: 'attendance', label: 'Điểm danh', due: 'Sau giờ bắt đầu' },
  { key: 'review', label: 'Nhận xét 9 tiêu chí', due: 'Trong hạn hoàn tất' },
  { key: 'homework', label: 'Chấm BTVN buổi trước', due: 'Trong hạn hoàn tất' },
];

/** Khâu trễ của một buổi: "Nhận xét, BTVN"; không khâu nào trễ thì "". */
export function lateStagesText(s: ReportSession): string {
  const names: Record<StageKey, string> = {
    attendance: 'Điểm danh',
    review: 'Nhận xét',
    homework: 'BTVN',
  };
  const bad = (st: StageState) => st === 'TRE_HAN' || st === 'CHUA_XONG';
  return (['attendance', 'review', 'homework'] as const)
    .filter((k) => bad(s[`${k}_state`]))
    .map((k) => names[k])
    .join(', ');
}

/** Cột «Khâu trễ» của bảng buổi trễ (màn và CSV). Buổi Done quá hạn mà không khâu nào trong ba khâu trễ
 * (vd. trễ vì nội dung buổi, bảng không có khâu đó) ghi «Hoàn tất sau hạn», không đoán nguyên nhân (UX BC-6, Ra soát 10:17). */
export function lateStageCell(s: ReportSession): string {
  return lateStagesText(s) || (s.late === true ? 'Hoàn tất sau hạn' : '—');
}

/** Đường tới Hồ sơ học sinh ở cổng GV (UX BC-2). */
export function studentProfilePath(s: { class_id: string; student_id: string }): string {
  return `/gv/lop/${s.class_id}/hoc-sinh/${s.student_id}`;
}

/** "Trễ 6 giờ 30" như khung. */
export function lateAmountText(hours: number | null): string {
  if (hours === null) return '—';
  const minutes = Math.round(hours * 60); // allow-number: đổi giờ ra phút để hiện
  const h = Math.floor(minutes / 60); // allow-number: đổi phút ra giờ
  const m = minutes % 60; // allow-number: đổi phút ra giờ
  return `Trễ ${h} giờ ${String(m).padStart(2, '0')}`;
}

/** Buổi Done trễ hạn (dấu chung chụp lúc Done). */
export function lateSessions(rows: ReportSession[]): ReportSession[] {
  return rows.filter((r) => r.late === true);
}

/** Buổi có khâu xuất báo cáo lớp (có em có mặt) mà chưa xuất. */
export function unexportedSessions(rows: ReportSession[]): ReportSession[] {
  return rows.filter((r) => r.class_report_state !== null && r.class_report_exported_at === null);
}

/** Cột «Tình trạng» bảng xuất theo lớp: «Đủ» hoặc «n buổi chưa xuất». */
/** Môn có trong các lớp của tháng (ô lọc Môn), theo thứ tự lớp; trùng môn chỉ lấy một. */
export function subjectOptions(classes: ReportClass[]): { value: string; label: string }[] {
  const seen = new Map<string, string>();
  for (const c of classes)
    if (c.subject_code && !seen.has(c.subject_code))
      seen.set(c.subject_code, c.subject_name ?? c.subject_code);
  return [...seen].map(([value, label]) => ({ value, label }));
}

/** «64/64»; máy chủ cũ chưa trả số phiếu thì «—». */
export function slipsText(r: ReportClass['class_report']): string {
  return r.slips_total === undefined || r.slips_exported === undefined
    ? '—'
    : `${r.slips_exported}/${r.slips_total}`;
}

export function exportStatusText(c: ReportClass['class_report']): string {
  const left = c.sessions - c.exported;
  return left <= 0 ? 'Đủ' : `${left} buổi chưa xuất`;
}

export { hoursText };
