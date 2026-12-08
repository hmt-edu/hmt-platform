// GV2-03 Lịch dạy, kiểu «Danh sách»: hàm thuần cho thứ tự dòng, nhóm theo trạng thái và ô tiến độ. Số và nhãn do máy chủ tính.
import type { ListState } from '../../list/types';
import type { MySession } from './todayLogic';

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
 * Hai Favorite mặc định của Lịch dạy (anh Trường duyệt 04/12): có sẵn cho mọi giáo viên, không cần lưu vào máy chủ.
 * «Quá hạn» = việc còn nợ có nhãn Quá hạn của máy chủ; «Sắp quá hạn» = việc còn nợ có hạn hoàn tất còn dưới 24 giờ (anh Trường 05/12,
 * thay «Việc còn nợ»); góc nhìn nằm trong `quick` như bộ lọc đã lưu (GV-203).
 */
export const DEFAULT_FAVORITES: { name: string; filters: Partial<ListState> }[] = [
  { name: 'Quá hạn', filters: { quick: { [SCOPE_QUICK_KEY]: ['no'], label: ['QUA_HAN'] } } },
  {
    name: 'Sắp quá hạn',
    filters: { quick: { [SCOPE_QUICK_KEY]: ['no'], deadline: ['DUOI_24H'] } },
  },
];

/** Trạng thái danh sách buổi ban đầu, mở sẵn một góc nhìn. */
export function initialScheduleState(scope: ListScope): ListState {
  return {
    search: '',
    quick: scope === 'tuan' ? {} : { [SCOPE_QUICK_KEY]: [scope] },
    conditions: [],
    group: [],
    columns: [],
    dateField: 'session_date',
    datePreset: '',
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

/** Chip lọc Kanban theo nhãn máy chủ (Chat 16:57, Gói 2): chọn nhiều là HOẶC (R-CRM-07). Tên chip cố định, mã như app.session_labels. */
export const LABEL_CHIPS: { code: string; label: string }[] = [
  { code: 'QUA_HAN', label: 'Quá hạn' },
  { code: 'CON_THIEU', label: 'Còn thiếu' },
  { code: 'THIEU_NHAN_XET', label: 'Thiếu nhận xét' },
  { code: 'TRE_HAN', label: 'Trễ hạn' },
  { code: NOT_EXPORTED_LABEL, label: 'Chưa xuất báo cáo lớp' },
];

/** Buổi có ít nhất một nhãn đang chọn; chưa chọn nhãn nào thì giữ nguyên. */
export function withLabels<T extends Pick<MySession, 'labels'>>(rows: T[], codes: string[]): T[] {
  if (codes.length === 0) return rows;
  return rows.filter((s) => s.labels?.some((l) => codes.includes(l.code)));
}

const ORDER = ['QUA_HAN', 'CON_THIEU', 'DANG_DIEN_RA'];

/** Thứ bậc gấp: Quá hạn → Còn thiếu → Đang diễn ra → còn lại (ghi chú khung GV2-03_kanban). */
function urgency(s: Pick<MySession, 'labels'>): number {
  const found = ORDER.findIndex((code) => s.labels?.some((l) => l.code === code));
  return found === -1 ? ORDER.length : found;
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
    homework: p?.homework_state === 'CAN_CHAM' ? ratio(p.homework_done, p.homework_total) : null,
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

/** Cột rỗng gọn lại, cột có thẻ chia đều phần còn lại; cả bốn cột rỗng thì chia đều như cũ. */
export function columnWidths(columns: { rows: unknown[] }[]): string {
  if (columns.every((c) => c.rows.length === 0)) return `repeat(${columns.length}, minmax(0, 1fr))`;
  return columns
    .map((c) => (c.rows.length === 0 ? 'minmax(7rem, 10rem)' : 'minmax(0, 1fr)'))
    .join(' ');
}

/** Bỏ dấu và chữ hoa để tìm không phân biệt «Toán»/«toan». */
function foldText(value: string): string {
  return value.normalize('NFD').replace(/\p{M}/gu, '').replace(/đ/gi, 'd').toLowerCase();
}

/** Ô tìm ở Ngày/Tuần trên điện thoại: khớp khi chữ nằm trong môn, mã lớp (không phân biệt hoa thường và dấu); ô trống thì khớp hết. */
export function matchesSearch(text: string, query: string): boolean {
  const q = foldText(query.trim());
  return q === '' || foldText(text).includes(q);
}

const MS_PER_HOUR = 3_600_000; // allow-number: đổi đơn vị thời gian
const HOURS_PER_DAY = 24; // allow-number: đổi đơn vị thời gian

export type DeadlineState = 'QUA_HAN' | 'DUOI_24H' | 'CON_HAN';

/** Ba nhóm hạn hoàn tất để nhóm (Group By) và đọc nhanh: Quá hạn / Còn dưới 24 giờ / Còn hạn. */
export const DEADLINE_STATES: { code: DeadlineState; label: string }[] = [
  { code: 'QUA_HAN', label: 'Quá hạn' },
  { code: 'DUOI_24H', label: 'Còn dưới 24 giờ' },
  { code: 'CON_HAN', label: 'Còn hạn' },
];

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
