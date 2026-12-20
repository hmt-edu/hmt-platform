// GV-02 Hôm nay: kiểu dữ liệu hàm app.teacher_my_sessions và các hàm hiển thị thuần (giờ Việt Nam). Máy chủ quyết buổi nào thuộc
// giáo viên và hạn hoàn tất (R-GV-05, R-GV-08); «Việc cần làm» ở Trang chủ gom theo nhãn và tiến độ (homeTodoLogic, R-V2-37).

export type MySession = {
  session_id: string;
  class_id: string;
  class_code: string;
  subject_name: string | null;
  session_no: number | null;
  session_date: string;
  start_time: string;
  end_time: string;
  type_code: string;
  status_code: string;
  /** Tên trạng thái máy chủ trả (migration 760), ví dụ «Huỷ không tính phí». */
  status_name?: string | null;
  my_role: 'GIAO_VIEN' | 'TRO_GIANG';
  has_content: boolean;
  deadline_at: string;
  pending_reason: string | null;
  /** Hàm máy chủ (migration 109) trả thêm; có thể vắng ở bản cũ. */
  room_name?: string | null;
  /** Tên lớp ngắn do trang gắn thêm (Trang chủ ghép từ app.teacher_my_classes, như Danh sách lớp); có thì thay môn + mã lớp. */
  class_name?: string | null;
  session_type_name?: string | null;
  /** Migration 788: giáo viên dạy chính, cơ sở và hình thức học của lớp (Offline, Online, OMO); vắng ở bản cũ. */
  teacher_name?: string | null;
  branch_name?: string | null;
  delivery_mode_code?: string | null;
  delivery_mode_name?: string | null;
  /** Phân loại lớp (danh mục CLASS_TYPE); «LR» là lớp riêng. */
  class_type_code?: string | null;
  /** Nhãn buổi do máy chủ tính (app.session_labels, cùng hàm với CRM); `text` đã là tiếng Việt. */
  labels?: MySessionLabel[];
  /** Số tiến độ (app.session_progress); null ở buổi Nháp, Huỷ. */
  progress?: SessionProgressData | null;
  /** Migration 809: các trường riêng của buổi (Tiến độ việc, Hạn hoàn tất, Báo cáo lớp, Điểm danh khớp vận hành, Dạy thay); vắng ở bản cũ. */
  fields?: SessionFields;
};

/** Một trường của buổi do máy chủ tính (app.session_fields): mã, chữ tiếng Việt, màu. */
export type SessionField = MySessionLabel;

export type SessionFields = {
  work: SessionField | null;
  deadline: SessionField | null;
  class_report: SessionField | null;
  attendance_match: SessionField | null;
  substitute: boolean;
};

/** Loại lớp theo cột «Loại lớp» của Lịch dạy: lớp riêng (mã LR) hay lớp chung. */
export function classKindName(s: Pick<MySession, 'class_type_code'>): string | null {
  return s.class_type_code ? (s.class_type_code === 'LR' ? 'Riêng' : 'Chung') : null;
}

export type SessionProgressData = {
  attendance_done?: number;
  attendance_total?: number;
  content_done?: boolean;
  review_done?: number;
  review_total?: number;
  is_exam?: boolean;
  homework_state?: string | null;
  homework_done?: number;
  homework_graded?: number;
  homework_total?: number;
  class_report_exported_at?: string | null;
  exported_done?: number;
  exported_total?: number;
};

export type MySessionLabel = {
  code: string;
  text: string;
  tone: 'info' | 'warning' | 'danger' | 'success' | 'neutral';
};

export type MySessionsResult = {
  total: number;
  rows: MySession[];
  /** Migration 809: khung giờ của lưới Lịch dạy (tham số Cài đặt); vắng ở bản cũ. */
  grid_first_hour?: number;
  grid_last_hour?: number;
};

const WEEKDAYS = ['Chủ Nhật', 'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy'];
// Việt Nam không dùng giờ mùa hè: múi giờ cố định UTC+7, đủ để ghép ngày và giờ của buổi thành một thời điểm.
const VN_OFFSET = '+07:00';

