// GV2-04 Trang chủ cổng Giáo viên: hàm thuần cho khung «Buổi tiếp theo» và danh sách «Hôm nay». Máy chủ quyết buổi nào của giáo viên,
// nhãn và số tiến độ (app.teacher_my_sessions, app.session_labels); ở đây chỉ chọn buổi và đổi ra chữ.
import type { TicketRow } from './ticketLogic';
import { endsAt, hhmm, startsAt, type MySession, type SessionProgressData } from './todayLogic';

export const HOME_WINDOW_DAYS = 7; // allow-number: khung GV2-04 tìm «buổi gần nhất trong 7 ngày tới» (hiển thị)
const MINUTES_PER_HOUR = 60; // allow-number: đổi đơn vị
const MS_PER_MINUTE = 60_000; // allow-number: đổi đơn vị

/** Buổi tiếp theo: buổi đầu tiên chưa Done, chưa kết thúc (đang diễn ra cũng tính). `rows` đã xếp theo ngày, giờ. */
export function nextSessionOf(rows: MySession[], now: Date): MySession | null {
  return rows.find((s) => s.status_code !== 'DONE' && endsAt(s).getTime() > now.getTime()) ?? null;
}

/** "1 giờ 20 phút", "45 phút", "19 giờ" (làm tròn lên theo phút). */
export function durationText(ms: number): string {
  const total = Math.max(0, Math.ceil(ms / MS_PER_MINUTE));
  const hours = Math.floor(total / MINUTES_PER_HOUR);
  const minutes = total % MINUTES_PER_HOUR;
  if (hours === 0) return `${minutes} phút`;
  return minutes === 0 ? `${hours} giờ` : `${hours} giờ ${minutes} phút`;
}

/** Đã tới giờ thì đếm tới lúc hết giờ, chưa tới giờ thì đếm tới lúc bắt đầu. */
export function countdown(s: MySession, now: Date): { label: string; value: string } {
  const start = startsAt(s).getTime();
  return start <= now.getTime()
    ? { label: 'Kết thúc sau', value: durationText(endsAt(s).getTime() - now.getTime()) }
    : { label: 'Bắt đầu sau', value: durationText(start - now.getTime()) };
}

export type HomeTile = { label: string; value: string; note: string };

const ratio = (done?: number, total?: number) =>
  done === undefined || total === undefined || total === 0 ? null : { done, total };

const left = (r: { done: number; total: number }) =>
  r.done >= r.total ? 'Đã xong' : `Còn ${r.total - r.done} em`;

/** Ô tiến độ của khung «Buổi tiếp theo». Buổi Nháp chưa có số liệu (máy chủ trả null) thì không có ô nào. */
export function progressTiles(s: MySession, now: Date): HomeTile[] {
  const p: SessionProgressData | null | undefined = s.progress;
  if (!p) return [];
  const ended = endsAt(s).getTime() <= now.getTime();
  const attendance = ratio(p.attendance_done, p.attendance_total);
  const review = ratio(p.review_done, p.review_total);
  const homework =
    p.homework_state === 'CAN_CHAM' ? ratio(p.homework_done, p.homework_total) : null;
  const exported = p.class_report_exported_at;
  return [
    {
      label: 'Điểm danh',
      value: attendance ? `${attendance.done}/${attendance.total}` : '—',
      note: attendance ? left(attendance) : '',
    },
    {
      label: 'Nội dung buổi',
      value: p.content_done ? 'Đã nhập' : 'Chưa nhập',
      note: '',
    },
    {
      label: p.is_exam ? 'Điểm kiểm tra' : 'Nhận xét',
      value: ended && review ? `${review.done}/${review.total}` : '—',
      note: ended ? (review ? left(review) : '') : 'Sau giờ dạy',
    },
    {
      label: 'BTVN trước',
      value: homework ? `${homework.done}/${homework.total}` : '—',
      note: homework ? left(homework) : '',
    },
    {
      label: 'Báo cáo lớp',
      value: exported ? 'Đã xuất' : '—',
      note: s.status_code === 'DONE' ? '' : 'Sau khi Hoàn thành',
    },
  ];
}

/** Cột «Tiến độ» của danh sách hôm nay: "ĐD 10/10 · NX 7/10" (NX chỉ sau khi hết giờ). */
export function progressLine(s: MySession, now: Date): string {
  const p = s.progress;
  if (!p) return '';
  const attendance = ratio(p.attendance_done, p.attendance_total);
  const review = ratio(p.review_done, p.review_total);
  return [
    attendance ? `ĐD ${attendance.done}/${attendance.total}` : null,
    review && endsAt(s).getTime() <= now.getTime() ? `NX ${review.done}/${review.total}` : null,
  ]
    .filter(Boolean)
    .join(' · ');
}

export function timeRange(s: Pick<MySession, 'start_time' | 'end_time'>): string {
  return `${hhmm(s.start_time)}–${hhmm(s.end_time)}`;
}

const MY_TICKETS_SHOWN = 3; // allow-number: khung GV2-04 liệt kê ba yêu cầu gần nhất (hiển thị)
const UNFINISHED = new Set(['MOI', 'DA_GIAO', 'DANG_XU_LY', 'CHO_THONG_TIN', 'DA_XU_LY']);

/**
 * «Yêu cầu của tôi»: yêu cầu chưa đóng mà người xem mở được chi tiết (R-GV-25: mình tạo hoặc được giao; máy chủ trả `can_open`).
 * `rows` máy chủ đã xếp mới nhất trước.
 */
export function myOpenTickets(rows: TicketRow[]): TicketRow[] {
  return rows.filter((r) => r.can_open && UNFINISHED.has(r.status_code)).slice(0, MY_TICKETS_SHOWN);
}
