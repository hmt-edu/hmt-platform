// QT-14 Ngày nghỉ lễ: logic thuần (đổi ngày ↔ chuỗi yyyy-mm-dd theo giờ địa phương, nhãn phạm vi). Luật R-LOP-12, R-LOP-09; quyền do hàm DB kiểm.
export type Holiday = {
  id: string;
  holiday_date: string;
  name: string;
  branch_id: string | null;
  is_active: boolean;
  /** Các ngày thêm cùng một lần (mig 1054, save_holiday_range); rỗng = thêm lẻ. */
  batch_id: string | null;
};

/** Một dòng trên màn: một lần thêm (chung batch_id) hoặc một ngày thêm lẻ (Soi UX 2, SOI2_CH06_danh_sach: «06/02/2027–12/02/2027»). */
export type HolidayGroup = {
  key: string;
  /** Có thì Ngừng/Dùng lại, xem buổi theo cả lần thêm; rỗng thì theo một dòng (single). */
  batchId: string | null;
  single: Holiday | null;
  from: string;
  to: string;
  name: string;
  /** Rỗng = mọi cơ sở. */
  branchIds: string[];
  isActive: boolean;
};

/** Gộp dòng ngày nghỉ theo lần thêm, giữ thứ tự theo ngày đầu. Dòng lẻ (batch_id rỗng) mỗi dòng một nhóm. */
export function groupHolidays(rows: readonly Holiday[]): HolidayGroup[] {
  const map = new Map<string, Holiday[]>();
  for (const h of rows) {
    const key = h.batch_id ?? h.id;
    map.set(key, [...(map.get(key) ?? []), h]);
  }
  return [...map.entries()]
    .map(([key, list]) => {
      const dates = list.map((h) => h.holiday_date).sort();
      const first = list[0] as Holiday;
      const branchIds = [...new Set(list.flatMap((h) => (h.branch_id ? [h.branch_id] : [])))];
      return {
        key,
        batchId: list.length > 1 ? (first.batch_id ?? null) : null,
        single: list.length > 1 ? null : first,
        from: dates[0] ?? first.holiday_date,
        to: dates[dates.length - 1] ?? first.holiday_date,
        name: first.name,
        branchIds: list.some((h) => h.branch_id === null) ? [] : branchIds,
        isActive: list.some((h) => h.is_active),
      };
    })
    .sort((a, b) => a.from.localeCompare(b.from) || a.name.localeCompare(b.name, 'vi'));
}

/** Một dòng của list_holidays (mig 1062): lần thêm đã gộp ở máy chủ. */
export type HolidayListRow = {
  key: string;
  batch_id: string | null;
  single_id: string | null;
  from: string;
  to: string;
  name: string;
  branch_ids: string[];
  is_active: boolean;
  days: number;
};
export type HolidayPage = { total: number; rows: HolidayListRow[] };

/** Đổi dòng máy chủ thành nhóm của màn; dòng lẻ dựng lại bản ghi một ngày để Sửa, Ngừng như cũ. */
export function groupOfRow(r: HolidayListRow): HolidayGroup {
  return {
    key: r.key,
    batchId: r.batch_id,
    single: r.single_id
      ? {
          id: r.single_id,
          holiday_date: r.from,
          name: r.name,
          branch_id: r.branch_ids[0] ?? null,
          is_active: r.is_active,
          batch_id: null,
        }
      : null,
    from: r.from,
    to: r.to,
    name: r.name,
    branchIds: r.branch_ids,
    isActive: r.is_active,
  };
}

/** Nhãn ngày của một nhóm: một ngày, hoặc «từ–đến». */
export const groupDateLabel = (g: HolidayGroup, format: (iso: string) => string): string =>
  g.from === g.to ? format(g.from) : `${format(g.from)}–${format(g.to)}`;

/** Nhãn phạm vi của một nhóm: «Mọi cơ sở» hoặc các cơ sở, cách nhau dấu phẩy. */
export const groupScopeLabel = (g: HolidayGroup, branchCode: (id: string) => string): string =>
  g.branchIds.length === 0 ? 'Mọi cơ sở' : g.branchIds.map(branchCode).join(', ');

export type HolidaySession = {
  id: string;
  session_date: string;
  start_time: string;
  end_time: string;
  status_code: string;
  class_id: string;
  class_code: string;
  branch_code: string;
};
export type HolidaySessions = { total: number; rows: HolidaySession[] };

export const toIso = (d: Date): string =>
  `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; // allow-number: định dạng yyyy-mm-dd

export function fromIso(iso: string): Date {
  const [y, m, d] = iso.split('-').map(Number);
  return new Date(y ?? 0, (m ?? 1) - 1, d ?? 1);
}

/** Nhãn phạm vi: "Mọi cơ sở" khi branch_id rỗng, không thì mã cơ sở. */
export const scopeLabel = (h: Holiday, branchCode: (id: string) => string): string =>
  h.branch_id ? branchCode(h.branch_id) : 'Mọi cơ sở';

/** Ô chọn cơ sở (Soi UX Đào tạo dòng 98, UX-C02): viết «CS1 Nguyễn Chí Thanh» như ô cơ sở ở thanh trên, xếp theo mã (CS2 trước CS10). */
export const branchOptions = (
  branches: readonly { id: string; code: string; name: string }[],
): { value: string; label: string }[] =>
  [...branches]
    .sort((a, b) => a.code.localeCompare(b.code, 'vi', { numeric: true }))
    .map((b) => ({ value: b.id, label: `${b.code} ${b.name}` }));

/** Khoảng ngày của một năm dương lịch để lọc ở máy chủ. */
export const yearRange = (year: number): { from: string; to: string } => ({
  from: `${year}-01-01`,
  to: `${year}-12-31`,
});

export const SESSION_STATUS_LABEL: Record<string, string> = {
  NHAP: 'Nháp',
  DA_CHOT: 'Chốt lịch',
};
