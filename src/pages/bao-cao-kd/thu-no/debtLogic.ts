// Chữ và phép tính nhỏ của màn Thu nợ (BC-1), hàm thuần, có kiểm thử. Số tiền tính ở DB (app.report_debt, mig 1077).
import { fMoney } from '../charts/format';
import { DEBT_BANDS, type DebtBand, type DebtReport, type DebtStaff } from './useDebtReport';

/** Nhãn bốn nhóm tuổi nợ theo hai mốc ngày của tham số (debt_aging_band_1_days, debt_aging_band_2_days). */
export function bandLabels(b1: number, b2: number): Record<DebtBand, string> {
  return {
    CHUA_DEN_HAN: 'Chưa đến hạn',
    MOC_1: `1–${b1} ngày`,
    MOC_2: `${b1 + 1}–${b2} ngày`,
    TREN_MOC_2: `Trên ${b2} ngày`,
  };
}

/** Số còn nợ của một nhóm tuổi nợ. */
export function bandOwed(r: DebtReport, band: DebtBand): number {
  return r.aging.find((a) => a.band === band)?.owed ?? 0;
}

/** Thẻ «Nợ theo số ngày quá hạn»: câu kết luận theo nhóm lâu nhất. */
export function agingTitle(r: DebtReport): string {
  const top = bandOwed(r, 'TREN_MOC_2');
  if (top > 0) return `${fMoney(top)} đã quá hạn trên ${r.meta.band_2_days} ngày, cần gọi trước`;
  if (r.totals.overdue > 0)
    return `${fMoney(r.totals.overdue)} đã quá hạn, chưa khoản nào trên ${r.meta.band_2_days} ngày`;
  return 'Chưa có khoản nào quá hạn';
}

/** Phần nợ một nhân viên giữ theo từng nhóm, theo thứ tự DEBT_BANDS. */
export function staffParts(s: DebtStaff): number[] {
  return DEBT_BANDS.map((b) => s.bands[b] ?? 0);
}

/** Thẻ «Nợ theo nhân viên phụ trách»: nhân viên giữ nhiều nợ nhóm lâu nhất. */
export function staffTitle(r: DebtReport, nameOf: (s: DebtStaff) => string): string {
  const total = bandOwed(r, 'TREN_MOC_2');
  const top = [...r.by_staff].sort(
    (a, b) => (b.bands.TREN_MOC_2 ?? 0) - (a.bands.TREN_MOC_2 ?? 0),
  )[0];
  if (!top || total <= 0 || !(top.bands.TREN_MOC_2 ?? 0)) {
    const most = [...r.by_staff].sort((a, b) => b.owed - a.owed)[0];
    return most ? `${nameOf(most)} giữ nhiều nợ nhất: ${fMoney(most.owed)}` : 'Chưa có nợ';
  }
  return `${nameOf(top)} giữ ${fMoney(top.bands.TREN_MOC_2 ?? 0)} trong ${fMoney(total)} nợ trên ${r.meta.band_2_days} ngày`;
}

/** Tên nhân viên phụ trách; đơn không ghi người tạo thì «Chưa rõ người phụ trách». */
export const staffName = (s: { staff_name: string | null }): string =>
  s.staff_name ?? 'Chưa rõ người phụ trách';

/** Nhãn tháng ngắn của biểu đồ (T7, T8…). */
export const monthShort = (iso: string): string => `T${Number(iso.slice(5, 7))}`;

/**
 * Thẻ «Nợ thu được»: tháng cuối chuỗi thu bao nhiêu; nếu cao hơn liền mấy tháng trước (từ 3 tháng trở lên tính cả tháng
 * này) thì nói «cao nhất k tháng», như bản mẫu.
 */
export function collectedTitle(months: { month: string; amount: number }[]): string {
  const last = months[months.length - 1];
  if (!last) return 'Chưa có dữ liệu';
  let k = 1;
  for (let i = months.length - 2; i >= 0; i -= 1) {
    if ((months[i]?.amount ?? 0) >= last.amount) break;
    k += 1;
  }
  const head = `Tháng ${Number(last.month.slice(5, 7))} thu ${fMoney(last.amount)}`;
  return last.amount > 0 && k >= MIN_STREAK ? `${head}, cao nhất ${k} tháng` : head;
}
/** Từ mấy tháng liền mới nói «cao nhất k tháng». */
const MIN_STREAK = 3; // allow-number: câu kể chuyện của bản mẫu, không phải số nghiệp vụ

/** Mức tô số ngày quá hạn trong bảng khoản cần gọi: quá mốc 2 đỏ, quá mốc 1 vàng. */
export function overdueTone(days: number, b1: number, b2: number): 'b' | 'w' | '' {
  if (days > b2) return 'b';
  if (days > b1) return 'w';
  return '';
}

/** Khối của học sinh: «Lớp 9»; chưa tính được thì trống. */
export const gradeText = (g: number | null): string => (g == null ? '—' : `Lớp ${g}`);
