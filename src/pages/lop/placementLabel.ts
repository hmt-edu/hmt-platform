// Một nhãn chung cho tình trạng dòng xếp lớp (Soi UX Đào tạo dòng 152, Chat chốt 21:16 23/12), dùng ở LOP-09 Học sinh của lớp,
// tab Học sinh của LOP-02 và bảng dòng xếp lớp của GD-02: «Đã xếp lớp» khi chưa tới ngày vào lớp, «Đang học» khi đã vào,
// «Đã rời lớp» khi dòng đã đóng. Bỏ chữ «Còn trong lớp». Chỉ là chữ hiển thị theo ngày; luật xếp lớp ở máy chủ.
// Soi UX Đào tạo dòng 159: «Đang học» theo luật R-GD-05 (spec 04): ghi danh chỉ Đang học từ buổi Hoàn thành đầu tiên. Ghi danh còn
// «Đã xếp lớp» (đã tới ngày vào nhưng chưa có buổi Hoàn thành) thì dòng xếp lớp cũng ghi «Đã xếp lớp», để LOP-09 khớp dải tình trạng GD-02.

export const PLACEMENT_LEFT = 'Đã rời lớp';
export const PLACEMENT_WAITING = 'Đã xếp lớp';
export const PLACEMENT_STUDYING = 'Đang học';

/** Ngày hôm nay theo giờ Việt Nam (yyyy-mm-dd), để so với ngày vào lớp. */
export function vnTodayIso(now: Date = new Date()): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' }).format(now);
}

/** Nhãn của một dòng xếp lớp theo ngày vào, ngày rời và tình trạng ghi danh (mã DB, ví dụ DA_XEP_LOP). */
export function placementLabel(
  row: { start_date: string; end_date: string | null },
  enrollmentStatus: string,
  today: string = vnTodayIso(),
): string {
  if (row.end_date) return PLACEMENT_LEFT;
  if (row.start_date > today) return PLACEMENT_WAITING;
  // Luật R-GD-05: chưa có buổi Hoàn thành thì ghi danh còn Đã xếp lớp, dòng xếp lớp ghi cùng chữ.
  return enrollmentStatus === 'DA_XEP_LOP' ? PLACEMENT_WAITING : PLACEMENT_STUDYING;
}
