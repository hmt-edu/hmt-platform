// GV-11 Chi tiết lớp (giáo viên): kiểu dữ liệu hàm app.teacher_class_overview và hàm hiển thị thuần. Máy chủ tính chuyên cần, điểm trung bình, hạn, nhãn
// đúng hạn/trễ hạn (R-GV-02, R-GV-03, R-GV-04, R-GV-05); giao diện chỉ đặt chữ. Không có thông tin phụ huynh, học phí (R-GV-13).
import { progressText } from './classesLogic';
import { vnDayBounds } from '../../lib/vnDay';
import { startsAt } from './todayLogic';

export type ClassOverview = {
  class: {
    id: string;
    code: string;
    /** Migration 766: ngày khai giảng và trạng thái lớp (cùng mã với danh sách lớp); vắng ở bản máy chủ cũ. */
    start_date?: string | null;
    state?: string | null;
    total_sessions: number | null;
    curriculum_ref: string | null;
    grade_name: string | null;
    branch_name: string | null;
    subject_name: string | null;
    class_type_name: string | null;
    level_name: string | null;
    /** Mig 775: Cơ bản/Nâng cao của lớp riêng; lớp chung là null. */
    private_type_name?: string | null;
  };
  slots: {
    weekday: number;
    start_time: string;
    end_time: string;
    room_name: string | null;
    teacher_name: string | null;
    assistant_name: string | null;
  }[];
  students: {
    student_id: string;
    student_code: string;
    full_name: string;
    attendance_marked: number;
    attendance_present: number;
    avg_score: number | null;
  }[];
  sessions: {
    id: string;
    session_no: number | null;
    session_date: string;
    start_time: string;
    end_time: string;
    status_code: string;
    type_code: string;
    type_name: string | null;
    deadline_at: string;
    /** Migration 809 (F2): Hạn hoàn tất cùng nguồn với Lịch dạy (Quá hạn / Sắp quá hạn / Còn hạn / Đúng hạn / Trễ hạn Xh); null ở buổi Huỷ, Done chưa có dấu. */
    deadline: {
      code: string;
      text: string;
      tone: 'info' | 'warning' | 'danger' | 'success' | 'neutral';
    } | null;
    homework_text: string | null;
    /** Phòng của buổi và số em có mặt (chưa có ở máy chủ: cột hiện phòng của lớp và «—»; xin Code C thêm). */
    room_name?: string | null;
    attendance?: { present: number; total: number } | null;
    /** Mig 844: buổi do chính người xem dạy (giáo viên hoặc trợ giảng của buổi); vắng ở bản cũ thì coi là của mình. */
    is_mine?: boolean;
  }[];
};

type Session = ClassOverview['sessions'][number];

const ONE_DECIMAL = 1; // allow-number: số chữ số thập phân khi hiển thị điểm (máy chủ không làm tròn, R-GV-03)

/** "TB 4,0" (một chữ số thập phân, dấu phẩy); chưa có điểm thì "Chưa có điểm" (ô trống không phải 0, R-GV-02). Dùng ở hồ sơ học sinh. */
export function scoreText(avg: number | null): string {
  return avg === null
    ? 'Chưa có điểm'
    : `TB ${new Intl.NumberFormat('vi-VN', { minimumFractionDigits: ONE_DECIMAL, maximumFractionDigits: ONE_DECIMAL }).format(avg)}`;
}

/** Phòng, giáo viên, trợ giảng của lớp: gom từ các khung giờ cố định, mỗi tên một lần. */
export function classFacts(o: Pick<ClassOverview, 'slots'>) {
  const names = (pick: (s: ClassOverview['slots'][number]) => string | null) =>
    [...new Set(o.slots.map(pick).filter(Boolean))].join(', ');
  return {
    rooms: names((s) => s.room_name),
    teachers: names((s) => s.teacher_name),
    assistants: names((s) => s.assistant_name),
  };
}

