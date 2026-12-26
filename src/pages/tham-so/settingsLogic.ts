// QT-09 Cài đặt tham số nghiệp vụ: logic thuần (nhóm, kiểm khoảng, hiển thị giá trị). Luật do hàm DB kiểm lần nữa (set_setting + trigger kiểm khoảng).
// Chỉ Admin. Tham số lấy từ bảng setting_def (khai báo + giá trị chung) và setting_branch (ghi đè theo cơ sở); khoảng, đơn vị, kiểu là dữ liệu, không viết cứng ở đây.
export type SettingDef = {
  key: string;
  name: string;
  description: string;
  value_type: 'INT' | 'NUMERIC' | 'BOOL' | 'TEXT';
  unit: string | null;
  min_value: number | null;
  max_value: number | null;
  value: string;
  allow_branch_override: boolean;
  module: string | null;
};

export type SettingOverride = {
  setting_key: string;
  branch_id: string;
  value: string;
  is_active: boolean;
};

/** Một dòng lịch sử đổi giá trị (khớp app.list_setting_history, migration 480). branch_code rỗng = giá trị chung. */
export type SettingHistoryRow = {
  id: number;
  at: string;
  setting_key: string;
  branch_code: string | null;
  action: 'I' | 'U';
  old_value: string | null;
  new_value: string | null;
  actor_name: string | null;
  /** Mig 974: ghi chú lý do của lần đổi. */
  note?: string | null;
};
export type SettingHistoryPage = { total: number; rows: SettingHistoryRow[] };

/** Giá trị trong lịch sử: kèm đơn vị khi biết tham số; thiếu giá trị (nhật ký không chép lúc tạo) hiện gạch. */
export function formatHistoryValue(def: SettingDef | undefined, stored: string | null): string {
  if (stored === null) return '—';
  return def ? formatSetting(def, stored) : stored;
}

/** Tên người sửa trong lịch sử; không có người (khai báo bằng migration) hiện "Hệ thống". */
export const historyActor = (name: string | null): string => name ?? 'Hệ thống';

/** Phạm vi của dòng lịch sử: "Chung" hoặc mã cơ sở. */
export const historyScope = (row: SettingHistoryRow): string => row.branch_code ?? 'Chung';

/** Tên nhóm theo `module` của tham số; tham số không có module vào nhóm "Chung". */
export const GROUP_LABEL: Record<string, string> = {
  BAN_HANG: 'Bán hàng',
  VAN_HANH_LOP: 'Vận hành lớp',
  CONG_GIAO_VIEN: 'Cổng giáo viên',
  SLA_GIAO_VIEN: 'SLA giáo viên',
  CSKH: 'CSKH',
  ADMIN: 'Đăng nhập, bảo mật',
  BAO_CAO: 'Báo cáo',
  // QT-L2 (soi UX 22/12): hai nhóm trước đây hiện mã kỹ thuật.
  AFTERSALE: 'Sau bán hàng',
  HOC_TAP: 'Học tập',
  CHUNG: 'Chung',
};
const GROUP_ORDER = [
  'BAN_HANG',
  'VAN_HANH_LOP',
  'CONG_GIAO_VIEN',
  'SLA_GIAO_VIEN',
  'CSKH',
  'ADMIN',
  'BAO_CAO',
  'AFTERSALE',
  'HOC_TAP',
  'CHUNG',
];

export const groupOf = (def: SettingDef): string => def.module ?? 'CHUNG';

export type SettingGroup = { code: string; label: string; items: SettingDef[] };

