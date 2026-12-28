// GV2-03 Lịch dạy, kiểu «Danh sách»: hàm thuần cho thứ tự dòng, nhóm theo trạng thái và ô tiến độ. Số và nhãn do máy chủ tính.
import type { ListState } from '../../list/types';
import { addDays, type MySession } from './todayLogic';
import { LOOKBACK_DAYS } from './todoLogic';

/** Ba góc nhìn có sẵn (khung GV2-03_danh_sach). */
export type ListScope = 'tuan' | 'no' | 'chua_xuat';

export const LIST_SCOPES: { value: ListScope; label: string }[] = [
  { value: 'tuan', label: 'Tuần này' },
  { value: 'no', label: 'Việc còn nợ' },
  { value: 'chua_xuat', label: 'Chưa xuất báo cáo lớp' },
];

/** Khoá trong `ListState.quick` giữ góc nhìn: bộ lọc yêu thích (app.saved_filter, GV-203) lưu nguyên `quick` nên «Lưu góc nhìn» không cần migration. */
export const SCOPE_QUICK_KEY = 'scope';

/**
 * Hai Favorite mặc định của Lịch dạy (anh Trường duyệt 04/12, 05/12; lọc theo TRƯỜNG «Hạn hoàn tất» từ 08/12, migration 809):
 * góc nhìn «Việc còn nợ» (mọi buổi còn nợ, không giới hạn ngày) và Hạn hoàn tất «Quá hạn» / «Sắp quá hạn».
 */
export const DEFAULT_FAVORITES: { name: string; filters: Partial<ListState> }[] = [
  {
    name: 'Quá hạn',
    filters: { quick: { [SCOPE_QUICK_KEY]: ['no'], deadline: ['QUA_HAN'] }, datePreset: '' },
  },
  {
    name: 'Sắp quá hạn',
    filters: { quick: { [SCOPE_QUICK_KEY]: ['no'], deadline: ['SAP_QUA_HAN'] }, datePreset: '' },
  },
];

/** Ô «Ngày học» của Lịch dạy (anh Trường 08/12): thời gian chọn bằng bộ lọc, mặc định «Tuần này». Khoảng tự chọn có sẵn ở khuôn K03. */
export const SCHEDULE_DATE_PRESETS = [
  { key: 'week', label: 'Tuần này' },
  { key: 'next-week', label: 'Tuần sau' },
  { key: 'last-week', label: 'Tuần trước' },
  { key: 'month', label: 'Tháng này' },
  { key: 'next-month', label: 'Tháng sau' },
] as const;

/**
 * Tham số gọi app.teacher_my_sessions của Lịch dạy trên máy tính: MỘT lần tải dùng chung cho Lịch, Danh sách, Kanban (F1).
 * Góc nhìn theo ngày: đúng khoảng của ô «Ngày học», gồm buổi Huỷ (cột «Huỷ» của Kanban, ô xám trên Lịch).
 * «Việc còn nợ»: mọi buổi còn nợ (không giới hạn ngày). «Chưa xuất báo cáo lớp»: các buổi gần đây có nhãn đó.
 */
export function scheduleCallParams(
  scope: ListScope,
  range: { from: string; to: string },
  todayKey: string,
): Record<string, unknown> {
  if (scope === 'no') return { p_mode: 'CAN_LAM' };
  if (scope === 'chua_xuat')
    return {
      p_mode: 'NGAY',
      p_from: addDays(todayKey, -LOOKBACK_DAYS),
      p_to: todayKey,
      p_labels: [NOT_EXPORTED_LABEL],
    };
  return { p_mode: 'NGAY', p_from: range.from, p_to: range.to, p_include_cancelled: true };
}

/** Thêm «Tất cả thời gian» khi đang xem góc nhìn Việc còn nợ, Chưa xuất báo cáo lớp (máy chủ tải theo góc nhìn, không theo ngày). */
export const ALL_TIME_PRESET = { key: '', label: 'Tất cả thời gian' } as const;

const MONTH_PRESETS = ['month', 'next-month', 'last-month'];

/** Mốc «Tháng này/sau/trước» (cả tháng): tiêu đề lịch ghi «Tháng 12/2026» thay khoảng ngày. */
export function presetIsMonth(preset: string): boolean {
  return MONTH_PRESETS.includes(preset);
}
const WEEK_PRESETS = ['week', 'next-week', 'last-week', 'today'];

/** Mốc dùng thật: kiểu Lịch và góc nhìn theo ngày không có «Tất cả thời gian», mốc rỗng thì «Tuần này». */
export function effectivePreset(preset: string, calendarOrDated: boolean): string {
  return preset === '' && calendarOrDated ? 'week' : preset;
}

