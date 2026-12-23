// Một nhãn chung cho tình trạng dòng xếp lớp (Soi UX Đào tạo dòng 152, Chat chốt 21:16 23/12), dùng ở LOP-09 Học sinh của lớp,
// tab Học sinh của LOP-02 và bảng dòng xếp lớp của GD-02: «Đã xếp lớp» khi chưa tới ngày vào lớp, «Đang học» khi đã vào,
// «Đã rời lớp» khi dòng đã đóng. Bỏ chữ «Còn trong lớp». Chỉ là chữ hiển thị theo ngày; luật xếp lớp ở máy chủ.

export const PLACEMENT_LEFT = 'Đã rời lớp';
export const PLACEMENT_WAITING = 'Đã xếp lớp';
export const PLACEMENT_STUDYING = 'Đang học';

/** Ngày hôm nay theo giờ Việt Nam (yyyy-mm-dd), để so với ngày vào lớp. */
export function vnTodayIso(now: Date = new Date()): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' }).format(now);
}

/** Nhãn của một dòng xếp lớp theo ngày vào và ngày rời. */
export function placementLabel(
  row: { start_date: string; end_date: string | null },
  today: string = vnTodayIso(),
): string {
  if (row.end_date) return PLACEMENT_LEFT;
  return row.start_date > today ? PLACEMENT_WAITING : PLACEMENT_STUDYING;
}
