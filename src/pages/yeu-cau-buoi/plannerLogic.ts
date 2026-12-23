// Biểu mẫu tạo yêu cầu buổi (Soi UX 2, SOI2_YC02_form, SOI2_YC02_xung_dot_gv; mig 1056 app.session_request_planner): logic thuần.
// Máy chủ quyết khung trống, phòng trống, trùng giờ giáo viên; ở đây chỉ dựng lịch tháng và nhãn.
import { sessionMonths, type CalendarMonth } from '../ghi-danh/sessionMonths';

export type PlannerSession = {
  date: string;
  start_time: string;
  end_time: string;
  status_code: string;
  session_no: number | null;
};
export type PlannerSuggestion = {
  date: string;
  start_time: string;
  end_time: string;
  room_id: string;
  room_code: string;
  room_name: string;
};
export type Planner = {
  teacher_id: string | null;
  teacher_name: string | null;
  sessions: PlannerSession[];
  teacher_clash: string[];
  suggestions: PlannerSuggestion[];
};

const ISO_DATE = /^\d{4}-\d{2}-\d{2}$/;

/** Ngày đầu tháng (yyyy-mm-01) của ngày đã chọn; chưa chọn (hoặc chưa đủ) thì tháng của hôm nay. */
export function plannerMonth(date: string, today: string): string {
  const base = ISO_DATE.test(date) ? date : today;
  return `${base.slice(0, 'yyyy-mm'.length)}-01`;
}

/** Ô lịch của tháng (tuần bắt đầu thứ Hai). */
export function plannerCalendar(month: string): CalendarMonth | undefined {
  return sessionMonths([month])[0];
}

/** Đủ ngày, giờ bắt đầu, giờ kết thúc (kết thúc sau bắt đầu) thì mới kiểm trùng giờ ở máy chủ. */
export function plannerTime(date: string, start: string, end: string) {
  const ok = ISO_DATE.test(date) && start !== '' && end !== '' && end > start;
  return ok
    ? { date, start, end }
    : { date: ISO_DATE.test(date) ? date : null, start: null, end: null };
}
