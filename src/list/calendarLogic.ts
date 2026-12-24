// Logic thuần của Calendar (K5): các ngày của tuần và tháng (tuần bắt đầu thứ Hai), vị trí sự kiện trong ngày,
// xếp các sự kiện trùng giờ cạnh nhau.
import { vnDayBounds } from '../lib/vnDay';

export type CalendarEvent = {
  id: string;
  title: string;
  start: Date;
  end: Date;
  /** Loại (khoá trong cấu hình loại của màn): quyết định màu, biểu tượng. */
  kind: string;
  status?: 'open' | 'done' | 'cancelled' | undefined;
  /** Người hoặc phòng (khi xem "Theo người", "Theo phòng"). */
  resource?: string | undefined;
  /** Dòng phụ (mã bản ghi, cơ sở…). */
  subtitle?: string | undefined;
};

const DAY_MS = 86_400_000; // allow-number: số mili giây trong một ngày
const WEEK = 7; // allow-number: số ngày trong tuần
const MS_PER_HOUR = 3_600_000; // allow-number: số mili giây trong một giờ
const MONTH_ROWS = 6; // allow-number: lưới tháng luôn 6 tuần để không nhảy chiều cao

/** Ngày hôm nay theo giờ Việt Nam (R-HT-07, Q-172), dạng 00:00 của ngày đó trên lịch của máy, để khớp ô ngày của lưới. */
export function vnToday(now: Date = new Date()): Date {
  const [y, m, d] = vnDayBounds(now).dateKey.split('-').map(Number);
  return new Date(y ?? 0, (m ?? 1) - 1, d ?? 1);
}
/**
 * Đổi một thời điểm thật sang «giờ treo tường Việt Nam» (R-HT-07, Q-172): Date có các trường giờ, ngày của MÁY khớp đúng ngày giờ ở Việt Nam,
 * để lưới Calendar (nhóm theo ngày, vẽ theo giờ bằng getHours, getDate của máy) hiện sự kiện đúng ngày giờ VN dù trình duyệt đặt múi giờ nào.
 */
export function vnWall(d: Date): Date {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Asia/Ho_Chi_Minh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(d);
  const n = (t: string) => Number(parts.find((x) => x.type === t)?.value ?? 0);
  return new Date(n('year'), n('month') - 1, n('day'), n('hour'), n('minute'), n('second'));
}
export const startOfDay = (d: Date) => new Date(d.getFullYear(), d.getMonth(), d.getDate());

/**
 * Cửa sổ thời điểm cần tải cho Calendar (A26, R-HT-07): `anchor` và các ngày của tuần, tháng là NGÀY LỊCH (00:00 trên lịch của máy); cửa sổ trả về là thời điểm thật
 * từ 00:00 giờ Việt Nam của ngày đầu đến 00:00 giờ Việt Nam sau ngày cuối, không phụ thuộc múi giờ của máy (trình duyệt ở UTC lúc 00:00–07:00 giờ Việt Nam không còn tải lệch ngày).
 */
const NOON_VN_UTC_HOUR = 5; // allow-number: 12:00 giờ Việt Nam = 05:00 UTC, giữa ngày nên chắc chắn thuộc ngày đó

/** 00:00 giờ Việt Nam của ngày lịch (năm, tháng 1–12, ngày). */
function vnDayStart(year: number, month: number, day: number): Date {
  return vnDayBounds(new Date(Date.UTC(year, month - 1, day, NOON_VN_UTC_HOUR))).start;
}

export function calendarWindowVn(
  mode: 'day' | 'week' | 'month',
  anchor: Date,
): { from: Date; to: Date } {
  const days =
    mode === 'day' ? [startOfDay(anchor)] : mode === 'week' ? weekDays(anchor) : monthGrid(anchor);
  const first = days[0] ?? startOfDay(anchor);
  const last = days[days.length - 1] ?? first;
  return {
    from: vnDayStart(first.getFullYear(), first.getMonth() + 1, first.getDate()),
    to: vnDayStart(last.getFullYear(), last.getMonth() + 1, last.getDate() + 1),
  };
}
export const addDays = (d: Date, n: number) =>
  new Date(d.getFullYear(), d.getMonth(), d.getDate() + n);
export const sameDay = (a: Date, b: Date) =>
  a.getFullYear() === b.getFullYear() &&
  a.getMonth() === b.getMonth() &&
  a.getDate() === b.getDate();

/** Thứ Hai của tuần chứa ngày `d`. */
export function mondayOf(d: Date): Date {
  const day = startOfDay(d);
  return addDays(day, -((day.getDay() + WEEK - 1) % WEEK));
}

export function weekDays(anchor: Date): Date[] {
  const monday = mondayOf(anchor);
  return Array.from({ length: WEEK }, (_, i) => addDays(monday, i));
}

/** Lưới tháng: 6 tuần, bắt đầu từ thứ Hai của tuần chứa ngày 1. */
export function monthGrid(anchor: Date): Date[] {
  const first = new Date(anchor.getFullYear(), anchor.getMonth(), 1);
  const start = mondayOf(first);
  return Array.from({ length: MONTH_ROWS * WEEK }, (_, i) => addDays(start, i));
}

export type Placed = CalendarEvent & {
  top: number;
  height: number;
  /** Cột và số cột khi các sự kiện trùng giờ đứng cạnh nhau. */
  lane: number;
  lanes: number;
};