/** Đổi sang kiểu Tháng thì mốc tuần thành «Tháng này»; đổi sang Ngày, Tuần thì mốc tháng thành «Tuần này». Khoảng tự chọn giữ nguyên. */
export function presetForCalendar(preset: string, calendar: 'ngay' | 'tuan' | 'thang'): string {
  if (calendar === 'thang')
    return WEEK_PRESETS.includes(preset) || preset === '' ? 'month' : preset;
  return MONTH_PRESETS.includes(preset) || preset === '' ? 'week' : preset;
}

/**
 * Artifact S02b: kiểu Danh sách mặc định «Tháng này», nhóm theo «Ngày». Chỉ đổi khi trạng thái còn nguyên mặc định của kiểu Lịch
 * (Tuần này, chưa nhóm) nên không ghi đè lựa chọn của giáo viên.
 */
export function stateForListView(state: ListState): ListState {
  return state.datePreset === 'week' && state.group.length === 0
    ? { ...state, datePreset: 'month', group: ['date'] }
    : state;
}

/** Ngược lại: về kiểu Lịch thì «Tháng này + nhóm Ngày» do chính mặc định trên đặt ra trở về «Tuần này», chưa nhóm. */
export function stateForCalendarView(state: ListState): ListState {
  return state.datePreset === 'month' && state.group.length === 1 && state.group[0] === 'date'
    ? { ...state, datePreset: 'week', group: [] }
    : state;
}

/** Trạng thái danh sách buổi ban đầu, mở sẵn một góc nhìn. */
export function initialScheduleState(scope: ListScope): ListState {
  return {
    search: '',
    quick: scope === 'tuan' ? {} : { [SCOPE_QUICK_KEY]: [scope] },
    conditions: [],
    group: [],
    columns: [],
    dateField: 'session_date',
    // Anh Trường 08/12: mặc định «Tuần này», không có «Tất cả thời gian» ở kiểu Lịch. Mở thẳng góc nhìn «Việc còn nợ»,
    // «Chưa xuất báo cáo lớp» (Trang chủ, Favorites) thì xem đủ mọi buổi của góc nhìn: «Tất cả thời gian» (F1).
    datePreset: scope === 'tuan' ? 'week' : '',
  };
}

/** Góc nhìn đang ghi trong trạng thái danh sách; không có hoặc lạ thì «Tuần này». */
export function scopeOfState(state: ListState): ListScope {
  return listScopeOf(state.quick[SCOPE_QUICK_KEY]?.[0] ?? null);
}

/** Đổi góc nhìn, giữ nguyên các lọc khác; «Tuần này» là mặc định nên không ghi khoá. */
export function withScope(state: ListState, scope: ListScope): ListState {
  const rest = Object.fromEntries(
    Object.entries(state.quick).filter(([key]) => key !== SCOPE_QUICK_KEY),
  );
  return { ...state, quick: scope === 'tuan' ? rest : { ...rest, [SCOPE_QUICK_KEY]: [scope] } };
}

/** Góc nhìn ghi trên địa chỉ; giá trị lạ thì «Tuần này». */
export function listScopeOf(value: string | null): ListScope {
  return LIST_SCOPES.find((s) => s.value === value)?.value ?? 'tuan';
}

/** Mã nhãn máy chủ của «Chưa xuất báo cáo lớp» (app.session_labels). */
export const NOT_EXPORTED_LABEL = 'CHUA_GUI_PH';

const ORDER = ['QUA_HAN', 'CON_THIEU', 'DANG_DIEN_RA'];

/** Thứ bậc gấp: Quá hạn → Còn thiếu → Đang diễn ra → còn lại (ghi chú khung GV2-03_kanban). */
function urgency(s: Pick<MySession, 'labels'>): number {
  const found = ORDER.findIndex((code) => s.labels?.some((l) => l.code === code));
  return found === -1 ? ORDER.length : found;
}

/** Theo ngày rồi giờ tăng dần, không xét việc gấp. Dùng khi nhóm theo Ngày/Giờ: thứ tự nhóm là thứ tự dòng đầu tiên của nhóm. */
export function timeOrder(rows: MySession[]): MySession[] {
  const key = (s: MySession) => `${s.session_date}T${s.start_time}`;
  return [...rows].sort((a, b) => key(a).localeCompare(key(b)));
}

/** Xếp việc gấp lên đầu, cùng bậc thì theo ngày rồi giờ. */
export function listOrder(rows: MySession[]): MySession[] {
  const key = (s: MySession) => `${s.session_date}T${s.start_time}`;
  return [...rows].sort((a, b) => urgency(a) - urgency(b) || key(a).localeCompare(key(b)));
}

/** Nhóm trạng thái cho chip trên điện thoại (thay Kanban). Hàm máy chủ không trả buổi Huỷ nên không có chip Huỷ. */
export const STATUS_GROUPS: { code: string; label: string }[] = [
  { code: 'NHAP', label: 'Nháp' },
  { code: 'DA_CHOT', label: 'Chốt lịch' },
  { code: 'DONE', label: 'Hoàn thành' },
];

