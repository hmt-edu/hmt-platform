// Định dạng số và hình học dùng chung của bộ biểu đồ Báo cáo Kinh doanh, chép từ helper của bản mẫu
// (design/hmt-canvas-baocao/Dashboard-HMT-ban-mau.html). Tiền trong báo cáo hiện theo «triệu» (tr) và «tỷ».

/** Số có `d` chữ số thập phân, kiểu Việt Nam (1.234,5). */
export const fD = (v: number, d = 1): string =>
  v.toLocaleString('vi-VN', { minimumFractionDigits: d, maximumFractionDigits: d });

/** Số nguyên làm tròn, kiểu Việt Nam. */
export const fN = (v: number): string => Math.round(v).toLocaleString('vi-VN');

/** Tiền đang tính bằng triệu: «12,5 tr», từ 1.000 triệu trở lên «1,25 tỷ». */
export function fTr(v: number): string {
  if (Math.abs(v) >= 1000) return `${fD(v / 1000, 2)} tỷ`; // allow-number: đơn vị (triệu, tỷ, phần trăm)
  return `${fTrN(v)} tr`;
}

/** Số triệu không kèm đơn vị, một chữ số lẻ khi cần («4,5», «6»): nhãn cột khi chân biểu đồ đã ghi «Đơn vị: triệu đồng». */
export function fTrN(v: number): string {
  const r = Math.round(v * 10) / 10; // allow-number: làm tròn một chữ số lẻ
  return Number.isInteger(r) ? fN(r) : fD(r, 1);
}

/** Nhãn trục tiền (triệu): gọn hơn fTr. */
export function fTrAx(v: number): string {
  if (v === 0) return '0';
  if (v >= 1000) return `${fD(v / 1000, v % 1000 ? 1 : 0)} tỷ`; // allow-number: đơn vị (triệu, tỷ, phần trăm)
  // Vạch lẻ dưới 1 triệu (trục nhỏ, ví dụ 0,25 tr) giữ số lẻ, không làm tròn thành «1 tr» lặp lại (lỗi soi staging 22/12).
  return Number.isInteger(v)
    ? `${fN(v)} tr`
    : `${v.toLocaleString('vi-VN', { maximumFractionDigits: 2 })} tr`;
}

/** Đồng (bigint trong DB, số ở trình duyệt) sang triệu để dùng fTr, fTrAx. */
export const toTrieu = (dong: number): number => dong / 1_000_000; // allow-number: đơn vị (triệu, tỷ, phần trăm)

/** Tiền tính bằng đồng, hiện theo triệu/tỷ. */
export const fMoney = (dong: number): string => fTr(toTrieu(dong));

/** Tỉ lệ 0..1 thành phần trăm. */
export const fP = (v: number, d = 0): string => `${fD(v * 100, d)}%`; // allow-number: đơn vị (triệu, tỷ, phần trăm)

/** Pha màu với nền thẻ (CSS color-mix), như `mix` của bản mẫu. */
export const mix = (c: string, p: number, b = 'var(--surface)'): string =>
  `color-mix(in srgb, ${c} ${p}%, ${b})`;

/** Số ô màu cơ sở trong CSS (--cs1..--cs6). */
export const BRANCH_SLOTS = 6;

/**
 * Ô màu (1..6) của cơ sở, cố định theo số trong mã cơ sở (CS1 → 1, CS5 → 5): màu đi theo cơ sở, không theo thứ tự hiện
 * (Chat 17:27 21/12). Mã quá số ô thì quay vòng theo số mã; mã không có số thì dùng ô 1.
 */
export function branchSlot(code: string): number {
  const digits = /(\d+)\s*$/.exec(code)?.[1];
  const n = digits === undefined ? 0 : Number(digits);
  return n > 0 ? ((n - 1) % BRANCH_SLOTS) + 1 : 1;
}

/** Màu CSS của một ô cơ sở. */
export const csColor = (slot: number): string => `var(--cs${slot})`;

/** Mốc trục «đẹp» từ `min` tới quá `max` một chút, như `nice` của bản mẫu. */
export function nice(max: number, n = 4, min = 0): number[] {
  const raw = (max - min) / n;
  if (!(raw > 0) || !Number.isFinite(raw)) return [min, min + 1];
  const p = 10 ** Math.floor(Math.log10(raw));
  const s = [1, 2, 2.5, 5, 10].map((x) => x * p).find((x) => x >= raw - 1e-12) ?? 10 * p;
  const lo = Math.floor(min / s + 1e-9) * s;
  const out: number[] = [];
  for (let v = lo; v < max + s - 1e-9; v += s) out.push(+v.toFixed(10));
  const last = out[out.length - 1] ?? lo;
  if (last < max) out.push(+(last + s).toFixed(10));
  return out;
}