/**
 * Vị trí các sự kiện của một ngày trên lưới giờ. `hourHeight` là chiều cao một giờ (px); sự kiện nằm ngoài
 * khoảng giờ hiển thị được kẹp vào mép. Trùng giờ thì chia cột.
 */
export function layoutDay(
  events: CalendarEvent[],
  day: Date,
  startHour: number,
  endHour: number,
  hourHeight: number,
  minHeight = hourHeight / 2,
): Placed[] {
  const origin = startOfDay(day).getTime() + startHour * MS_PER_HOUR;
  const limit = startOfDay(day).getTime() + endHour * MS_PER_HOUR;
  const totalPx = (endHour - startHour) * hourHeight;
  const items = events
    .filter((e) => sameDay(e.start, day))
    .sort((a, b) => a.start.getTime() - b.start.getTime() || a.end.getTime() - b.end.getTime())
    .map((e) => {
      const s = Math.max(origin, Math.min(limit, e.start.getTime()));
      const t = Math.max(s, Math.min(limit, e.end.getTime()));
      const height = Math.max(minHeight, ((t - s) / MS_PER_HOUR) * hourHeight);
      // Kiểm staging 22/12 (#1650): phiếu 23:54 được nâng lên chiều cao tối thiểu nên tràn khỏi đáy lưới; đẩy lên cho nằm gọn trong lưới.
      const top = Math.max(
        0,
        Math.min(((s - origin) / MS_PER_HOUR) * hourHeight, totalPx - height),
      );
      return {
        ...e,
        top,
        height,
        lane: 0,
        lanes: 1,
      };
    });

  // Chia cột theo từng cụm sự kiện chồng lên nhau.
  let cluster: typeof items = [];
  let clusterEnd = -Infinity;
  const flush = () => {
    const laneEnds: number[] = [];
    for (const item of cluster) {
      let lane = laneEnds.findIndex((end) => end <= item.top);
      if (lane < 0) {
        lane = laneEnds.length;
        laneEnds.push(0);
      }
      laneEnds[lane] = item.top + item.height;
      item.lane = lane;
    }
    for (const item of cluster) item.lanes = Math.max(1, laneEnds.length);
    cluster = [];
    clusterEnd = -Infinity;
  };
  for (const item of items) {
    if (cluster.length > 0 && item.top >= clusterEnd) flush();
    cluster.push(item);
    clusterEnd = Math.max(clusterEnd, item.top + item.height);
  }
  flush();
  return items;
}

/** Số mili giây giữa hai ngày theo lịch (dùng để tính "đang ở tuần nào"). */
export function daysBetween(a: Date, b: Date): number {
  return Math.round((startOfDay(b).getTime() - startOfDay(a).getTime()) / DAY_MS);
}

const LAST_HOUR = 23; // allow-number: giờ cuối cùng trong ngày

/**
 * Khung giờ của lưới Ngày/Tuần: mở rộng khung mặc định của màn cho vừa sự kiện sớm nhất và muộn nhất (giờ treo tường,
 * đã đổi sang giờ Việt Nam). Sự kiện qua nửa đêm thì kéo tới hết 23 giờ.
 */
export function hourRange(
  events: { start: Date; end: Date }[],
  baseStart: number,
  baseEnd: number,
): { startHour: number; endHour: number } {
  let startHour = baseStart;
  let endHour = baseEnd;
  for (const e of events) {
    startHour = Math.min(startHour, e.start.getHours());
    const sameDay = e.end.toDateString() === e.start.toDateString();
    // Kết thúc đúng đầu giờ (09:00) thì giờ cuối là 8; qua ngày hôm sau thì tới 23.
    const last = !sameDay
      ? LAST_HOUR
      : e.end.getMinutes() === 0 && e.end.getHours() > e.start.getHours()
        ? e.end.getHours() - 1
        : e.end.getHours();
    endHour = Math.max(endHour, last);
  }
  return { startHour, endHour: Math.min(endHour, LAST_HOUR) };
}

/**
 * Soi UX 2 (khung SOI2_TS05_lich_tuan, Chat 15:12 23/12): lưới Ngày, Tuần có vùng cuộn riêng thì mở sẵn sao cho thấy
 * sự kiện MUỘN nhất trong khung nhìn. Sớm nhất và muộn nhất cùng vừa khung thì thấy cả hai (sớm nhất ở mép trên).
 * Trả số px cần cuộn từ đầu lưới; không có sự kiện thì 0. `viewPx` là chiều cao phần giờ nhìn thấy (đã trừ hàng ngày).
 */
export function eventScrollTop(
  events: { start: Date; end: Date }[],
  startHour: number,
  hourPx: number,
  viewPx: number,
): number {
  if (events.length === 0) return 0;
  const hourOf = (d: Date) => d.getHours() + d.getMinutes() / 60; // allow-number: 60 phút một giờ
  const top = Math.max(0, Math.min(...events.map((e) => hourOf(e.start))) - startHour) * hourPx;
  // Phiếu qua nửa đêm (23:54–00:54) có giờ kết thúc 0: tính đáy tới hết giờ cuối ngày, như hourRange (kiểm staging 20:05 23/12).
  const endOf = (e: { start: Date; end: Date }) =>
    e.end.toDateString() === e.start.toDateString() ? hourOf(e.end) : LAST_HOUR + 1;
  const bottom = Math.max(0, Math.max(...events.map(endOf)) - startHour) * hourPx;
  if (bottom - top <= viewPx) return Math.floor(top);
  return Math.max(0, Math.ceil(bottom - viewPx));
}
