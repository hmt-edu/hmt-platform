// GV2-05 Chi tiết lớp, khối «Buổi học»: khoảng ngày cần tải và chữ của một dòng buổi.
import { addDays } from './todayLogic';

const DAYS_BACK = 120; // allow-number: khoảng ngày tải để đủ vài buổi vừa dạy (không vượt trần một trang), chỉ để hiển thị
const DAYS_AHEAD = 45; // allow-number: khoảng ngày tải để đủ vài buổi sắp tới, chỉ để hiển thị
const SHORT_WEEKDAYS = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];

export function classSessionRange(todayKey: string): { from: string; to: string } {
  return { from: addDays(todayKey, -DAYS_BACK), to: addDays(todayKey, DAYS_AHEAD) };
}

/** «Buổi 20 · T2 30/11» (quy ước canvas: tên buổi luôn kèm thứ và ngày). */
export function sessionTitle(s: { session_no: number | null; session_date: string }): string {
  const weekday = SHORT_WEEKDAYS[new Date(`${s.session_date}T00:00:00Z`).getUTCDay()];
  const [, month, day] = s.session_date.split('-');
  return `${s.session_no ? `Buổi ${s.session_no}` : 'Buổi'} · ${weekday} ${day}/${month}`;
}
