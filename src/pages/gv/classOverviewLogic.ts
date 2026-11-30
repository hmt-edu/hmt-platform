// GV-11 Chi tiết lớp (giáo viên): kiểu dữ liệu hàm app.teacher_class_overview và hàm hiển thị thuần. Máy chủ tính chuyên cần, điểm trung bình, hạn, nhãn
// đúng hạn/trễ hạn (R-GV-02, R-GV-03, R-GV-04, R-GV-05); giao diện chỉ đặt chữ. Không có thông tin phụ huynh, học phí (R-GV-13).
import { startsAt } from './todayLogic';

export type ClassOverview = {
  class: {
    id: string;
    code: string;
    total_sessions: number | null;
    curriculum_ref: string | null;
    grade_name: string | null;
    branch_name: string | null;
    subject_name: string | null;
    class_type_name: string | null;
    level_name: string | null;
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
    timeliness: 'TRE_HAN' | null;
    homework_text: string | null;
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

/** Nhãn hạn của buổi: chỉ «Trễ hạn» (buổi chưa Done mà quá hạn); buổi Done không nhãn vì hệ thống chưa lưu thời điểm Done (quyết định Chat 13/11). Luôn kèm chữ. */
export function timelinessLabel(t: Session['timeliness']): string | null {
  return t === 'TRE_HAN' ? 'Trễ hạn' : null;
}

/** Buổi có giao BTVN (chữ không trống), mới nhất trước như máy chủ trả. */
export function homeworkSessions(sessions: Session[]): Session[] {
  return sessions.filter((x) => (x.homework_text ?? '').trim() !== '');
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
export function splitSessions(
  sessions: Session[],
  now: Date,
): { past: Session[]; upcoming: Session[] } {
  const isUpcoming = (x: Session) =>
    x.status_code !== 'DONE' && startsAt(x).getTime() > now.getTime();
  return {
    past: sessions.filter((x) => !isUpcoming(x)),
    upcoming: sessions
      .filter(isUpcoming)
      .sort((a, b) => startsAt(a).getTime() - startsAt(b).getTime()),
  };
}

/** "24/10" từ yyyy-mm-dd */
export function shortDate(dateKey: string): string {
  return `${dateKey.slice(8, 10)}/${dateKey.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd
}
