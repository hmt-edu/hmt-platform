// CH-10 Mục tiêu tháng (canvas «HMT Mục tiêu tháng» MT01, MT02): hàm thuần cho bảng nhập mục tiêu.
// Số liệu (danh sách nhân viên, mục tiêu, tháng trước đã đạt) do DB trả (rpc get_sales_targets, mig 916);
// ở đây chỉ dựng bản nháp, cộng tổng để hiện ngay khi gõ, và gom các ô đã đổi để gửi app.save_sales_targets.

export const TARGET_KINDS = ['HS_MOI', 'DS_MOI', 'DS_TAI_TUC'] as const;
export type TargetKind = (typeof TARGET_KINDS)[number];

export type TargetValues = Partial<Record<TargetKind, number>>;

export type SalesTargetRow = {
  user_id: string;
  name: string;
  role_name: string | null;
  /** Mục tiêu tháng đang xem; null = chưa đặt ô nào. */
  targets: TargetValues | null;
  /** Mục tiêu tháng trước (để «Chép từ tháng trước»). */
  prev_targets: TargetValues | null;
  /** Tháng trước đã đạt (chỉ tham khảo). */
  achieved: { hs_moi: number; ds_moi: number; ds_tai_tuc: number };
};

export type SalesTargetData = {
  month: string;
  prev_month: string;
  has_targets: boolean;
  prev_has_targets: boolean;
  last_saved_at: string | null;
  last_saved_by: string | null;
  rows: SalesTargetRow[];
};

export type SalesTargetHistoryRow = {
  id: number;
  at: string;
  actor_name: string | null;
  target_month: string;
  staff_name: string | null;
  kind: TargetKind;
  old_value: string | null;
  new_value: string | null;
};

/** Ô đang nhập: null = để trống (tính là 0). */
export type Draft = Record<string, Record<TargetKind, number | null>>;

/** Ngày đầu tháng 'YYYY-MM-01' của một ngày 'YYYY-MM-DD'. */
export function monthStart(dateKey: string): string {
  return `${dateKey.slice(0, 7)}-01`;
}

/** Cộng (trừ) số tháng: '2026-12-01' + 1 = '2027-01-01'. */
export function addMonths(month: string, delta: number): string {
  const y = Number(month.slice(0, 4));
  const m = Number(month.slice(5, 7)) - 1 + delta;
  const year = y + Math.floor(m / 12);
  const mm = ((m % 12) + 12) % 12;
  return `${String(year).padStart(4, '0')}-${String(mm + 1).padStart(2, '0')}-01`;
}

/** '2027-01-01' → '01/2027'. */
export function monthLabel(month: string): string {
  return `${month.slice(5, 7)}/${month.slice(0, 4)}`;
}

/** Tháng đã kết thúc (so với hôm nay giờ Việt Nam 'YYYY-MM-DD'): sửa sẽ đổi % đạt trên báo cáo. */
export function monthEnded(month: string, todayKey: string): boolean {
  return month < monthStart(todayKey);
}

function fromValues(values: TargetValues | null): Record<TargetKind, number | null> {
  return {
    HS_MOI: values?.HS_MOI ?? null,
    DS_MOI: values?.DS_MOI ?? null,
    DS_TAI_TUC: values?.DS_TAI_TUC ?? null,
  };
}

/** Bản nháp từ mục tiêu đã lưu của tháng đang xem. */
export function draftFromSaved(rows: SalesTargetRow[]): Draft {
  return Object.fromEntries(rows.map((r) => [r.user_id, fromValues(r.targets)]));
}

/** «Chép từ tháng trước»: điền số tháng trước vào mọi dòng (người không có số tháng trước để trống). */
export function draftFromPrevious(rows: SalesTargetRow[]): Draft {
  return Object.fromEntries(rows.map((r) => [r.user_id, fromValues(r.prev_targets)]));
}

/** «Nhập từ đầu»: bảng trống. */
export function emptyDraft(rows: SalesTargetRow[]): Draft {
  return Object.fromEntries(rows.map((r) => [r.user_id, fromValues(null)]));
}

/** Ô đã đổi so với số đã lưu (ô trống và 0 coi như nhau, chưa đặt cũng là 0). */
function cellChanged(row: SalesTargetRow, draft: Draft, kind: TargetKind): boolean {
  const now = draft[row.user_id]?.[kind] ?? 0;
  const saved = row.targets?.[kind] ?? 0;
  return (
    now !== saved || (row.targets?.[kind] === undefined && draft[row.user_id]?.[kind] !== null)
  );
}

/** Dòng có ô đã đổi (tô nền nhạt). */
export function rowChanged(row: SalesTargetRow, draft: Draft): boolean {
  return TARGET_KINDS.some((k) => cellChanged(row, draft, k));
}

/** Các ô gửi app.save_sales_targets: chỉ ô đã đổi; ô trống gửi '' (DB tính là 0). */
export function savePayload(
  rows: SalesTargetRow[],
  draft: Draft,
): { user_id: string; kind: TargetKind; value: string }[] {
  return rows.flatMap((r) =>
    TARGET_KINDS.filter((k) => cellChanged(r, draft, k)).map((k) => {
      const v = draft[r.user_id]?.[k] ?? null;
      return { user_id: r.user_id, kind: k, value: v === null ? '' : String(v) };
    }),
  );
}

/** Tổng cơ sở tự cộng từ bản nháp (ô trống = 0). */
export function draftTotals(draft: Draft): Record<TargetKind, number> {
  const total: Record<TargetKind, number> = { HS_MOI: 0, DS_MOI: 0, DS_TAI_TUC: 0 };
  for (const cells of Object.values(draft)) {
    for (const k of TARGET_KINDS) total[k] += cells[k] ?? 0;
  }
  return total;
}

/** Tổng tháng trước đã đạt của cả cơ sở. */
export function achievedTotals(rows: SalesTargetRow[]): SalesTargetRow['achieved'] {
  return rows.reduce(
    (t, r) => ({
      hs_moi: t.hs_moi + r.achieved.hs_moi,
      ds_moi: t.ds_moi + r.achieved.ds_moi,
      ds_tai_tuc: t.ds_tai_tuc + r.achieved.ds_tai_tuc,
    }),
    { hs_moi: 0, ds_moi: 0, ds_tai_tuc: 0 },
  );
}

/** Đọc số học sinh người dùng gõ: chỉ chữ số; rỗng thì null. */
export function parseCount(text: string): number | null {
  const digits = text.replace(/\D/g, '');
  return digits === '' ? null : Number(digits);
}

export const KIND_LABEL: Record<TargetKind, string> = {
  HS_MOI: 'HS mới',
  DS_MOI: 'Doanh số mới',
  DS_TAI_TUC: 'Doanh số tái tục',
};
