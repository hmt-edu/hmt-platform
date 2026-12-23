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

const COLUMN_WEEKDAYS = ['CN', 'Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7'];

/**
 * Đầu cột lưới tuần (artifact S02a): HAI dòng, «Thứ 2» nhỏ xám ở trên, «07/12» to đậm ở dưới; chủ nhật ghi «CN».
 */
export function columnHeadParts(dateKey: string): { weekday: string; date: string } {
  const dow = new Date(`${dateKey}T12:00:00Z`).getUTCDay();
  return {
    weekday: COLUMN_WEEKDAYS[dow] ?? '',
    date: `${dateKey.slice(8, 10)}/${dateKey.slice(5, 7)}`, // allow-number: cắt chuỗi yyyy-mm-dd
  };
}

/** Ngày đủ năm «17/12/2026» (artifact S02b, cột Ngày của Danh sách). */
export function fullDate(dateKey: string): string {
  return `${dateKey.slice(8, 10)}/${dateKey.slice(5, 7)}/${dateKey.slice(0, 4)}`; // allow-number: cắt chuỗi yyyy-mm-dd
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

/** Mọi ngày từ `from` tới `to` (yyyy-mm-dd, tính cả hai đầu). */
export function rangeDays(from: string, to: string): string[] {
  const out: string[] = [];
  for (let d = from; d <= to; d = addDays(d, 1)) out.push(d);
  return out;
}

/** Các tuần đủ bảy ngày (từ Thứ Hai) phủ kín khoảng ngày: lưới Tuần và lưới Tháng của Lịch dạy theo ô «Ngày học». */
export function rangeWeeks(from: string, to: string): string[][] {
  const weeks: string[][] = [];
  for (let monday = mondayOf(from); monday <= to; monday = addDays(monday, DAYS_IN_WEEK))
    weeks.push(weekDays(monday));
  return weeks;
}

/** «07/12 – 13/12/2026» (năm của ngày cuối). */
export function rangeLabel(from: string, to: string): string {
  const fmt = (k: string) => `${k.slice(8, 10)}/${k.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd
  return `${fmt(from)} – ${fmt(to)}/${to.slice(0, 4)}`; // allow-number: cắt chuỗi yyyy-mm-dd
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

/** Ô «Ngày học» của Lịch dạy trên điện thoại (anh Trường 08/12 15:35, thay ‹ › và «Hôm nay»): điện thoại xem theo tuần nên chỉ có mốc tuần. */
export const PHONE_WEEK_PRESETS = [
  { key: 'week', label: 'Tuần này', weeks: 0 },
  { key: 'next-week', label: 'Tuần sau', weeks: 1 },
  { key: 'last-week', label: 'Tuần trước', weeks: -1 },
] as const;

/** Mốc của tuần bắt đầu `monday`; null nếu tuần đó không thuộc ba mốc. */
export function phoneWeekPreset(monday: string, todayKey: string): string | null {
  const current = mondayOf(todayKey);
  return (
    PHONE_WEEK_PRESETS.find((p) => addDays(current, p.weeks * DAYS_IN_WEEK) === monday)?.key ?? null
  );
}

/** Thứ Hai của tuần theo mốc; mốc lạ thì tuần này. */
export function phoneWeekMonday(preset: string, todayKey: string): string {
  const weeks = PHONE_WEEK_PRESETS.find((p) => p.key === preset)?.weeks ?? 0;
  return addDays(mondayOf(todayKey), weeks * DAYS_IN_WEEK);
}

/**
 * Mã lớp rút gọn trên ô lịch (anh Trường 08/12): bỏ cơ sở và năm học ở đầu mã (spec 02: `CS-Năm-Môn-…`),
 * ví dụ `CS5-2627-TOAN-K08-CB-A-001` → `TOAN-K08-CB-A-001`. Mã không theo chuẩn thì giữ nguyên.
 */
export function shortClassCode(code: string): string {
  return code.replace(/^[^-]+-\d{4}-/, '');
}

/**
 * Bốn dòng của ô buổi trên Lịch dạy (anh Trường 08/12): mã lớp rút gọn · «16:00–17:30 · B28» · cơ sở · phòng hoặc hình thức học
 * (Online) · trạng thái buổi. Tên trạng thái lấy từ danh mục máy chủ (`status_name`, migration 807).
 */
export function cardLines(s: MySession): [string, string, string, string] {
  const time = `${hhmm(s.start_time)}–${hhmm(s.end_time)}`;
  const no = s.session_no ? `B${String(s.session_no)}` : (s.session_type_name ?? typeLabel(s));
  // Artifact S02a: không ghi «Offline» khi buổi không có phòng; chỉ ghi hình thức học khi KHÔNG phải học tại cơ sở (Online).
  const mode = s.delivery_mode_name?.trim() || null;
  const offline = (s.delivery_mode_code ?? mode ?? '').toLowerCase() === 'offline';
  const place = s.room_name?.trim() || (offline ? null : mode);
  return [
    // Artifact S02a: bỏ cả đuôi «-001» của mã lớp (rê chuột vẫn hiện mã đầy đủ).
    shortClassCode(s.class_code).replace(/-001$/, ''),
    [time, no].filter(Boolean).join(' · '),
    [s.branch_name?.trim() || null, place].filter(Boolean).join(' · '),
    statusText(s),
  ];
}

/** Biểu tượng trạng thái ở dòng cuối của ô buổi (artifact S02a, cùng bộ với Kanban): Nháp ≡, Chốt lịch đồng hồ, Hoàn thành tích, Quá hạn cảnh báo. */
export function statusIcon(statusCode: string, overdue: boolean): IconName {
  if (statusCode === 'DA_CHOT' && overdue) return 'alert';
  if (statusCode === 'DONE') return 'check';
  if (statusCode === 'DA_CHOT') return 'clock';
  return 'viewList';
}

/**
 * Tên trạng thái trên ô, thẻ: chỉ phần trạng thái, bỏ sub-stage («Huỷ · Được tạo lại» → «Huỷ»; Chat chốt 08/12 16:08,
 * sub-stage hiện ở màn Buổi dạy). Tên lấy từ danh mục máy chủ (`status_name`, migration 807).
 */
export function statusText(s: Pick<MySession, 'status_code' | 'status_name'>): string {
  const name = s.status_name ?? statusTag(s.status_code)?.text ?? '';
  return name.split(' · ')[0] ?? name;
}

/**
 * Màu ô buổi theo trạng thái, theo canvas «Cổng Giáo viên» S02 (anh duyệt 10/12): Nháp xám nhạt · Chốt lịch vàng nhạt ·
 * Quá hạn đỏ nhạt · Hoàn thành xanh lá · Huỷ xám gạch ngang.
 */
export function statusFill(statusCode: string, overdue = false): string {
  if (statusCode === 'DA_CHOT')
    return overdue
      ? 'bg-danger-subtle text-on-danger-subtle border-l-[3px] border-l-danger-solid'
      : 'bg-warning-subtle text-on-warning-subtle border-l-[3px] border-l-warning-solid';
  if (statusCode === 'DONE')
    return 'bg-success-subtle text-on-success-subtle border-l-[3px] border-l-success-solid';
  if (statusCode.startsWith('HUY')) return 'bg-neutral-200 text-fg line-through';
  return 'bg-surface-subtle text-fg-label';
}

/** Ô buổi trong lịch THÁNG (artifact S02): cùng màu nền, chữ như statusFill nhưng KHÔNG có vạch trái. */
export function monthChipFill(statusCode: string, overdue = false): string {
  return statusFill(statusCode, overdue)
    .replace(/\s*border-l-\[3px\]\s+border-l-\S+/, '')
    .trim();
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
/** Dự phòng khi máy chủ chưa trả khung giờ lưới (tham số teacher_schedule_grid_first_hour / _last_hour, migration 809). */
export const GRID_FIRST_HOUR = 7; // allow-number: dự phòng hiển thị, giá trị thật là tham số Cài đặt
export const GRID_LAST_HOUR = 22; // allow-number: dự phòng hiển thị, giá trị thật là tham số Cài đặt

export function minutesOf(time: string): number {
  const [h, m] = time.split(':').map(Number);
  return (h ?? 0) * MINUTES_PER_HOUR + (m ?? 0);
}

/**
 * Khoảng giờ của lưới (quyết định anh Trường 08/12): đủ khung theo tham số Cài đặt (mặc định 07:00–22:00), lưới có thanh cuộn.
 * Buổi sớm hơn giờ đầu hoặc muộn hơn giờ cuối thì lưới mở rộng cho đủ, làm tròn ra giờ chẵn.
 */
export function gridHours(
  rows: Pick<MySession, 'start_time' | 'end_time'>[],
  frame: { first?: number | undefined; last?: number | undefined } = {},
): { first: number; last: number } {
  const first = frame.first ?? GRID_FIRST_HOUR;
  const last = frame.last ?? GRID_LAST_HOUR;
  if (rows.length === 0) return { first, last };
  return {
    first: Math.min(
      first,
      Math.floor(Math.min(...rows.map((s) => minutesOf(s.start_time))) / MINUTES_PER_HOUR),
    ),
    last: Math.max(
      last,
      Math.ceil(Math.max(...rows.map((s) => minutesOf(s.end_time))) / MINUTES_PER_HOUR),
    ),
  };
}

/**
 * Mốc (phút trong ngày) để lưới giờ cuộn tới khi mở: cửa sổ nhìn thấy được `windowMinutes` phút, chọn mốc bắt đầu ở một buổi
 * sao cho nhiều buổi nằm trọn trong cửa sổ nhất; hoà thì lấy mốc sớm nhất. Không có buổi thì trả null.
 * (Ra soát V1: tuần có buổi 08:00 lẫn 18:00 không để các buổi chiều rơi hết dưới mép khung.)
 */
export function bestScrollStart(
  rows: Pick<MySession, 'start_time' | 'end_time'>[],
  windowMinutes: number,
): number | null {
  if (rows.length === 0) return null;
  const spans = rows.map((s) => ({ from: minutesOf(s.start_time), to: minutesOf(s.end_time) }));
  let best = Math.min(...spans.map((x) => x.from));
  let bestCount = -1;
  for (const start of [...new Set(spans.map((x) => x.from))].sort((a, b) => a - b)) {
    const count = spans.filter((x) => x.from >= start && x.to <= start + windowMinutes).length;
    if (count > bestCount) {
      best = start;
      bestCount = count;
    }
  }
  return best;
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

/** Một cụm buổi đặt chung một chỗ trên lưới: một buổi, hoặc nhiều buổi chồng nhau xếp dọc. */
export type Cluster = {
  sessions: MySession[];
  /** Phút bắt đầu, kết thúc của cả cụm (tính cả chiều cao tối thiểu của ô). */
  start: number;
  end: number;
  /** Phút kết thúc THẬT lớn nhất trong cụm (không cộng phần ô kéo dài): khung hiển thị của cụm dừng ở đây. */
  stop: number;
  /** Có ít nhất hai buổi trùng giờ THẬT (không tính phần ô kéo dài cho đủ chữ): hiện dấu đỏ «Trùng giờ». */
  overlap: boolean;
};

/**
 * Gom các buổi của một ngày (`list` đã xếp theo giờ bắt đầu) thành cụm. Giáo viên không được có hai buổi chồng giờ (anh Trường 08/12);
 * dữ liệu cũ còn trùng thì các buổi trong cụm xếp dọc, cùng bề rộng cột, có dấu «Trùng giờ».
 * `minMinutes` là chiều cao tối thiểu của một ô quy ra phút, để ô của buổi rất ngắn không đè lên ô sau.
 */
export function overlapClusters(list: MySession[], minMinutes = 0): Cluster[] {
  const out: Cluster[] = [];
  let current: Cluster | null = null;
  let realEnd = 0;
  for (const session of list) {
    const start = minutesOf(session.start_time);
    const realStop = minutesOf(session.end_time);
    const end = Math.max(realStop, start + minMinutes);
    if (current && start < current.end) {
      if (start < realEnd) current.overlap = true;
      current.sessions.push(session);
      current.end = Math.max(current.end, end);
      realEnd = Math.max(realEnd, realStop);
      current.stop = Math.max(current.stop, realStop);
      continue;
    }
    current = { sessions: [session], start, end, stop: realStop, overlap: false };
    realEnd = realStop;
    out.push(current);
  }
  return out;
}

/**
 * ‹ ›, «Hôm nay» của Lịch dạy máy tính (canvas S02): khoảng ngày mới theo kiểu đang xem. `anchor` là ngày đang xem (kiểu Ngày)
 * hoặc ngày đầu khoảng. `delta` 0 về hôm nay.
 */
export function shiftRange(
  view: 'ngay' | 'tuan' | 'thang',
  anchor: string,
  delta: -1 | 0 | 1,
  todayKey: string,
): { preset: string; picked: string | null } {
  if (view === 'thang') {
    const first = monthStartOf(todayKey);
    const month =
      delta === 0 ? first : monthStartOf(addDays(monthStartOf(anchor), delta > 0 ? 31 : -1)); // allow-number: 31 ngày sau mùng 1 luôn rơi vào tháng kế
    if (month === first) return { preset: 'month', picked: null };
    const last = addDays(monthStartOf(addDays(month, 31)), -1); // allow-number: như trên, lùi một ngày ra cuối tháng
    return { preset: `range:${month}:${last}`, picked: null };
  }
  const day =
    delta === 0 ? todayKey : addDays(anchor, view === 'ngay' ? delta : delta * DAYS_IN_WEEK);
  const monday = mondayOf(day);
  const preset =
    monday === mondayOf(todayKey) ? 'week' : `range:${monday}:${addDays(monday, DAYS_IN_WEEK - 1)}`;
  return { preset, picked: view === 'ngay' ? day : null };
}

/** «Thứ Sáu 01/01/2027»: năm lấy theo chính ngày đang xem, không theo đầu tuần (tuần vắt năm). */
export function dayTitle(dateKey: string): string {
  return `${formatDayHeading(dateKey)}/${dateKey.slice(0, 4)}`; // allow-number: cắt chuỗi yyyy-mm-dd
}

const FULL_WEEKDAYS = ['Chủ nhật', 'Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7'];

/** «Thứ 7, 19/12/2026» (tab Buổi học theo artifact GV11). */
export function fullDayText(dateKey: string): string {
  const dow = new Date(`${dateKey}T12:00:00Z`).getUTCDay();
  return `${FULL_WEEKDAYS[dow] ?? ''}, ${dateKey.slice(8, 10)}/${dateKey.slice(5, 7)}/${dateKey.slice(0, 4)}`; // allow-number: cắt chuỗi yyyy-mm-dd
}

/** Số giờ trong chữ nhãn của máy chủ («Trễ hạn 287.1h»): bỏ số lẻ nếu tròn, dấu phẩy vi-VN, kèm chữ «giờ» («287 giờ», «287,1 giờ»). */
export function deadlineLabel(text: string): string {
  return text.replace(/(\d+(?:[.,]\d+)?)\s*h\b/g, (_, n: string) => {
    const v = Number(n.replace(',', '.'));
    return `${new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 1 }).format(v)} giờ`; // allow-number: một chữ số lẻ
  });
}

const SESSION_CHIPS: Record<string, { text: string; tone: 'neutral' | 'info' | 'success' }> = {
  NHAP: { text: 'Nháp', tone: 'neutral' },
  DA_CHOT: { text: 'Chốt lịch', tone: 'info' },
  DONE: { text: 'Hoàn thành', tone: 'success' },
};

/** Chip trạng thái buổi ở Chi tiết lớp (artifact GV11): chỉ chữ, không biểu tượng; Hoàn thành xanh lá, Chốt lịch xanh dương, Nháp xám. */
export function sessionChip(statusCode: string) {
  return SESSION_CHIPS[statusCode] ?? null;
}

/**
 * Chip trạng thái buổi, MỘT chỗ cho tab Tổng quan và tab Buổi học (artifact GV11; Chat chốt 15/12): buổi đã Hoàn thành thì «Hoàn thành»,
 * hoặc «Hoàn tất trễ hạn» (vàng, không kèm số giờ) khi máy chủ đã đóng dấu trễ hạn (mã TRE_HAN). «Trễ hạn n giờ» chỉ dùng cho buổi CHƯA hoàn tất
 * (giữ nhãn máy chủ, số giờ đổi qua deadlineLabel). Máy chủ quyết trễ hay không; giao diện không tự tính (R-GV-05).
 */
export function sessionStatusChip(
  statusCode: string,
  deadline: { code: string; text: string; tone: string } | null | undefined,
): { text: string; tone: 'neutral' | 'info' | 'success' | 'warning' | 'danger' } | null {
  const late = deadline?.code === 'TRE_HAN' || deadline?.text.startsWith('Trễ hạn') === true;
  if (statusCode === 'DONE' && late) return { text: 'Hoàn tất trễ hạn', tone: 'warning' };
  if (late && deadline) return { text: deadlineLabel(deadline.text), tone: 'danger' };
  return sessionChip(statusCode);
}
