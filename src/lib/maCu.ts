// Mã cũ (legacy_ref) hiện trên giao diện: CHỈ phần mã, bỏ phần cá nhân (Soi UX 22/12, Chat 12:48).
// Mã cũ từ Sheet nhiều loại chứa dữ liệu cá nhân: phụ huynh, cơ hội, lead là SĐT; học sinh là «SĐT|họ tên|ngày sinh»;
// lớp riêng là «LR-SĐT|họ tên|ngày sinh-môn»; ghi danh ghép mã học sinh và mã lớp. Chỉ mã lớp chung (ví dụ 8H2), mã gói... là mã thật.
// KHÔNG đổi giá trị trong DB (là khoá nạp lại); ô tìm kiếm vẫn tìm được theo mã cũ ở máy chủ, chỉ không hiện ra.

/** Mã cũ là mã thật: một từ ngắn, không khoảng trắng, không «|», không dãy số dài (SĐT), không ngày. */
const MA_AN_TOAN = /^[A-Za-z0-9._/-]{1,24}$/;
const DAY_SO_DAI = /[0-9]{8,}/; // allow-number: từ 8 chữ số liền là SĐT hoặc ngày sinh viết liền
const NGAY = /[0-9]{4}-[0-9]{2}-[0-9]{2}/;

/** Phần hiện được của mã cũ; null khi không có phần nào hiện được (không hiện gì). */
export function maCuHienThi(ref: string | null | undefined): string | null {
  const v = (ref ?? '').trim();
  if (v === '') return null;
  if (MA_AN_TOAN.test(v) && !DAY_SO_DAI.test(v) && !NGAY.test(v)) return v;
  // Lớp riêng: chỉ giữ tiền tố loại lớp «LR».
  const tienTo = /^([A-Za-z]{1,4})-/.exec(v)?.[1];
  return tienTo ? tienTo.toUpperCase() : null;
}

/** Mã cũ có phần cá nhân bị ẩn: ô sửa mã cũ khoá lại (không cho sửa nhầm khoá nạp lại bằng chữ đã ẩn). */
export function maCuBiAn(ref: string | null | undefined): boolean {
  const v = (ref ?? '').trim();
  return v !== '' && maCuHienThi(v) !== v;
}

/** Mã cũ cho dòng phụ ở danh sách: chỉ hiện mã thật; mã đã che chỉ còn tiền tố loại lớp («LR») thì không hiện (không mang thông tin). */
export function maCuDongPhu(ref: string | null | undefined): string | null {
  const shown = maCuHienThi(ref);
  if (shown === null || maCuBiAn(ref)) return null;
  return /^LR$/i.test(shown) ? null : shown;
}

/** Mã cũ theo vai (Chat 15:41 25/12): Quản trị thấy đầy đủ để đối chiếu Sheet; vai khác giữ che như maCuHienThi (R-GV-13). */
export function maCuTheoVai(ref: string | null | undefined, laQuanTri: boolean): string | null {
  if (!laQuanTri) return maCuHienThi(ref);
  const v = (ref ?? '').trim();
  return v === '' ? null : v;
}