export function buildGroups(defs: SettingDef[], search: string): SettingGroup[] {
  const key = search.trim().toLocaleLowerCase('vi');
  const hit = (d: SettingDef) =>
    key === '' ||
    d.name.toLocaleLowerCase('vi').includes(key) ||
    d.key.includes(key) ||
    d.description.toLocaleLowerCase('vi').includes(key);
  const byGroup = new Map<string, SettingDef[]>();
  for (const d of defs.filter(hit)) {
    const g = groupOf(d);
    byGroup.set(g, [...(byGroup.get(g) ?? []), d]);
  }
  return [...byGroup.keys()]
    .sort((a, b) => GROUP_ORDER.indexOf(a) - GROUP_ORDER.indexOf(b))
    .map((code) => ({
      code,
      // Nhóm chưa có tên: «Khác», không hiện mã kỹ thuật.
      label: GROUP_LABEL[code] ?? 'Khác',
      items: (byGroup.get(code) ?? []).sort((a, b) => a.name.localeCompare(b.name, 'vi')),
    }));
}

/** Tham số lưu bằng phút nhưng màn Cài đặt hiện và nhập theo NGÀY (canvas QT-09, spec 06: tự đăng xuất giáo viên, trợ giảng, học sinh). */
const DAY_VIEW_KEYS = new Set(['teacher_idle_logout_minutes', 'student_idle_logout_minutes']);
const MINUTES_PER_DAY = 1440; // allow-number: đổi đơn vị phút ↔ ngày để hiển thị, không phải tham số nghiệp vụ

export const isDayView = (def: SettingDef) => DAY_VIEW_KEYS.has(def.key);

const trimNumber = (n: number) => String(Math.round(n * 100) / 100); // allow-number: làm tròn hiển thị 2 chữ số

/** Giá trị đưa vào ô nhập (theo ngày với tham số hiện theo ngày). */
export function toInputText(def: SettingDef, stored: string): string {
  if (isDayView(def)) return trimNumber(Number(stored) / MINUTES_PER_DAY);
  return stored;
}

/** Từ ô nhập về giá trị lưu (phút với tham số hiện theo ngày). Trả null khi không phải số. */
export function fromInputText(def: SettingDef, text: string): string | null {
  const t = text.trim();
  if (def.value_type === 'BOOL') return t === 'true' || t === 'false' ? t : null;
  if (def.value_type === 'TEXT') return t === '' ? null : t;
  if (t === '' || !/^-?\d+([.,]\d+)?$/.test(t)) return null;
  const n = Number(t.replace(',', '.'));
  const stored = isDayView(def) ? n * MINUTES_PER_DAY : n;
  if (def.value_type === 'INT' && !Number.isInteger(stored)) return null;
  return String(stored);
}

export function unitLabel(def: SettingDef): string {
  if (isDayView(def)) return 'ngày';
  return def.unit ?? '';
}

/**
 * Tham số nhập theo phút mà giá trị tròn ngày (1440 phút trở lên, chia hết cho 1440) thì chỉ khi HIỂN THỊ ghi theo ngày, cùng cách ghi với
 * tham số hiện theo ngày (Chat 17:32 26/12: «1.440 phút» thành «1 ngày»). Ô nhập vẫn theo phút. Trả số ngày, hoặc null khi không đổi.
 */
function minutesAsDays(def: SettingDef, stored: string): number | null {
  if (isDayView(def) || def.value_type !== 'INT' || def.unit !== 'phút') return null;
  const n = Number(stored);
  return Number.isInteger(n) && n >= MINUTES_PER_DAY && n % MINUTES_PER_DAY === 0
    ? n / MINUTES_PER_DAY
    : null;
}

/** Đơn vị đi kèm giá trị đang hiện (cột «Đơn vị», hộp xác nhận, lịch sử): «ngày» khi giá trị phút được ghi theo ngày. */
export function shownUnit(def: SettingDef, stored: string): string {
  return minutesAsDays(def, stored) === null ? unitLabel(def) : 'ngày';
}

/** Khoảng cho phép viết ra chữ kèm đơn vị ("1–90 ngày"); tham số hiện theo ngày: "5 phút–14 ngày" (spec 06). BOOL và TEXT không có khoảng. */
export function rangeLabel(def: SettingDef): string {
  if (def.value_type === 'BOOL' || def.value_type === 'TEXT') return '';
  if (def.min_value === null || def.max_value === null) return '';
  if (isDayView(def))
    return `${def.min_value} phút–${trimNumber(def.max_value / MINUTES_PER_DAY)} ngày`;
  const unit = unitLabel(def);
  return `${def.min_value}–${def.max_value}${unit ? ` ${unit}` : ''}`;
}