/**
 * «Lịch sử buổi» chỉ gồm buổi đã Done hoặc đã qua giờ bắt đầu (giữ thứ tự máy chủ, mới nhất trước); buổi chưa tới giờ
 * sang mục «Sắp tới», gần nhất trước (C-27-27).
 */
export function splitSessions<
  T extends Pick<Session, 'status_code' | 'session_date' | 'start_time'>,
>(sessions: T[], now: Date): { past: T[]; upcoming: T[] } {
  const isUpcoming = (x: T) => x.status_code !== 'DONE' && startsAt(x).getTime() > now.getTime();
  return {
    past: sessions.filter((x) => !isUpcoming(x)),
    upcoming: sessions
      .filter(isUpcoming)
      .sort((a, b) => startsAt(a).getTime() - startsAt(b).getTime()),
  };
}

/**
 * Buổi để nút «Mở buổi» của Chi tiết lớp (canvas GV11), theo thứ tự ưu tiên: buổi HÔM NAY chưa Done và chưa huỷ (đang trong giờ hay
 * vừa dạy xong chưa hoàn tất vẫn mở đúng buổi này), rồi buổi sắp tới gần nhất, cuối cùng buổi đã qua còn nợ (mới nhất trước).
 * Không có thì null (ẩn nút).
 */
export function sessionToOpen<
  T extends Pick<Session, 'id' | 'status_code' | 'session_date' | 'start_time'>,
>(sessions: T[], now: Date): string | null {
  const live = (x: T) => x.status_code !== 'DONE' && !x.status_code.startsWith('HUY');
  const today = sessions
    .filter((x) => live(x) && x.session_date === vnDayBounds(now).dateKey)
    .sort((a, b) => startsAt(a).getTime() - startsAt(b).getTime())[0];
  if (today) return today.id;
  const { past, upcoming } = splitSessions(sessions, now);
  const next = upcoming.find(live);
  if (next) return next.id;
  return past.find(live)?.id ?? null;
}

/** "24/10" từ yyyy-mm-dd */
export function shortDate(dateKey: string): string {
  return `${dateKey.slice(8, 10)}/${dateKey.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd
}

/**
 * «Buổi 1/8» của một lớp (F3, RS-1208-GV-AUDIT): MỘT chuẩn cho Chi tiết lớp và Hồ sơ học sinh, cùng cách đếm với cột «Buổi» của
 * Danh sách lớp (app.teacher_my_classes: số buổi Done / tổng số buổi của lớp).
 */
export function classSessionProgress(o: Pick<ClassOverview, 'class' | 'sessions'>): string {
  return progressText({
    done_sessions: o.sessions.filter((s) => s.status_code === 'DONE').length,
    total_sessions: o.class.total_sessions,
  });
}

/** Đích khi bấm một buổi: Hoàn thành thì Điểm danh chỉ xem; Nháp, Đã chốt và còn lại thì màn Buổi dạy. */
export function sessionPath(s: { id: string; status_code: string }): string {
  return s.status_code === 'DONE' ? `/gv/buoi/${s.id}/diem-danh` : `/gv/buoi/${s.id}`;
}

/** V1 (Ra soát): buổi THẬT SỰ do giáo viên khác dạy thì khoá dòng; thiếu cờ (máy chủ cũ) thì không khoá. */
export function sessionByOtherTeacher(s: { is_mine?: boolean }): boolean {
  return s.is_mine === false;
}

/** Chữ tắt ô vuông đầu trang lớp (artifact «8A»): số khối + chữ phân lớp cuối mã (…-NC-A-001 → A); thiếu thì số khối, rồi chữ đầu môn. */
export function classBadge(c: {
  grade_name: string | null;
  subject_name: string | null;
  code?: string;
}): string {
  const grade = /\d+/.exec(c.grade_name ?? '')?.[0];
  const letter = /-([A-Z])-\d+$/.exec(c.code ?? '')?.[1];
  return grade ? `${grade}${letter ?? ''}` : (c.subject_name?.[0]?.toUpperCase() ?? '?');
}
