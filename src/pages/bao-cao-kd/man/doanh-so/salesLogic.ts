// Phép tính thuần của màn «Doanh số, HS mới»: nhãn nhóm, hàng biểu đồ, câu kết luận. Số lấy nguyên từ DB (mig 1076).
import { fN, fP, fTr, toTrieu } from '../../charts/format';
import type { SaleDimKey, SaleDimRow, SalesBreakdown } from './salesData';

/** Chiều của thẻ «Doanh số theo …». Nguồn chỉ tính đơn tuyển mới (bản mẫu). */
export type RevDim = 'nguon' | 'nv' | 'khoi' | 'loai';
/** Chiều của thẻ «Học sinh mới theo …». */
export type HsDim = 'nguon' | 'nv' | 'khoi';

export const REV_DIMS: readonly (readonly [RevDim, string])[] = [
  ['nguon', 'Nguồn'],
  ['nv', 'Nhân viên'],
  ['khoi', 'Khối'],
  ['loai', 'Loại đơn'],
];
export const HS_DIMS: readonly (readonly [HsDim, string])[] = [
  ['nguon', 'Nguồn'],
  ['nv', 'Nhân viên'],
  ['khoi', 'Khối'],
];

const DB_DIM: Record<Exclude<RevDim, 'loai'>, SaleDimKey> = {
  nguon: 'source',
  nv: 'staff',
  khoi: 'grade',
};

/** Tên loại đơn (mã DB của chiều kind). */
const KIND_NAME: Record<string, string> = {
  MOI: 'Tuyển mới',
  TAI_TUC: 'Tái tục',
  TAI_TUC_NGOAI: 'Tái tục ngoài phiếu',
};

/** Tên hiện của một nhóm: nhóm trống ghi «Chưa ghi …» theo chiều. */
export function groupName(dim: SaleDimKey, r: Pick<SaleDimRow, 'key' | 'name' | 'unset'>): string {
  if (r.unset) {
    if (dim === 'source') return 'Chưa ghi nguồn';
    if (dim === 'staff') return 'Chưa ghi nhân viên';
    if (dim === 'grade') return 'Chưa ghi khối';
    return 'Chưa ghi';
  }
  if (dim === 'kind') return KIND_NAME[r.key ?? ''] ?? r.key ?? '';
  return r.name ?? r.key ?? '';
}

/** Một hàng biểu đồ thanh: tên, phần Mới, phần Tái tục (đồng). */
export type PairRow = { name: string; a: number; b: number; unset: boolean };

/** Hàng của thẻ doanh số theo chiều đang chọn; bỏ nhóm 0 đồng. Loại đơn: mỗi loại một hàng một phần. */
export function revRows(d: SalesBreakdown, dim: RevDim): PairRow[] {
  if (dim === 'loai') {
    return d.dims.kind
      .map((r) => ({
        name: groupName('kind', r),
        a: r.new + r.renew + r.renew_out,
        b: 0,
        unset: r.unset,
      }))
      .filter((r) => r.a !== 0);
  }
  const key = DB_DIM[dim];
  return d.dims[key]
    .map((r) => ({
      name: groupName(key, r),
      a: r.new,
      // Luật bản mẫu: theo nguồn chỉ tính đơn tuyển mới.
      b: dim === 'nguon' ? 0 : r.renew + r.renew_out,
      unset: r.unset,
    }))
    .filter((r) => r.a !== 0 || r.b !== 0);
}

/** Hàng của thẻ HS mới theo chiều đang chọn; bỏ nhóm 0 em. */
export function hsRows(
  d: SalesBreakdown,
  dim: HsDim,
): { name: string; v: number; unset: boolean }[] {
  const key = DB_DIM[dim];
  return d.dims[key]
    .map((r) => ({ name: groupName(key, r), v: r.hs, unset: r.unset }))
    .filter((r) => r.v !== 0);
}

/** Nhóm lớn nhất có tên (bỏ «Chưa ghi»), theo hàm điểm. */
function topNamed<T extends { unset: boolean }>(rows: T[], score: (r: T) => number): T | null {
  let best: T | null = null;
  for (const r of rows) if (!r.unset && (best == null || score(r) > score(best))) best = r;
  return best;
}

/** Câu kết luận thẻ doanh số theo chiều. */
export function revTitle(d: SalesBreakdown, dim: RevDim): string {
  const t = d.totals;
  const all = t.new + t.renew + t.renew_out;
  if (dim === 'loai') {
    return all > 0
      ? `Tái tục chiếm ${fP((t.renew + t.renew_out) / all)} doanh số kỳ này`
      : 'Chưa có doanh số trong kỳ';
  }
  const rows = revRows(d, dim);
  const top = topNamed(rows, (r) => r.a + r.b);
  if (top == null)
    return (
      'Chưa có doanh số có ghi ' + (dim === 'nguon' ? 'nguồn' : dim === 'nv' ? 'nhân viên' : 'khối')
    );
  if (dim === 'nguon')
    return t.new > 0
      ? `${top.name} mang về ${fP(top.a / t.new)} doanh số tuyển mới`
      : `${top.name} dẫn đầu`;
  if (dim === 'nv') {
    const topNew = topNamed(rows, (r) => r.a);
    const topRenew = topNamed(rows, (r) => r.b);
    return topNew === top && topRenew === top
      ? `${top.name} dẫn đầu cả tuyển mới lẫn tái tục`
      : `${top.name} dẫn đầu tổng doanh số`;
  }
  return `${top.name} đóng góp nhiều nhất`;
}