/** Giá trị không kèm đơn vị ("14", "Bật"): cột «Giá trị hiện tại» của bảng, đơn vị ở cột riêng (canvas QT-09). */
export function formatSettingValue(def: SettingDef, stored: string): string {
  if (def.value_type === 'BOOL') return stored === 'true' ? 'Bật' : 'Tắt';
  if (def.value_type === 'TEXT') return stored;
  const days = minutesAsDays(def, stored);
  const shown = days === null ? toInputText(def, stored) : String(days);
  const asNumber = Number(shown);
  return Number.isFinite(asNumber) ? asNumber.toLocaleString('vi-VN') : shown;
}

/** Câu hiển thị giá trị kèm đơn vị ("14 ngày", "Bật"): hộp xác nhận và chip ghi đè. */
export function formatSetting(def: SettingDef, stored: string): string {
  const text = formatSettingValue(def, stored);
  if (def.value_type === 'BOOL' || def.value_type === 'TEXT') return text;
  const unit = shownUnit(def, stored);
  return unit ? `${text} ${unit}` : text;
}

/** Lỗi nhập hiện ngay dưới ô (nút Lưu khoá). Rỗng khi hợp lệ. */
export function inputError(def: SettingDef, text: string): string | null {
  if (def.value_type === 'BOOL') return null;
  const stored = fromInputText(def, text);
  if (stored === null) {
    if (def.value_type === 'TEXT') return 'Nhập giá trị.';
    return def.value_type === 'INT' ? 'Nhập một số nguyên.' : 'Nhập một số.';
  }
  if (def.value_type === 'TEXT') return null;
  const n = Number(stored);
  if (
    (def.min_value !== null && n < def.min_value) ||
    (def.max_value !== null && n > def.max_value)
  ) {
    return `Giá trị phải trong khoảng ${rangeLabel(def)}.`;
  }
  return null;
}

/** QT-L2: mô tả tham số bỏ mã luật, mã màn nội bộ trong ngoặc («(AS-07)», «(R-GD-13, BUOI-08)»). */
export function plainDescription(text: string | null | undefined): string {
  return (text ?? '')
    .replace(/\s*\((?:[A-Z]+(?:-[A-Z0-9]+)+[a-z]?(?:\s*(?:,|và)\s*)?)+\)/g, '')
    .trim();
}

/**
 * QT-L3 (soi UX 22/12): hộp «Sửa giá trị chung» nói rõ phạm vi: giá trị chung áp cho mọi cơ sở chưa ghi đè.
 * Ví dụ «Áp cho 8 cơ sở. CS1, CS4 đang ghi đè nên giữ giá trị riêng.»
 */
export function generalScopeText(
  branches: { id: string; code: string }[],
  overrides: Pick<SettingOverride, 'branch_id' | 'is_active'>[],
): string {
  const over = new Set(overrides.filter((o) => o.is_active).map((o) => o.branch_id));
  const codes = branches.filter((b) => over.has(b.id)).map((b) => b.code);
  const applied = branches.length - codes.length;
  const head = `Áp cho ${applied} cơ sở.`;
  return codes.length === 0
    ? `${head} Chưa cơ sở nào ghi đè.`
    : `${head} ${codes.join(', ')} đang ghi đè nên giữ giá trị riêng.`;
}

/** QT-L3: ghi chú lý do khi đổi tham số, tối đa 500 ký tự (trùng ràng buộc ở máy chủ, mig 974). */
export const SETTING_NOTE_MAX = 500; // allow-number: độ dài tối đa ghi chú, trùng ràng buộc cột
export const settingNoteError = (note: string): string | null =>
  note.trim().length > SETTING_NOTE_MAX ? `Ghi chú tối đa ${SETTING_NOTE_MAX} ký tự.` : null;
