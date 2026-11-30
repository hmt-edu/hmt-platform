// Đổi dữ liệu app.teacher_student_dashboard thành điểm vẽ cho các biểu đồ hồ sơ học sinh (GV2-05). Không tính số nghiệp vụ:
// mọi giá trị là của máy chủ; ở đây chỉ chọn chỗ đặt, chữ đánh dấu và chữ đọc khi rê chuột.
import { shortDate } from './classOverviewLogic';
import {
  examNumber,
  type DashboardSession,
  type ExamRow,
  type GroupCode,
} from './studentDashboardData';
import { percentText, pointText } from './studentStatText';

export type ChartTone = 'info' | 'success' | 'warning' | 'danger';

export type ChartPoint = {
  key: string;
  /** Nhãn trục ngang: «B12», hoặc ngày khi buổi không có số. */
  label: string;
  /** Giá trị của em; null thì không vẽ chấm (ô trống không phải 0). */
  own: number | null;
  /** Trung bình lớp (nét đứt). */
  ref: number | null;
  ownText: string;
  refText: string;
  /** Màu riêng của chấm (trạng thái); trống thì dùng màu của biểu đồ. */
  tone?: ChartTone | undefined;
  /** Chữ trên chấm để không chỉ dựa vào màu: M, P, K. */
  mark?: string | undefined;
  /** Ký hiệu đặt ở đáy khi không có chấm: ✕, …, –. */
  foot?: string | undefined;
};

export const GROUPS: { code: GroupCode; name: string; tone: ChartTone }[] = [
  { code: 'THAI_DO', name: 'Thái độ', tone: 'info' },
  { code: 'TIEP_THU', name: 'Tiếp thu', tone: 'success' },
  { code: 'VAN_DUNG', name: 'Vận dụng', tone: 'warning' },
];

const at = (s: { session_no: number | null; session_date: string }) =>
  s.session_no === null ? shortDate(s.session_date) : `B${s.session_no}`;

export function groupPoints(sessions: DashboardSession[], code: GroupCode): ChartPoint[] {
  return sessions.map((s) => {
    const own = s.groups.own[code] ?? null;
    const ref = s.groups.class[code] ?? null;
    return {
      key: s.session_id,
      label: at(s),
      own,
      ref,
      ownText: pointText(own),
      refText: pointText(ref),
    };
  });
}

const FULL = 100; // allow-number: trục đi học 0–100% (một em: đi học hoặc nghỉ)
const ATTENDANCE: Record<string, { value: number; tone: ChartTone; mark?: string }> = {
  CO_MAT: { value: FULL, tone: 'success' },
  DI_MUON: { value: FULL, tone: 'warning', mark: 'M' },
  VANG_CO_PHEP: { value: 0, tone: 'info', mark: 'P' },
  VANG_KHONG_PHEP: { value: 0, tone: 'danger', mark: 'K' },
};

export function attendancePoints(sessions: DashboardSession[]): ChartPoint[] {
  return sessions.map((s) => {
    const look = s.attendance_code === null ? undefined : ATTENDANCE[s.attendance_code];
    const rate = s.class_attendance?.rate ?? null;
    return {
      key: s.session_id,
      label: at(s),
      own: look?.value ?? null,
      ref: rate,
      ownText: s.attendance_name ?? 'Chưa điểm danh',
      refText: percentText(rate),
      tone: look?.tone,
      mark: look?.mark,
    };
  });
}

/** BTVN của bài giao ở từng buổi (R-GV-12: Không làm không phải điểm 0 nên không vẽ chấm). */
export function homeworkPoints(sessions: DashboardSession[]): ChartPoint[] {
  return sessions.map((s) => {
    const h = s.homework;
    const status = h?.status_code ?? null;
    const own = h?.score ?? null;
    const ref = h?.class_avg ?? null;
    return {
      key: s.session_id,
      label: at(s),
      own,
      ref,
      ownText: own === null ? (h?.status_name ?? 'Chưa có kết quả') : String(own),
      refText: pointText(ref),
      tone: status === 'LAM_CHUA_XONG' ? 'warning' : undefined,
      mark: status === 'LAM_CHUA_XONG' ? 'CX' : undefined,
      foot:
        status === 'KHONG_LAM' ? '✕' : status === 'NOP_SAU' ? '…' : own === null ? '–' : undefined,
    };
  });
}

/** Điểm tổng qua các bài kiểm tra cùng một thang điểm. */
export function examPoints(rows: ExamRow[]): ChartPoint[] {
  return rows.map((r) => ({
    key: r.session_id,
    label: `${at(r)} · ${shortDate(r.session_date)}`,
    own: r.score?.total ?? null,
    ref: r.class_avg,
    ownText: r.score ? examNumber(r.score.total) : 'Không có điểm',
    refText: examNumber(r.class_avg),
  }));
}

/** Chỉ vẽ chung một trục khi mọi bài cùng điểm tối đa; khác thang thì trả null (không tự quy đổi). */
export function commonMaxScore(rows: ExamRow[]): number | null {
  const scales = new Set(rows.map((r) => r.max_score));
  return scales.size === 1 ? (rows[0]?.max_score ?? null) : null;
}

/** Đoạn đường liền: nối các chấm liên tiếp có giá trị, đứt ở chỗ trống. Trả chỉ số của từng đoạn. */
export function segments(values: (number | null)[]): number[][] {
  const out: number[][] = [];
  let run: number[] = [];
  values.forEach((v, i) => {
    if (v === null) {
      if (run.length > 0) out.push(run);
      run = [];
    } else run.push(i);
  });
  if (run.length > 0) out.push(run);
  return out;
}
