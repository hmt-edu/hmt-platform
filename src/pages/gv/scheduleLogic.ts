// GV-03 Lịch dạy: hàm thuần cho khung tuần (giờ Việt Nam). Máy chủ quyết buổi nào thuộc giáo viên (R-GV-08, hàm app.teacher_my_sessions);
// trang chỉ chia buổi theo ngày trong tuần và đặt chữ, màu theo loại buổi.
import { addDays, formatDayHeading, hhmm, sessionTitle, type MySession } from './todayLogic';
import type { IconName } from '../../ui/icons';
import type { TagTone } from '../../ui/Data';

export const DAYS_IN_WEEK = 7; // allow-number: một tuần có bảy ngày (hiển thị lịch tuần, không phải số nghiệp vụ)
const MONDAY_OFFSET = 6; // allow-number: đổi thứ (Chủ Nhật = 0) sang vị trí trong tuần bắt đầu từ Thứ Hai
const SHORT_WEEKDAYS = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];

/** Ngày Thứ Hai của tuần chứa ngày đã cho (yyyy-mm-dd). */
export function mondayOf(dateKey: string): string {
  const dow = new Date(`${dateKey}T12:00:00Z`).getUTCDay();
  return addDays(dateKey, -((dow + MONDAY_OFFSET) % DAYS_IN_WEEK));
}

/** Bảy ngày của tuần bắt đầu từ Thứ Hai. */
export function weekDays(mondayKey: string): string[] {
  return Array.from({ length: DAYS_IN_WEEK }, (_, i) => addDays(mondayKey, i));
}

/** "26/10 – 01/11" */
export function weekLabel(mondayKey: string): string {
  const fmt = (k: string) => k.slice(8, 10) + '/' + k.slice(5, 7); // allow-number: cắt chuỗi yyyy-mm-dd
  return `${fmt(mondayKey)} – ${fmt(addDays(mondayKey, DAYS_IN_WEEK - 1))}`;
}

/** "T2 26" cho nút ngày trên điện thoại. */
export function dayChip(dateKey: string): { weekday: string; day: string } {
  const dow = new Date(`${dateKey}T12:00:00Z`).getUTCDay();
  return { weekday: SHORT_WEEKDAYS[dow] ?? '', day: dateKey.slice(8, 10) }; // allow-number: cắt chuỗi yyyy-mm-dd
}

