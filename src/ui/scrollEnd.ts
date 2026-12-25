// Bảng cuộn ngang còn phần khuất bên phải chưa (Tester dòng 31, Chat 11:52 25/12).
// Cột ghim phải dính mép nên đè lên đuôi cột đứng trước khi chưa cuộn hết; lúc đó cột ghim có bóng mép để thấy là còn chữ bên dưới.
// Lệch 1px do làm tròn số lẻ của trình duyệt không tính là còn khuất.
export function hasHiddenEnd(
  scrollLeft: number,
  clientWidth: number,
  scrollWidth: number,
): boolean {
  return scrollLeft + clientWidth < scrollWidth - 1;
}
