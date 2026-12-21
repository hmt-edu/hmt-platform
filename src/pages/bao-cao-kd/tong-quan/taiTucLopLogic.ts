// Phần thuần của hai phần «Tái tục & quy mô», «Lớp» ở Tầng 1: ghép dòng by_branch của DB với cơ sở (tên, ô màu), đổi đơn vị,
// chọn cơ sở để viết câu kết luận. Không tính lại số nghiệp vụ: tỉ lệ, trạng thái, tiền đều do DB tính.
import { fN, fP } from '../charts/format';
import { monthShort } from '../reportNav';
import type { ReportBranch } from '../reportContext';
import type { MonthPoint, ScaleRow } from './taiTucLopData';

/** Phần trăm của DB (66.7) → tỉ lệ (0.667) cho bộ biểu đồ; null giữ null. */
export const ratio = (pct: number | null | undefined): number | null =>
  pct == null ? null : pct / 100; // allow-number: đổi phần trăm sang tỉ lệ

/** Phần trăm của DB (66.7) → tỉ lệ, cho số chắc chắn có (ngưỡng ở Cài đặt). */
export const toRatio = (pct: number): number => pct / 100; // allow-number: đổi phần trăm sang tỉ lệ

/** Chữ phần trăm từ số phần trăm của DB: 66.7 → «67%» (d chữ số lẻ). */
export const fPct = (pct: number, d = 0): string => fP(toRatio(pct), d);

/** Dòng của một cơ sở: cơ sở (theo thứ tự cố định của khung) kèm số DB của cơ sở đó. Cơ sở DB không trả thì bỏ. */
export type BranchRow<X> = { branch: ReportBranch; d: X };

export function byBranch<X extends { branch_id: string }>(
  rows: X[] | null | undefined,
  branches: ReportBranch[],
): BranchRow<X>[] {
  const map = new Map((rows ?? []).map((r) => [r.branch_id, r]));
  return branches.flatMap((b) => {
    const d = map.get(b.id);
    return d ? [{ branch: b, d }] : [];
  });
}

/** Cơ sở có số lớn nhất (dir 1) hoặc nhỏ nhất (dir -1); bỏ dòng không có số. Không có dòng nào thì null. */
export function pick<X>(
  rows: BranchRow<X>[],
  value: (d: X) => number | null | undefined,
  dir: 1 | -1,
): BranchRow<X> | null {
  let best: BranchRow<X> | null = null;
  let bestV = 0;
  for (const r of rows) {
    const v = value(r.d);
    if (v == null) continue;
    if (best == null || (dir === 1 ? v > bestV : v < bestV)) {
      best = r;
      bestV = v;
    }
  }
  return best;
}

/** Nhãn tháng ngắn của chuỗi 12 tháng («T12») từ ngày đầu tháng của DB. */
export const monthLabels = (series: MonthPoint[] | null | undefined): string[] =>
  (series ?? []).map((p) => monthShort(p.month.slice(0, 7))); // allow-number: cắt «yyyy-mm» từ ngày ISO

/** Nhãn tuần «dd/mm» từ ngày thứ Hai đầu tuần của DB. */
export const weekLabel = (isoDay: string): string => `${isoDay.slice(8, 10)}/${isoDay.slice(5, 7)}`;

/** Số tăng giảm ròng có dấu: «+12», «−3». */
export const signed = (n: number): string => `${n >= 0 ? '+' : '−'}${Math.abs(n)}`;

/** Câu kết luận của Quy mô lớp: nhóm đông học sinh nhất, nhóm lấp đầy thấp nhất (nếu có số). */
export function scaleTitle(rows: ScaleRow[]): string {
  const big = rows.reduce<ScaleRow | null>(
    (a, r) => (a == null || r.students > a.students ? r : a),
    null,
  );
  if (!big) return 'Chưa có lớp đang chạy';
  const lowFill = rows
    .filter((r) => r.fill_pct != null)
    .reduce<ScaleRow | null>(
      (a, r) => (a == null || (r.fill_pct ?? 0) < (a.fill_pct ?? 0) ? r : a),
      null,
    );
  const head = `${big.label} đông học sinh nhất (${fN(big.students)} lượt)`;
  return lowFill && lowFill !== big && lowFill.fill_pct != null
    ? `${head}; ${lowFill.label} lấp đầy thấp nhất (${fPct(lowFill.fill_pct)})`
    : head;
}

/** Bề rộng thanh số học sinh trong bảng Quy mô lớp (CSS «%»), tối thiểu 2% như bản mẫu. */
export const barWidth = (v: number, max: number): string =>
  `${Math.max(2, (v / Math.max(1, max)) * 100)}%`; // allow-number: phần trăm bề rộng, tối thiểu chép từ bản mẫu
