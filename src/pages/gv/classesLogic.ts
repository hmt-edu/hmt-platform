// GV2-05 Lớp học (danh sách lớp của giáo viên): kiểu dữ liệu hàm app.teacher_my_classes (mig 745, chỉ lớp có khung giờ hoặc buổi của mình, R-GV-08)
// và hàm hiển thị thuần. Máy chủ tính chuyên cần (R-GV-26), số buổi, sĩ số, vai và trạng thái lớp. Không có thông tin phụ huynh, học phí (R-GV-13).
import type { TagTone } from '../../ui/Data';
import type { IconName } from '../../ui/icons';
import { hhmm } from './todayLogic';

export type MyClass = {
  class_id: string;
  class_code: string;
  /** Tên lớp đầy đủ («Toán 6 cơ bản A»); máy chủ chưa trả thì hiện «môn · khối» (xin Code C thêm vào teacher_my_classes). */
  class_name?: string | null;
  subject_name: string | null;
  grade_name: string | null;
  branch_name: string | null;
  slots: { weekday: number; start_time: string; end_time: string }[];
  done_sessions: number;
  total_sessions: number | null;
  student_count: number;
  /** Mig 1123 (Q-205): số em Bảo lưu, không tính vào student_count; bản máy chủ cũ không trả thì thiếu. */
  on_hold_count?: number;
  attendance: { present: number; total: number; rate: number | null };
  my_role: string;
  state: string;
};

export type MyClassesResult = { total: number; rows: MyClass[] };

const SHORT_WEEKDAYS = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];

/** Mỗi khung giờ cố định một dòng: "T2 18:00–19:30". */
export function slotLines(c: Pick<MyClass, 'slots'>): string[] {
  return c.slots.map(
    (s) =>
      `${SHORT_WEEKDAYS[s.weekday % SHORT_WEEKDAYS.length] ?? ''} ${hhmm(s.start_time)}–${hhmm(s.end_time)}`,
  );
}

const WEEK = SHORT_WEEKDAYS.length;
/** Thứ tự trong tuần T2 → CN (CN là 0 hoặc 7). */
const weekOrder = (day: number) => (day + WEEK - 1) % WEEK;

/** Lịch cố định gom các thứ cùng giờ: "T2, T5 18:00–19:30" (UX LH-1, khung GV2-05_chi_tiet_lop). Đủ mọi khung, chỉ gộp. */
export function slotSummary(c: Pick<MyClass, 'slots'>): string[] {
  const byTime = new Map<string, Set<number>>();
  for (const s of c.slots) {
    const time = `${hhmm(s.start_time)}–${hhmm(s.end_time)}`;
    const days = byTime.get(time) ?? new Set<number>();
    days.add(s.weekday % WEEK);
    byTime.set(time, days);
  }
  const first = (days: Set<number>) => Math.min(...[...days].map(weekOrder));
  return [...byTime.entries()]
    .sort(([ta, da], [tb, db]) => first(da) - first(db) || ta.localeCompare(tb))
    .map(([time, days]) => {
      // Đủ bảy ngày cùng giờ thì ghi «Hằng ngày» (B5, anh duyệt 02/12).
      const names =
        days.size === WEEK
          ? 'Hằng ngày'
          : [...days]
              .sort((x, y) => weekOrder(x) - weekOrder(y))
              .map((d) => SHORT_WEEKDAYS[d] ?? '')
              .join(', ');
      return `${names} ${time}`;
    });
}

/** Bảng, thẻ và đầu trang lớp chỉ hiện vài dòng lịch, phần còn lại ghi «+N khung giờ khác» (đủ ở «Thông tin lớp»). */
export function slotPreview(c: Pick<MyClass, 'slots'>, max = 2): string[] {
  // allow-number: mặc định 2 dòng lịch như khung GV2-05 (một lớp thường 1–2 khung giờ)
  const all = slotSummary(c);
  return all.length <= max ? all : [...all.slice(0, max), `+${all.length - max} khung giờ khác`];
}

