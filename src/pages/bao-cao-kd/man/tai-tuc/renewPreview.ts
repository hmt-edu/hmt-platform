// Màn «Tái tục, xem trước T+2» (bản mẫu 24/12 anh duyệt): kiểu dữ liệu của app.report_renew_preview (mig 1088) và hàm thuần
// chọn câu kết luận, dựng bảng. Màn không tính lại số nghiệp vụ: tỉ lệ (value, %) do DB tính; ở đây chỉ chọn, cộng dòng hiện.
import { fN, fP } from '../../charts/format';

export type RenewPoint = {
  month: string;
  chot: number;
  due: number;
  value: number | null;
  future: boolean;
};
export type RenewStaffMonth = { month: string; due: number; chot: number; value: number | null };
export type RenewStaffRow = {
  owner_id: string | null;
  name: string | null;
  no_ticket: boolean;
  months: RenewStaffMonth[];
};
export type RenewPreview = {
  tier?: 'T1' | 'T2';
  branch_id: string | null;
  to: string;
  series: RenewPoint[];
  staff: RenewStaffRow[];
  threshold_pct: number | null;
};

/** Phần trăm DB (0..100) → tỉ lệ 0..1 cho bộ định dạng biểu đồ. */
export const pct01 = (v: number | null): number | null => (v == null ? null : v / 100); // allow-number: đổi % sang tỉ lệ

/** Tên tháng ngắn kiểu bản mẫu: «T1», tháng của năm khác năm kỳ thì «T1/27». */
export function monthTag(month: string, toYear: string): string {
  const m = `T${Number(month.slice(5, 7))}`;
  return month.slice(0, 4) === toYear ? m : `${m}/${month.slice(2, 4)}`;
}

/** Hai tháng tới (cột gạch chéo). */
export const futurePoints = (d: RenewPreview): RenewPoint[] => d.series.filter((p) => p.future);

/** Câu kết luận của biểu đồ: tháng tới đã chốt sớm bao nhiêu trên bao nhiêu, còn bao nhiêu em cần gọi. */
export function chartTitle(d: RenewPreview): string | null {
  const next = futurePoints(d)[0];
  if (!next || next.due === 0) return null;
  const rate = pct01(next.value);
  return `Tháng ${Number(next.month.slice(5, 7))} đã chốt sớm ${fN(next.chot)} trên ${fN(next.due)} em${
    rate == null ? '' : ` (${fP(rate)})`
  }, còn ${fN(next.due - next.chot)} em cần gọi`;
}

/** Ô của một người trong một tháng tới (không có phiếu tháng đó thì 0). */
export function staffCell(r: RenewStaffRow, month: string): RenewStaffMonth {
  return r.months.find((m) => m.month === month) ?? { month, due: 0, chot: 0, value: null };
}

/** Câu kết luận của bảng: người có tỉ lệ chốt sớm thấp nhất trên tổng hai tháng tới (bỏ dòng em chưa có phiếu). */
export function staffTitle(d: RenewPreview): string | null {
  const months = futurePoints(d).map((p) => p.month);
  let worst: { name: string; chot: number; due: number } | null = null;
  for (const r of d.staff) {
    if (r.no_ticket || !r.name) continue;
    const due = months.reduce((n, m) => n + staffCell(r, m).due, 0);
    const chot = months.reduce((n, m) => n + staffCell(r, m).chot, 0);
    if (due === 0) continue;
    if (!worst || chot / due < worst.chot / worst.due) worst = { name: r.name, chot, due };
  }
  return worst
    ? `${worst.name} mới chốt sớm ${fN(worst.chot)} trên ${fN(worst.due)} em của hai tháng tới`
    : null;
}
