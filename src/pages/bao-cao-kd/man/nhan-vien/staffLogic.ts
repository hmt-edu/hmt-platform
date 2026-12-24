// Phép tính thuần của màn «So sánh nhân viên»: hàng tiến độ theo mục tiêu, tỉ lệ chốt sau test, câu kết luận.
import { fN, fP, fTr, statusOf, toTrieu, type Status } from '../../charts/format';
import type { StaffCompare, StaffCompareRow } from './staffData';

/** DB trả tỉ lệ theo %, fP nhận phân số. */
const PCT = 100; // allow-number: đơn vị phần trăm

/** Bốn mục tiêu của bản mẫu. */
export type KpiKey = 'hs' | 'ds' | 'tl' | 'tt';
export const KPIS: readonly (readonly [KpiKey, string])[] = [
  ['hs', 'HS mới'],
  ['ds', 'DS mới'],
  ['tl', 'Tỉ lệ tái tục'],
  ['tt', 'DS tái tục'],
];

/** Tên nhân viên; tài khoản không có tên thì «Chưa rõ người phụ trách» như màn Thu nợ (không hiện mã máy, Ra soát 13:17). */
export const staffName = (r: Pick<StaffCompareRow, 'name'>): string =>
  r.name ?? 'Chưa rõ người phụ trách';

/** Số đạt, mục tiêu, trạng thái và chữ của một mục tiêu cho một dòng. */
export function kpiOf(
  r: StaffCompareRow,
  k: KpiKey,
): { value: number | null; target: number | null; st: Status | null; val: string; tgt: string } {
  if (k === 'hs')
    return {
      value: r.hs,
      target: r.hs_target,
      st: statusOf(r.hs_status),
      val: fN(r.hs),
      tgt: r.hs_target == null ? '' : fN(r.hs_target),
    };
  if (k === 'ds')
    return {
      value: r.new,
      target: r.new_target,
      st: statusOf(r.new_status),
      val: fTr(toTrieu(r.new)),
      tgt: r.new_target == null ? '' : fTr(toTrieu(r.new_target)),
    };
  if (k === 'tt')
    return {
      value: r.renew,
      target: r.renew_target,
      st: statusOf(r.renew_status),
      val: fTr(toTrieu(r.renew)),
      tgt: r.renew_target == null ? '' : fTr(toTrieu(r.renew_target)),
    };
  return {
    value: r.rate,
    target: r.rate_target,
    st: statusOf(r.rate_status),
    val: r.rate == null ? '—' : fP(r.rate / PCT, 1),
    tgt: r.rate_target == null ? '' : fP(r.rate_target / PCT, 1),
  };
}

/** Hàng biểu đồ tiến độ: chỉ nhân viên đã có mục tiêu của chỉ số đang chọn, xếp theo % đạt giảm dần. */
export function progressRows(d: StaffCompare, k: KpiKey): { r: StaffCompareRow; v: number }[] {
  return d.staff
    .map((r) => {
      const x = kpiOf(r, k);
      return {
        r,
        v: x.value != null && x.target != null && x.target > 0 ? x.value / x.target : null,
      };
    })
    .filter((x): x is { r: StaffCompareRow; v: number } => x.v != null)
    .sort((a, b) => b.v - a.v);
}

/** Nhãn chỉ số đặt giữa câu: chữ viết tắt (HS mới, DS tái tục) giữ hoa, còn lại hạ chữ đầu (tỉ lệ tái tục). */
export const inSentence = (label: string): string =>
  /^\p{Lu}{2}/u.test(label) ? label : label.charAt(0).toLowerCase() + label.slice(1);

/** Câu kết luận thẻ tiến độ: người dẫn đầu và người cần kèm. */
export function progressTitle(rows: { r: StaffCompareRow; v: number }[], label: string): string {
  const first = rows[0];
  const last = rows.at(-1);
  if (first == null) return `Chưa có mục tiêu ${inSentence(label)} theo nhân viên`;
  if (last == null || rows.length < 2) return `${staffName(first.r)} đạt ${fP(first.v)} mục tiêu`; // allow-number: so được từ hai người
  return `${staffName(first.r)} dẫn đầu, ${staffName(last.r)} cần kèm về ${inSentence(label)}`;
}

/** Tỉ lệ chốt sau test của một dòng (HS mới sau test ÷ HS đã test); chưa ai test thì null. */
export const closeRate = (r: Pick<StaffCompareRow, 'tested' | 'closed'>): number | null =>
  r.tested > 0 ? r.closed / r.tested : null;

/** Câu kết luận thẻ tỉ lệ chốt sau test: người thấp nhất. */
export function closeTitle(d: StaffCompare): string {
  const rows = d.staff.filter((r) => closeRate(r) != null);
  if (rows.length === 0) return 'Chưa có học sinh test trong kỳ';
  const low = rows.reduce((a, b) => ((closeRate(b) ?? 0) < (closeRate(a) ?? 0) ? b : a));
  return rows.length < 2 // allow-number: so được từ hai người
    ? `${staffName(low)} chốt ${fP(closeRate(low) ?? 0)} sau test`
    : `${staffName(low)} chốt ${fP(closeRate(low) ?? 0)} sau test, thấp nhất`;
}