/** «T3 01/12». */
export function sessionCrumbDay(dateKey: string): string {
  const { weekday, day } = dayChip(dateKey);
  return `${weekday} ${day}/${dateKey.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd
}

/** «Buổi 21 · T3 01/12» cho đường dẫn trên thanh trên (Chat 00:02 02/12, G3); buổi không số chỉ còn thứ và ngày. */
export function sessionCrumb(s: { session_no: number | null; session_date: string }): string {
  const date = sessionCrumbDay(s.session_date);
  return s.session_no ? `Buổi ${s.session_no} · ${date}` : date;
}

/** Chia buổi theo ngày (đủ mọi ngày đã cho, ngày không có buổi là mảng rỗng), xếp theo giờ bắt đầu rồi giờ kết thúc. */
export function groupByDay(rows: MySession[], days: string[]): Record<string, MySession[]> {
  const out: Record<string, MySession[]> = Object.fromEntries(days.map((d) => [d, []]));
  for (const s of rows) out[s.session_date]?.push(s);
  for (const list of Object.values(out))
    list.sort(
      (a, b) => a.start_time.localeCompare(b.start_time) || a.end_time.localeCompare(b.end_time),
    );
  return out;
}

const TYPE_TONES: Record<string, TagTone> = {
  CHINH: 'info',
  CUNG_CO: 'warning',
  HOC_BU: 'brand',
  BO_TRO: 'success',
};

/** Màu theo loại buổi; loại lạ dùng màu trung tính. Luôn kèm chữ (typeLabel), không chỉ dùng màu. */
export function typeTone(typeCode: string): TagTone {
  return TYPE_TONES[typeCode] ?? 'neutral';
}

/** Tên loại buổi: ưu tiên tên từ danh mục (máy chủ trả), không có thì mã. */
export function typeLabel(s: Pick<MySession, 'type_code' | 'session_type_name'>): string {
  return s.session_type_name?.trim() || s.type_code;
}

/** Dòng phụ của buổi: giờ, phòng (nếu có). */
export function timeAndRoom(s: MySession): string {
  return [`${hhmm(s.start_time)}–${hhmm(s.end_time)}`, s.room_name?.trim() || null]
    .filter(Boolean)
    .join(' · ');
}

/** Ngày được chọn khi mở tuần: hôm nay nếu nằm trong tuần, không thì Thứ Hai. */
export function defaultDay(days: string[], todayKey: string): string {
  return days.includes(todayKey) ? todayKey : (days[0] ?? todayKey);
}

export { formatDayHeading };

const MONTHS_IN_YEAR = 12; // allow-number: một năm có mười hai tháng (hiển thị lịch tháng, không phải số nghiệp vụ)

/** Ngày mùng 1 của tháng chứa ngày đã cho (yyyy-mm-dd). */
export function monthStartOf(dateKey: string): string {
  return `${dateKey.slice(0, 8)}01`; // allow-number: cắt chuỗi yyyy-mm-dd
}

/** Mùng 1 của tháng cách tháng đã cho n tháng (n âm là lùi). */
export function addMonths(monthKey: string, n: number): string {
  const year = Number(monthKey.slice(0, 4)); // allow-number: cắt chuỗi yyyy-mm-dd
  const month = Number(monthKey.slice(5, 7)) - 1; // allow-number: cắt chuỗi yyyy-mm-dd
  const total = year * MONTHS_IN_YEAR + month + n;
  const y = Math.floor(total / MONTHS_IN_YEAR);
  const m = (total % MONTHS_IN_YEAR) + 1;
  return `${String(y).padStart(4, '0')}-${String(m).padStart(2, '0')}-01`; // allow-number: định dạng yyyy-mm-dd
}

/** "Tháng 11/2026" */
export function monthLabel(monthKey: string): string {
  return `Tháng ${monthKey.slice(5, 7)}/${monthKey.slice(0, 4)}`; // allow-number: cắt chuỗi yyyy-mm-dd
}

/** Các tuần (mỗi tuần bảy ngày, từ Thứ Hai) phủ kín tháng chứa ngày đã cho; ngày thuộc tháng khác vẫn có mặt để đủ hàng. */
export function monthWeeks(monthKey: string): string[][] {
  const first = monthStartOf(monthKey);
  const last = addDays(addMonths(first, 1), -1);
  const weeks: string[][] = [];
  for (let monday = mondayOf(first); monday <= last; monday = addDays(monday, DAYS_IN_WEEK))
    weeks.push(weekDays(monday));
  return weeks;
}

/** Ngày có thuộc tháng đang xem không (để làm mờ ngày thừa của tuần đầu, cuối). */
export function inMonth(dateKey: string, monthKey: string): boolean {
  return dateKey.slice(0, 7) === monthKey.slice(0, 7); // allow-number: so yyyy-mm
}

/** Loại buổi thường (khung GV2-03 không ghi chữ cho loại này; loại khác ghi sau tên buổi). */
const MAIN_TYPE = 'CHINH';

/** Tên buổi trên thẻ lịch: môn, mã lớp, số buổi; buổi không đánh số mà khác buổi chính thì ghi tên loại thay vào. */
export function cardTitle(s: MySession): string {
  return s.session_no || s.type_code === MAIN_TYPE
    ? sessionTitle(s)
    : `${sessionTitle(s)} · ${typeLabel(s)}`;
}

/** Tên trên ô lưới tuần (khung GV2-03_lich_tuan: «Toán K09 NC · Buổi 20»): mã lớp xuống dòng riêng nên không nằm trong tên. */
export function blockTitle(s: MySession): string {
  return cardTitle({ ...s, class_code: '' });
}

export type CardEdge = 'danger' | 'info' | 'warning' | 'success' | 'neutral' | 'nhap';

/**
 * Màu viền trái của thẻ theo nhãn (chú giải khung GV2-03_lich_tuan): đỏ thắng, rồi «Đang diễn ra», rồi vàng, rồi «Đúng hạn».
 * Màu lấy từ `tone` máy chủ trả; buổi Nháp chưa có cảnh báo đỏ thì viền đứt.
 */
export function cardEdge(s: Pick<MySession, 'status_code' | 'labels'>): CardEdge {
  const labels = s.labels ?? [];
  if (labels.some((l) => l.tone === 'danger')) return 'danger';
  if (s.status_code === 'NHAP') return 'nhap';
  for (const tone of ['info', 'warning', 'success'] as const)
    if (labels.some((l) => l.tone === tone)) return tone;
  return 'neutral';
}

const STATUS_TAGS: Record<string, { text: string; tone: 'info' | 'neutral'; icon: IconName }> = {
  NHAP: { text: 'Nháp', tone: 'neutral', icon: 'edit' },
  DA_CHOT: { text: 'Chốt lịch', tone: 'info', icon: 'lock' },
  DONE: { text: 'Hoàn thành', tone: 'neutral', icon: 'done' },
};

/** Nhãn trạng thái buổi (GHI_CHU GV2, bảng nhãn): Nháp, Đã chốt, Done. Trạng thái khác thì không có. */
export function statusTag(statusCode: string) {
  return STATUS_TAGS[statusCode] ?? null;
}

const TONE_ICONS: Record<string, IconName> = {
  danger: 'alert',
  warning: 'warning',
  info: 'info',
  success: 'check',
  neutral: 'info',
};

/** Biểu tượng của nhãn máy chủ (nhãn luôn kèm biểu tượng và chữ). */
export function labelIcon(label: { code: string; tone: string }): IconName {
  if (label.code === 'DA_XUAT_BAO_CAO_LOP') return 'download';
  return TONE_ICONS[label.tone] ?? 'info';
}

/** Chữ ngắn cho ô hẹp của lưới tuần: phần trước dấu hai chấm ("Còn thiếu: Nhận xét 7/10" → "Còn thiếu"). */
export function shortLabel(text: string): string {
  return text.split(':')[0]?.trim() ?? text;
}

/**
 * Chữ dải «còn nợ việc». Số quá hạn đếm theo nhãn máy chủ «QUA_HAN»; chỉ ghi khi đã tải đủ mọi dòng (đếm thiếu thì không ghi).
 */
export function debtText(result: { total: number; rows: Pick<MySession, 'labels'>[] }) {
  if (result.total <= 0) return null;
  const base = `${result.total} buổi còn nợ việc`;
  if (result.rows.length < result.total) return base;
  const overdue = result.rows.filter((r) => r.labels?.some((l) => l.code === 'QUA_HAN')).length;
  return overdue > 0 ? `${base} · ${overdue} quá hạn` : base;
}

const MINUTES_PER_HOUR = 60; // allow-number: đổi đơn vị giờ sang phút
export const GRID_FIRST_HOUR = 9; // allow-number: khoảng không có buổi nào thì lưới theo khung GV2-03_lich_tuan, từ 09:00
export const GRID_LAST_HOUR = 22; // allow-number: khoảng không có buổi nào thì lưới tới 22:00

export function minutesOf(time: string): number {
  const [h, m] = time.split(':').map(Number);
  return (h ?? 0) * MINUTES_PER_HOUR + (m ?? 0);
}

/**
 * Khoảng giờ của lưới (B7): chỉ từ giờ buổi sớm nhất tới giờ buổi muộn nhất đang xem, làm tròn ra giờ chẵn, để không còn mảng lưới trống dài.
 * Không có buổi nào thì giữ khoảng mặc định của khung.
 */
export function gridHours(rows: Pick<MySession, 'start_time' | 'end_time'>[]): {
  first: number;
  last: number;
} {
  if (rows.length === 0) return { first: GRID_FIRST_HOUR, last: GRID_LAST_HOUR };
  return {
    first: Math.floor(Math.min(...rows.map((s) => minutesOf(s.start_time))) / MINUTES_PER_HOUR),
    last: Math.ceil(Math.max(...rows.map((s) => minutesOf(s.end_time))) / MINUTES_PER_HOUR),
  };
}

const VN_CLOCK = new Intl.DateTimeFormat('en-GB', {
  timeZone: 'Asia/Ho_Chi_Minh',
  hour: '2-digit',
  minute: '2-digit',
  hourCycle: 'h23',
});

/** Vạch «Bây giờ» của lưới (khung GV2-03_lich_tuan): giờ Việt Nam và số phút tính từ đầu lưới; ngoài khoảng giờ thì null. */
export function nowMark(now: Date, first: number, last: number) {
  const label = VN_CLOCK.format(now);
  const offset = minutesOf(label) - first * MINUTES_PER_HOUR;
  return offset < 0 || offset > (last - first) * MINUTES_PER_HOUR ? null : { label, offset };
}

export type Placed = { session: MySession; lane: number; lanes: number };

/**
 * Xếp làn cho các buổi trùng giờ trong một ngày (`list` đã xếp theo giờ bắt đầu): mỗi cụm chồng nhau chia đều bề rộng cột.
 * `minMinutes` là chiều cao tối thiểu của một ô quy ra phút, để ô của buổi rất ngắn không đè lên ô sau.
 */
export function placeInLanes(list: MySession[], minMinutes = 0): Placed[] {
  const out: Placed[] = [];
  let cluster: { session: MySession; lane: number }[] = [];
  let laneEnds: number[] = [];
  let clusterEnd = 0;
  const flush = () => {
    for (const c of cluster) out.push({ ...c, lanes: laneEnds.length });
    cluster = [];
    laneEnds = [];
  };
  for (const session of list) {
    const start = minutesOf(session.start_time);
    const end = Math.max(minutesOf(session.end_time), start + minMinutes);
    if (cluster.length > 0 && start >= clusterEnd) flush();
    const free = laneEnds.findIndex((e) => e <= start);
    const lane = free === -1 ? laneEnds.length : free;
    laneEnds[lane] = end;
    cluster.push({ session, lane });
    clusterEnd = cluster.length === 1 ? end : Math.max(clusterEnd, end);
  }
  flush();
  return out;
}

/**
 * Lưới giờ chỉ dùng được khi mỗi cột còn đủ rộng để đọc và bấm: không ngày nào phải chia quá `maxLanes` làn.
 * Quá số đó thì màn hiện cột thẻ theo ngày.
 */
export function gridFits(
  days: string[],
  byDay: Record<string, MySession[]>,
  maxLanes: number,
  minMinutes = 0,
): boolean {
  return days.every((d) =>
    placeInLanes(byDay[d] ?? [], minMinutes).every((p) => p.lanes <= maxLanes),
  );
}
