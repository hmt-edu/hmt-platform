// CH-10 Mục tiêu tháng (canvas «HMT Mục tiêu tháng» MT01, MT02): hàm thuần cho bảng nhập mục tiêu.
// Số liệu (danh sách nhân viên, mục tiêu, tháng trước đã đạt) do DB trả (rpc get_sales_targets, mig 916);
// ở đây chỉ dựng bản nháp, cộng tổng để hiện ngay khi gõ, và gom các ô đã đổi để gửi app.save_sales_targets.

// Mig 1075 (BC-3): thêm loại thứ tư Tỉ lệ tái tục; giá trị lưu PHẦN NGHÌN (85,5% = 855), giao diện đổi sang %.
export const TARGET_KINDS = ['HS_MOI', 'DS_MOI', 'TI_LE_TAI_TUC', 'DS_TAI_TUC'] as const;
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
  /** Tháng trước đã đạt (chỉ tham khảo). ti_le_tai_tuc: phần nghìn, null khi tháng trước không có phiếu đến lượt (mig 1075). */
  achieved: { hs_moi: number; ds_moi: number; ds_tai_tuc: number; ti_le_tai_tuc?: number | null };
  /** Mig 1075: phiếu tái tục đến lượt tháng này (trọng số) và tháng trước đã chốt / đến lượt. */
  renew?: { due: number; prev_chot: number; prev_due: number };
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
    TI_LE_TAI_TUC: values?.TI_LE_TAI_TUC ?? null,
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

/** Loại cộng được (số học sinh, tiền). Tỉ lệ tái tục không cộng. */
export type SumKind = Exclude<TargetKind, 'TI_LE_TAI_TUC'>;
const SUM_KINDS: SumKind[] = ['HS_MOI', 'DS_MOI', 'DS_TAI_TUC'];

/**
 * Tổng cơ sở từ bản nháp (ô trống = 0). Tỉ lệ tái tục KHÔNG cộng %: trung bình có trọng số theo số em đến lượt
 * của từng người (mig 1075, như app.bckd_renew_rate_target); người không có em đến lượt hay chưa đặt tỉ lệ không vào. null = chưa tính được.
 */
export function draftTotals(
  draft: Draft,
  rows: SalesTargetRow[],
): Record<SumKind, number> & { TI_LE_TAI_TUC: number | null } {
  const total = { HS_MOI: 0, DS_MOI: 0, DS_TAI_TUC: 0 };
  for (const cells of Object.values(draft)) {
    for (const k of SUM_KINDS) total[k] += cells[k] ?? 0;
  }
  let weighted = 0;
  let weight = 0;
  for (const r of rows) {
    const rate = draft[r.user_id]?.TI_LE_TAI_TUC ?? 0;
    const due = r.renew?.due ?? 0;
    if (rate > 0 && due > 0) {
      weighted += rate * due;
      weight += due;
    }
  }
  return { ...total, TI_LE_TAI_TUC: weight > 0 ? Math.round(weighted / weight) : null };
}

/** Tổng tháng trước đã đạt của cả cơ sở; tỉ lệ tái tục = tổng đã chốt ÷ tổng đến lượt (phần nghìn), null khi không có em đến lượt. */
export function achievedTotals(rows: SalesTargetRow[]): Required<SalesTargetRow['achieved']> {
  const t = rows.reduce(
    (a, r) => ({
      hs_moi: a.hs_moi + r.achieved.hs_moi,
      ds_moi: a.ds_moi + r.achieved.ds_moi,
      ds_tai_tuc: a.ds_tai_tuc + r.achieved.ds_tai_tuc,
      chot: a.chot + (r.renew?.prev_chot ?? 0),
      due: a.due + (r.renew?.prev_due ?? 0),
    }),
    { hs_moi: 0, ds_moi: 0, ds_tai_tuc: 0, chot: 0, due: 0 },
  );
  return {
    hs_moi: t.hs_moi,
    ds_moi: t.ds_moi,
    ds_tai_tuc: t.ds_tai_tuc,
    ti_le_tai_tuc: t.due > 0 ? Math.round((PER_MILLE * t.chot) / t.due) : null,
  };
}

/** Phần nghìn của 100%: tỉ lệ lưu số nguyên phần nghìn để có một chữ số lẻ (mig 1075). */
export const PER_MILLE = 1000; // allow-number: đơn vị lưu (phần nghìn) do mig 1075 chốt, không phải số nghiệp vụ

/** Kết quả đọc ô tỉ lệ: ok kèm phần nghìn (rỗng thì null), hoặc sai. */
export type RateParse = { ok: true; value: number | null } | { ok: false };

/** Chữ hợp lệ của ô tỉ lệ: số nguyên, có thể thêm một chữ số lẻ sau dấu phẩy hoặc chấm (rà soát 13:09, Chat 13:38). */
const RATE_TEXT = /^\d+([.,]\d)?$/;

/**
 * Đọc % người dùng gõ thành phần nghìn: «85,5» → 855. Rỗng → null (ô trống tính là 0 khi lưu).
 * Chữ không khớp mẫu (thừa chữ số lẻ, có chữ cái, «85,») hoặc quá 100% thì báo sai, không cắt bớt.
 */
export function parseRate(text: string): RateParse {
  const t = text.trim();
  if (t === '') return { ok: true, value: null };
  if (!RATE_TEXT.test(t)) return { ok: false };
  const [whole, tenth = '0'] = t.replace(',', '.').split('.');
  const value = Number(whole) * 10 + Number(tenth); // allow-number: một chữ số lẻ = phần nghìn
  return value > PER_MILLE ? { ok: false } : { ok: true, value };
}

/** Phần nghìn → chữ % kiểu Việt: 855 → «85,5», 800 → «80». */
export function formatRate(perMille: number): string {
  const whole = Math.trunc(perMille / 10);
  const tenth = perMille % 10;
  return tenth === 0 ? String(whole) : `${whole},${tenth}`;
}

/** Đọc số học sinh người dùng gõ: chỉ chữ số; rỗng thì null. */
export function parseCount(text: string): number | null {
  const digits = text.replace(/\D/g, '');
  return digits === '' ? null : Number(digits);
}

export const KIND_LABEL: Record<TargetKind, string> = {
  HS_MOI: 'HS mới',
  DS_MOI: 'Doanh số mới',
  TI_LE_TAI_TUC: 'Tỉ lệ tái tục',
  DS_TAI_TUC: 'Doanh số tái tục',
};