/** Chip trên điện thoại: ba trạng thái và «Huỷ» (gộp hai trạng thái Huỷ), khung GV2-03_dt_danh_sach_trang_thai. */
export const STATUS_CHIPS: { code: string; label: string }[] = [
  ...STATUS_GROUPS,
  { code: 'HUY', label: 'Huỷ' },
];

export function inStatusChip(statusCode: string, chip: string): boolean {
  return chip === 'HUY' ? isCancelled(statusCode) : statusCode === chip;
}

/** Chip đang chọn: giữ lựa chọn của người dùng; chưa chọn thì «Đã chốt», trống thì nhóm đầu tiên có buổi. */
export function activeStatus(
  rows: Pick<MySession, 'status_code'>[],
  chosen: string | null,
): string {
  if (chosen) return chosen;
  const has = (code: string) => rows.some((s) => inStatusChip(s.status_code, code));
  if (has('DA_CHOT')) return 'DA_CHOT';
  return STATUS_CHIPS.find((g) => has(g.code))?.code ?? 'DA_CHOT';
}

/** Cột Kanban theo trạng thái buổi, trong cột xếp việc gấp lên đầu (khung GV2-03_kanban). */
export function kanbanColumns(rows: MySession[]) {
  const ordered = listOrder(rows);
  return [
    ...STATUS_GROUPS.map((g) => ({
      ...g,
      rows: ordered.filter((s) => s.status_code === g.code),
    })),
    {
      code: CANCELLED_COLUMN,
      label: 'Huỷ',
      rows: ordered.filter((s) => isCancelled(s.status_code)),
    },
  ];
}

export const CANCELLED_COLUMN = 'HUY';

/** Hai trạng thái Huỷ của buổi (có tính phí, không tính phí) cùng vào một cột. */
export function isCancelled(statusCode: string): boolean {
  return statusCode.startsWith('HUY');
}

export type Ratio = { done: number; total: number } | null;

const ratio = (done?: number, total?: number): Ratio =>
  done === undefined || total === undefined || total === 0 ? null : { done, total };

/** Các số của một dòng; null là không áp dụng hoặc chưa có số liệu. Cùng cách đếm với danh sách buổi bên CRM. */
export function sessionNumbers(s: Pick<MySession, 'status_code' | 'progress'>) {
  const p = s.progress;
  return {
    // Có mặt: số em Có mặt hoặc Đi muộn trên số em trong buổi.
    present: ratio(p?.review_total, p?.attendance_total),
    attendance: ratio(p?.attendance_done, p?.attendance_total),
    review: ratio(p?.review_done, p?.review_total),
    homework:
      p?.homework_state === 'CAN_CHAM'
        ? ratio(p.homework_graded ?? p.homework_done, p.homework_total)
        : null,
    // Phiếu từng em chỉ tính ở buổi Done.
    exported: s.status_code === 'DONE' ? ratio(p?.exported_done, p?.exported_total) : null,
  };
}

export function ratioText(r: Ratio): string {
  return r ? `${r.done}/${r.total}` : '—';
}

export type ProgressChip = { key: string; text: string; state: 'done' | 'left' | 'none' };

const chip = (key: string, r: Ratio): ProgressChip => {
  if (!r) return { key, text: `${key} –`, state: 'none' };
  return r.done >= r.total
    ? { key, text: key, state: 'done' }
    : { key, text: `${key} ${r.done}/${r.total}`, state: 'left' };
};

/** Dãy «ĐD · ND · NX · BTVN · Phiếu» trên thẻ điện thoại (khung GV2-03_dt_danh_sach_trang_thai); Phiếu chỉ ở buổi Done. */
export function progressChips(s: Pick<MySession, 'status_code' | 'progress'>): ProgressChip[] {
  const n = sessionNumbers(s);
  const content = s.progress?.content_done;
  return [
    chip('ĐD', n.attendance),
    content === undefined
      ? { key: 'ND', text: 'ND –', state: 'none' }
      : content
        ? { key: 'ND', text: 'ND', state: 'done' }
        : { key: 'ND', text: 'ND thiếu', state: 'left' },
    chip('NX', n.review),
    chip('BTVN', n.homework),
    ...(s.status_code === 'DONE' ? [chip('Phiếu', n.exported)] : []),
  ];
}

/**
 * Độ rộng cột Kanban theo artifact S02c: các cột chia đều, không đổi theo số thẻ (cột rỗng vẫn rộng).
 * `collapsedCode`: cột đang gập (cột Huỷ chưa mở) hẹp lại.
 */