/** Vạch trục cho số đếm (phiếu, học sinh): bước ít nhất 1, không có vạch lẻ làm nhãn lặp «0, 1, 1». */
export function niceCount(max: number, n = 4): number[] {
  const tk = nice(max, n);
  if (tk.length < 2 || (tk[1] ?? 0) - (tk[0] ?? 0) >= 1) return tk;
  const top = Math.max(1, Math.ceil(max));
  return Array.from({ length: top + 1 }, (_, i) => i);
}

/** Thanh ngang bo hai góc phải. */
export function barH(x: number, y: number, w: number, h: number, r = 3): string {
  if (w <= 0.5) return '';
  const q = Math.min(r, w, h / 2);
  return `M${x},${y}h${w - q}a${q},${q} 0 0 1 ${q},${q}v${h - 2 * q}a${q},${q} 0 0 1 ${-q},${q}h${-(w - q)}z`;
}

/** Cột đứng bo hai góc trên. */
export function barV(x: number, y: number, w: number, h: number, r = 3): string {
  if (h <= 0.5) return '';
  const q = Math.min(r, h, w / 2);
  return `M${x},${y + h}v${-(h - q)}a${q},${q} 0 0 1 ${q},${-q}h${w - 2 * q}a${q},${q} 0 0 1 ${q},${q}v${h - q}z`;
}

export const sum = (a: readonly number[]): number => a.reduce((x, y) => x + y, 0);

/** Băm chuỗi ra số 0..1 cố định (rải điểm của biểu đồ dải lớp không nhảy mỗi lần vẽ). */
export function h01(str: string): number {
  let h = 2166136261; // allow-number: hằng số băm FNV-1a
  for (const c of str) {
    h ^= c.charCodeAt(0);
    h = Math.imul(h, 16777619); // allow-number: hằng số băm FNV-1a
  }
  return ((h >>> 0) % 100000) / 100000; // allow-number: hằng số băm FNV-1a
}

/** Trạng thái chấm của bản mẫu: g tốt, w chú ý, b xấu. */
export type Status = 'g' | 'w' | 'b';

/** Chữ của trạng thái (tooltip, đọc màn hình). */
export const STATUS_LABEL: Record<Status, string> = { g: 'tốt', w: 'chú ý', b: 'xấu' };

/** Trạng thái app.bckd_rate_status trả về (TOT/CHU_Y/XAU) sang ký hiệu của bản mẫu; chưa đủ mẫu thì null. */
export function statusOf(db: string | null | undefined): Status | null {
  if (db === 'TOT') return 'g';
  if (db === 'CHU_Y') return 'w';
  if (db === 'XAU') return 'b';
  return null;
}

/** Thay đổi so với kỳ so sánh: tương đối (rel, %) hoặc theo điểm phần trăm (pp). */
export type DeltaKind = 'rel' | 'pp';

export type Delta = { cls: Status | 'n'; text: string; arrow: '▲' | '▼' | '=' };

/**
 * Thay đổi so với kỳ trước, như `dp`/`darr` của bản mẫu: dưới 0,5% (rel) hoặc 0,05 điểm (pp) coi là bằng.
 * `up`: tăng là tốt. Không có số so sánh thì null.
 */
export function deltaOf(
  cur: number,
  prev: number | null | undefined,
  up = true,
  kind: DeltaKind = 'rel',
): Delta | null {
  if (prev == null || !Number.isFinite(prev) || (kind === 'rel' && !prev)) return null;
  const d = kind === 'rel' ? cur / prev - 1 : (cur - prev) * 100; // allow-number: đơn vị (triệu, tỷ, phần trăm)
  if (Math.abs(d) < (kind === 'rel' ? 0.005 : 0.05)) return { cls: 'n', text: '0', arrow: '=' };
  const cls: Status = d > 0 === up ? 'g' : 'b';
  const text = kind === 'rel' ? `${fD(Math.abs(d) * 100, 0)}%` : `${fD(Math.abs(d), 1)} điểm`; // allow-number: đơn vị phần trăm
  return { cls, text, arrow: d > 0 ? '▲' : '▼' };
}
