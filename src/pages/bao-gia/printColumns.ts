/** Độ rộng cột bản in Đơn hàng, Báo giá (tổng 100%): cột chữ có chỗ để xuống dòng, cột số đủ rộng để canh phải thẳng hàng. */
// Soi UX BH-L1 (dòng 9, bản in BG-CS9-2612-0009): cột Giảm 9% không đủ chỗ cho «− 2.640.000» nên số tràn dính sang Thành tiền;
// cột Ưu đãi hẹp làm 4 chính sách xuống 9 dòng. Nới Giảm, Thành tiền, Ưu đãi; thu cột chữ (Học sinh, Gói xuống dòng được).
export const PRINT_COLUMNS = {
  no: 3,
  student: 11,
  package: 16,
  mode: 7,
  bought: 6,
  gifted: 6,
  price: 10,
  discount: 17,
  reduce: 12,
  total: 12,
} as const;