export function columnWidths(
  columns: { code?: string; rows: unknown[] }[],
  collapsedCode?: string,
): string {
  // Artifact S02c: các cột bằng nhau, KHÔNG đổi theo dữ liệu (cột rỗng vẫn rộng); chỉ cột Huỷ đang gập là hẹp.
  const narrow = (c: { code?: string; rows: unknown[] }) =>
    collapsedCode !== undefined && c.code === collapsedCode;
  return columns.map((c) => (narrow(c) ? 'minmax(7rem, 10rem)' : 'minmax(0, 1fr)')).join(' ');
}

/** Nền thẻ Kanban: buổi Nháp xám nhạt có vạch trái (artifact S02c), các trạng thái khác như ô lịch (scheduleLogic.statusFill). */
export function kanbanDraftFill(statusCode: string): string | null {
  return statusCode === 'DA_CHOT' || statusCode === 'DONE' || statusCode.startsWith('HUY')
    ? null
    : 'bg-neutral-100 text-fg-label border-l-[3px] border-l-neutral-400';
}

/** Bỏ dấu và chữ hoa để tìm không phân biệt «Toán»/«toan». */
function foldText(value: string): string {
  return value.normalize('NFD').replace(/\p{M}/gu, '').replace(/đ/gi, 'd').toLowerCase();
}

/** Ô tìm ở Ngày/Tuần trên điện thoại: khớp khi chữ nằm trong môn, mã lớp, hoặc buổi có em trùng tên (useStudentSearch; không phân biệt hoa thường và dấu); ô trống thì khớp hết. */
export function matchesSearch(text: string, query: string): boolean {
  const q = foldText(query.trim());
  return q === '' || foldText(text).includes(q);
}

const MS_PER_HOUR = 3_600_000; // allow-number: đổi đơn vị thời gian
const HOURS_PER_DAY = 24; // allow-number: đổi đơn vị thời gian

export type DeadlineState = 'QUA_HAN' | 'DUOI_24H' | 'CON_HAN';

/**
 * Hạn hoàn tất dạng đếm (anh Trường 04/12): «Quá hạn 3 ngày» / «Quá hạn 5 giờ» (đỏ), «Còn 5 giờ» (vàng, dưới 24 giờ),
 * «Còn 2 ngày» (thường). Chỉ đổi chữ hiển thị; giá trị giờ thật vẫn là `deadline_at` của máy chủ. Làm tròn xuống, tối thiểu 1.
 */
export function deadlineCountdown(
  deadlineIso: string,
  now: Date,
): { state: DeadlineState; text: string } {
  const hours = (new Date(deadlineIso).getTime() - now.getTime()) / MS_PER_HOUR;
  const unit = (n: number) => {
    const h = Math.max(1, Math.floor(n));
    return h >= HOURS_PER_DAY ? `${Math.floor(h / HOURS_PER_DAY)} ngày` : `${h} giờ`;
  };
  if (hours < 0) return { state: 'QUA_HAN', text: `Quá hạn ${unit(-hours)}` };
  if (hours < HOURS_PER_DAY) return { state: 'DUOI_24H', text: `Còn ${unit(hours)}` };
  return { state: 'CON_HAN', text: `Còn ${unit(hours)}` };
}

/** Thứ tự nhãn quan trọng ở cột «Nhãn» (anh Trường 04/12): Quá hạn, Sắp quá hạn, BTVN treo, rồi còn lại theo thứ tự máy chủ. */
const LABEL_PRIORITY = ['QUA_HAN', 'SAP_QUA_HAN', 'BTVN_TREO'];

/** Xếp nhãn theo độ quan trọng (ổn định: cùng bậc giữ thứ tự máy chủ), tách `max` nhãn hiện và phần còn lại gộp «+N khác». */
export function splitLabels<T extends { code: string }>(
  labels: T[],
  max: number,
): { shown: T[]; rest: T[] } {
  const rank = (l: T) => {
    const i = LABEL_PRIORITY.indexOf(l.code);
    return i === -1 ? LABEL_PRIORITY.length : i;
  };
  const sorted = labels
    .map((l, i) => ({ l, i }))
    .sort((a, b) => rank(a.l) - rank(b.l) || a.i - b.i)
    .map((x) => x.l);
  return { shown: sorted.slice(0, max), rest: sorted.slice(max) };
}

/**
 * Số đếm đầu bảng Lịch dạy «1–n / n»: tổng là số buổi khớp SAU mọi bộ lọc (Ngày học, góc nhìn, Filters, ô tìm kể cả tên học sinh),
 * bằng số chân bảng. Không dùng tổng máy chủ: máy chủ tải cả buổi Huỷ cho Kanban và chưa biết từ khoá, nên lệch (Tester 00:49 29/12).
 */
export function listPager(shown: number): { from: number; to: number; total: number } {
  return { from: shown === 0 ? 0 : 1, to: shown, total: shown };
}