/** "2026-10-24" → "Thứ Bảy 24/10". */
export function formatDayHeading(dateKey: string): string {
  const [y, m, d] = dateKey.split('-').map(Number);
  if (!y || !m || !d) return dateKey;
  const weekday = WEEKDAYS[new Date(Date.UTC(y, m - 1, d, 12)).getUTCDay()] ?? '';
  return `${weekday} ${String(d).padStart(2, '0')}/${String(m).padStart(2, '0')}`;
}

/** "2026-12-05" → "Thứ Bảy, 05/12" (dải BTVN của S09). */
export const formatDayComma = (dateKey: string) =>
  formatDayHeading(dateKey).replace(/ (?=\d{2}\/)/, ', ');

/** "14:00:00" → "14:00". */
export function hhmm(time: string): string {
  return time.slice(0, 5);
}

/** Cộng số ngày vào một ngày dạng yyyy-mm-dd (không đụng múi giờ). */
export function addDays(dateKey: string, days: number): string {
  const at = new Date(`${dateKey}T12:00:00Z`);
  at.setUTCDate(at.getUTCDate() + days);
  return at.toISOString().slice(0, 10);
}

/**
 * Tên buổi: môn, mã lớp, số buổi. Có tên lớp ngắn (`class_name`, Trang chủ) thì «Toán · Khối 9 · Buổi 20», mã lớp ghi riêng
 * chữ nhỏ (khung GV2-04, A1). (Trình độ, loại lớp sẽ thêm khi hàm máy chủ trả.)
 */
export function sessionTitle(s: MySession): string {
  return [
    s.class_name || s.subject_name,
    s.class_name ? null : s.class_code,
    s.session_no ? `Buổi ${s.session_no}` : null,
  ]
    .filter(Boolean)
    .join(' · ');
}

/** Thời điểm kết thúc của buổi (giờ Việt Nam). */
export function endsAt(s: Pick<MySession, 'session_date' | 'end_time'>): Date {
  return new Date(`${s.session_date}T${s.end_time}${VN_OFFSET}`);
}

/** Thời điểm bắt đầu của buổi (giờ Việt Nam). */
export function startsAt(s: Pick<MySession, 'session_date' | 'start_time'>): Date {
  return new Date(`${s.session_date}T${s.start_time}${VN_OFFSET}`);
}

export type SessionState = 'DA_XONG' | 'DA_HUY' | 'SAP_DIEN_RA' | 'CAN_HOAN_TAT';

/**
 * Nhãn của buổi trên cổng giáo viên (C-27-27): «Cần hoàn tất» chỉ khi buổi đã qua giờ bắt đầu mà máy chủ chưa chuyển Done;
 * chưa tới giờ là sắp diễn ra; buổi huỷ không phải việc cần làm. Chỉ để hiển thị, luật Done vẫn ở máy chủ.
 */
export function sessionState(
  s: Pick<MySession, 'session_date' | 'start_time' | 'status_code'>,
  now: Date,
): SessionState {
  if (s.status_code === 'DONE') return 'DA_XONG';
  if (s.status_code.startsWith('HUY')) return 'DA_HUY';
  return startsAt(s).getTime() > now.getTime() ? 'SAP_DIEN_RA' : 'CAN_HOAN_TAT';
}

const VN_TIME = new Intl.DateTimeFormat('vi-VN', {
  timeZone: 'Asia/Ho_Chi_Minh',
  hour: '2-digit',
  minute: '2-digit',
  hour12: false,
});
const VN_DAY = new Intl.DateTimeFormat('en-GB', {
  timeZone: 'Asia/Ho_Chi_Minh',
  day: '2-digit',
  month: '2-digit',
});
const VN_KEY = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' });

/** "hạn 23:30" (cùng ngày hôm nay) hoặc "hạn 25/10 03:30" (sang ngày khác). */
export function formatDeadline(deadlineIso: string, todayKey: string): string {
  const at = new Date(deadlineIso);
  const time = VN_TIME.format(at);
  return VN_KEY.format(at) === todayKey ? `hạn ${time}` : `hạn ${VN_DAY.format(at)} ${time}`;
}