/** Câu kết luận thẻ HS mới theo chiều. */
export function hsTitle(d: SalesBreakdown, dim: HsDim): string {
  const rows = hsRows(d, dim);
  const top = topNamed(rows, (r) => r.v);
  if (top == null)
    return d.totals.hs > 0 ? 'Học sinh mới chưa ghi đủ thông tin' : 'Chưa có học sinh mới trong kỳ';
  if (dim === 'nguon') return `${top.name} ra ${fN(top.v)} trên ${fN(d.totals.hs)} học sinh mới`;
  if (dim === 'nv') return `${top.name} tuyển ${fN(top.v)} em, nhiều nhất`;
  return `${top.name} tuyển được nhiều nhất`;
}

/** Đường doanh số tuyển mới theo nguồn: các nguồn có tên, theo tổng giảm dần, kèm «Chưa ghi nguồn» nếu có (triệu đồng). */
export function sourceSeries(
  d: SalesBreakdown,
  maxLines: number,
): { name: string; values: number[] }[] {
  const names = new Map<string | null, string>();
  for (const r of d.dims.source) names.set(r.key, groupName('source', r));
  const total = new Map<string | null, number>();
  for (const m of d.source_months)
    for (const it of m.items) total.set(it.key, (total.get(it.key) ?? 0) + it.value);
  const keys = [...total.entries()]
    .filter(([, v]) => v !== 0)
    .sort((x, y) => (x[0] == null ? 1 : y[0] == null ? -1 : y[1] - x[1]))
    .slice(0, maxLines)
    .map(([k]) => k);
  return keys.map((k) => ({
    name: names.get(k) ?? (k == null ? 'Chưa ghi nguồn' : k),
    values: d.source_months.map((m) => toTrieu(m.items.find((it) => it.key === k)?.value ?? 0)),
  }));
}

/** Câu kết luận đường theo nguồn: nguồn giảm mạnh nhất từ đỉnh tới tháng cuối, không có thì nguồn lớn nhất tháng cuối. */
export function trendTitle(series: { name: string; values: number[] }[], labels: string[]): string {
  let drop: { name: string; from: number; to: number; months: number; gap: number } | null = null;
  for (const s of series) {
    if (s.name.startsWith('Chưa ghi')) continue;
    const last = s.values.length - 1;
    let peak = 0;
    for (let i = 1; i <= last; i++) if ((s.values[i] ?? 0) > (s.values[peak] ?? 0)) peak = i;
    const gap = (s.values[peak] ?? 0) - (s.values[last] ?? 0);
    if (peak < last && gap > 0 && (drop == null || gap > drop.gap)) {
      drop = {
        name: s.name,
        from: s.values[peak] ?? 0,
        to: s.values[last] ?? 0,
        months: last - peak,
        gap,
      };
    }
  }
  if (drop)
    return `${drop.name} giảm từ ${fTr(drop.from)} xuống ${fTr(drop.to)} trong ${drop.months} tháng`;
  const lastIdx = labels.length - 1;
  const top = series
    .filter((s) => !s.name.startsWith('Chưa ghi'))
    .sort((a, b) => (b.values[lastIdx] ?? 0) - (a.values[lastIdx] ?? 0))[0];
  return top
    ? `${top.name} mang về nhiều nhất ${labels[lastIdx] ?? ''}`
    : 'Chưa có doanh số tuyển mới';
}

/** Một hàng bảng «Nguồn nào ra tiền». */
export type SourceRow = {
  name: string;
  opps: number;
  hs: number;
  rate: number | null;
  perHs: number | null;
  unset: boolean;
};

/** Bảng nguồn: cơ hội và số chốt (nhóm cơ hội tạo trong kỳ), HS mới và DS mới (đơn trong kỳ), theo cơ hội giảm dần. */
export function sourceTable(d: SalesBreakdown): SourceRow[] {
  const keys = new Set<string | null>([
    ...d.source_close.map((s) => s.key),
    ...d.dims.source.map((s) => s.key),
  ]);
  return [...keys]
    .map((k) => {
      const c = d.source_close.find((s) => s.key === k);
      const r = d.dims.source.find((s) => s.key === k);
      const unset = k == null;
      return {
        name: r ? groupName('source', r) : c ? groupName('source', c) : '',
        opps: c?.opps ?? 0,
        hs: r?.hs ?? 0,
        rate: c && c.opps > 0 ? c.closed / c.opps : null,
        perHs: r && r.hs > 0 ? r.new / r.hs : null,
        unset,
      };
    })
    .filter((r) => r.opps > 0 || r.hs > 0)
    .sort((a, b) => Number(a.unset) - Number(b.unset) || b.opps - a.opps || b.hs - a.hs);
}

/** Câu kết luận bảng nguồn: nguồn nhiều cơ hội nhất so với nguồn chốt tốt nhất. */
export function sourceTitle(rows: SourceRow[]): string {
  const named = rows.filter((r) => !r.unset && r.rate != null);
  if (named.length < 2) return 'Cần thêm cơ hội để so tỉ lệ chốt giữa các nguồn'; // allow-number: so được từ hai nguồn
  const most = named.reduce((a, b) => (b.opps > a.opps ? b : a));
  const best = named.reduce((a, b) => ((b.rate ?? 0) > (a.rate ?? 0) ? b : a));
  const worst = named.reduce((a, b) => ((b.rate ?? 0) < (a.rate ?? 0) ? b : a));
  if (most === worst) return `${most.name} nhiều cơ hội nhất nhưng tỉ lệ chốt thấp nhất`;
  return `${best.name} chốt tốt nhất, ${fP(best.rate ?? 0)} cơ hội thành học sinh`;
}
