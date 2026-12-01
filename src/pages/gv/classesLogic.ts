// GV2-05 Lớp học (danh sách lớp của giáo viên): kiểu dữ liệu hàm app.teacher_my_classes (mig 745, chỉ lớp có khung giờ hoặc buổi của mình, R-GV-08)
// và hàm hiển thị thuần. Máy chủ tính chuyên cần (R-GV-26), số buổi, sĩ số, vai và trạng thái lớp. Không có thông tin phụ huynh, học phí (R-GV-13).
import type { TagTone } from '../../ui/Data';
import type { IconName } from '../../ui/icons';
import { hhmm } from './todayLogic';

export type MyClass = {
  class_id: string;
  class_code: string;
  subject_name: string | null;
  grade_name: string | null;
  branch_name: string | null;
  slots: { weekday: number; start_time: string; end_time: string }[];
  done_sessions: number;
  total_sessions: number | null;
  student_count: number;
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

/** Tên lớp: môn và khối (bỏ phần trống); không có cả hai thì dùng mã lớp. */
export function className(c: Pick<MyClass, 'subject_name' | 'grade_name' | 'class_code'>): string {
  return [c.subject_name, c.grade_name].filter(Boolean).join(' · ') || c.class_code;
}

/** "20/30"; lớp chưa khai tổng số buổi thì chỉ hiện số buổi đã Done. */
export function progressText(c: Pick<MyClass, 'done_sessions' | 'total_sessions'>): string {
  return c.total_sessions ? `${c.done_sessions}/${c.total_sessions}` : `${c.done_sessions}`;
}

/** Tỷ lệ máy chủ đã tính (một số lẻ), hiện số nguyên; chưa có buổi điểm danh thì "—". */
export function attendanceText(c: Pick<MyClass, 'attendance'>): string {
  return c.attendance.rate === null ? '—' : `${Math.round(c.attendance.rate)}%`;
}

const ROLE_NAMES: Record<string, string> = {
  GIAO_VIEN: 'Giáo viên',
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
 * Có khối để cùng tên với danh sách «Toán · Khối 9» (UX LH-3, khung GV2-05 «Toán K09 Nâng cao»). */
export function classTitle(c: {
  subject_name: string | null;
  grade_name?: string | null;
  class_type_name: string | null;
  level_name: string | null;
}): string {
  return [c.subject_name, c.grade_name, c.class_type_name, c.level_name]
    .filter(Boolean)
    .join(' · ');
}
