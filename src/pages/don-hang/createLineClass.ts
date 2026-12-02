// Tạo đơn hàng: chọn lớp và ngày vào lớp NGAY trên dòng đơn (anh 22:42 30/11 và 11:11 02/12), không phải chờ Lưu rồi mới chọn.
// Hàm thuần ghép lựa chọn thành dữ liệu gửi máy chủ: từ cơ hội (p_lines, mig 778) và từ báo giá (p_line_classes, mig 787). Luật kiểm ở máy chủ (R-GD-06, R-GD-08).
import { formatDate } from '../../lib/format';

/** Lớp và ngày vào lớp đã chọn cho một dòng; ngày không tự đổi theo lịch lớp (anh 00:42). */
export type LinePick = { classId: string; classCode: string; date: string };

/** Chữ ở ô «Ngày vào lớp» (anh 11:15 02/12: hai cột riêng «Lớp» và «Ngày vào lớp»). */
export function pickDateLabel(pick: LinePick): string {
  return formatDate(pick.date);
}

/** Dữ liệu `p_line_classes` của đơn từ báo giá: chỉ các dòng còn giữ trong đơn và đã chọn lớp; không có thì null (hàm 3 tham số cũ chạy như trước). */
export function quotationLineClasses(
  picks: Record<number, LinePick | undefined>,
  keptLineNos: number[],
): { line_no: number; class_id: string; enrol_start_date: string }[] | null {
  const out = keptLineNos.flatMap((lineNo) => {
    const p = picks[lineNo];
    return p ? [{ line_no: lineNo, class_id: p.classId, enrol_start_date: p.date }] : [];
  });
  return out.length > 0 ? out : null;
}