/** Tên lớp: môn và khối (bỏ phần trống); không có cả hai thì dùng mã lớp. */
export function className(
  c: Pick<MyClass, 'subject_name' | 'grade_name' | 'class_code'> & { class_name?: string | null },
): string {
  if (c.class_name) return c.class_name;
  return [c.subject_name, c.grade_name].filter(Boolean).join(' · ') || c.class_code;
}

/** Gắn tên lớp ngắn (như Danh sách lớp) vào các dòng buổi; lớp không có trong danh sách thì giữ nguyên (tên cũ có mã lớp). */
export function withClassNames<T extends { class_id: string }>(
  rows: T[],
  classes: Pick<MyClass, 'class_id' | 'subject_name' | 'grade_name' | 'class_code'>[] | undefined,
): (T & { class_name?: string | null })[] {
  if (!classes?.length) return rows;
  const names = new Map(classes.map((c) => [c.class_id, className(c)]));
  return rows.map((r) => (names.has(r.class_id) ? { ...r, class_name: names.get(r.class_id) } : r));
}

/** "20/30"; lớp chưa khai tổng số buổi thì chỉ hiện số buổi đã Done. */
export function progressText(c: Pick<MyClass, 'done_sessions' | 'total_sessions'>): string {
  return c.total_sessions ? `${c.done_sessions}/${c.total_sessions}` : `${c.done_sessions}`;
}

/** Phần trăm buổi đã học (0 đến 100) cho thanh tiến độ; lớp chưa có tổng buổi thì 0. */
export function sessionPercent(c: Pick<MyClass, 'done_sessions' | 'total_sessions'>): number {
  if (!c.total_sessions) return 0;
  return Math.min(100, Math.round((c.done_sessions / c.total_sessions) * 100)); // allow-number: đổi tỷ lệ sang phần trăm để vẽ thanh
}

/** Tỷ lệ máy chủ đã tính (một số lẻ), hiện số nguyên; chưa có buổi điểm danh thì "—". */
export function attendanceText(c: Pick<MyClass, 'attendance'>): string {
  return c.attendance.rate === null ? '—' : `${Math.round(c.attendance.rate)}%`;
}

const ROLE_NAMES: Record<string, string> = {
  GIAO_VIEN: 'Dạy chính', // artifact (anh chốt 14/12): chỉ đổi chữ hiển thị, mã vai không đổi
  TRO_GIANG: 'Trợ giảng',
  DAY_THAY: 'Dạy thay',
};

export function roleText(role: string): string {
  return ROLE_NAMES[role] ?? role;
}

const STATES: Record<string, { label: string; tone: TagTone; icon?: IconName }> = {
  DANG_HOC: { label: 'Đang học', tone: 'success', icon: 'check' },
  CHUA_KHAI_GIANG: { label: 'Chưa khai giảng', tone: 'info', icon: 'calendar' },
  DA_KET_THUC: { label: 'Đã kết thúc', tone: 'neutral' },
};

export function stateTag(state: string): { label: string; tone: TagTone; icon?: IconName } {
  return STATES[state] ?? { label: state, tone: 'neutral' };
}

/** Tên lớp ở trang Chi tiết lớp (app.teacher_class_overview): môn, khối, phân loại, trình độ (bỏ phần trống).
 * Có khối để cùng tên với danh sách «Toán · Khối 9» (UX LH-3, khung GV2-05 «Toán K09 Nâng cao»).
 * Lớp riêng không có trình độ mà có Cơ bản/Nâng cao (mig 771, 775): «Toán · Khối 3 · Lớp riêng · Nâng cao». */
export function classTitle(c: {
  subject_name: string | null;
  grade_name?: string | null;
  class_type_name: string | null;
  level_name: string | null;
  private_type_name?: string | null;
}): string {
  return [c.subject_name, c.grade_name, c.class_type_name, c.level_name ?? c.private_type_name]
    .filter(Boolean)
    .join(' · ');
}
