/**
 * Số dòng sẽ có trong file xuất: hàm xuất cắt theo tham số export_max_rows (mig 902), nên hộp xác nhận phải nói số đã cắt
 * (Tester 19:08 22/12, #1656). Chưa đọc được tham số thì nói tổng khớp bộ lọc.
 */
export function exportCount(
  matched: number,
  max: number | null,
): { rows: number; capped: boolean } {
  return max !== null && matched > max
    ? { rows: max, capped: true }
    : { rows: matched, capped: false };
}
