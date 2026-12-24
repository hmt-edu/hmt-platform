/**
 * Vị trí cuộn ngang của thanh tình trạng dài (ví dụ Lớp 5 bước ở 390px, Chat chốt 22:38 24/12).
 * Trước đây cuộn để bước đang chọn nằm giữa khung, nên bước đầu bên trái bị cắt giữa chữ («ı trình»).
 * Nay mép trái khung trùng mép một bước trọn: ưu tiên bước ngay trước (để thấy mình đi từ đâu tới);
 * nếu vậy bước đang chọn bị khuất bên phải thì lấy chính bước đang chọn làm mép trái. Thanh vừa khung thì không cuộn.
 */
export function stageScrollLeft(a: {
  /** Mép trái bước ngay trước bước đang chọn; null khi bước đang chọn là bước đầu. */
  prevLeft: number | null;
  currentLeft: number;
  currentWidth: number;
  viewWidth: number;
  scrollWidth: number;
}): number {
  if (a.scrollWidth <= a.viewWidth) return 0;
  const max = a.scrollWidth - a.viewWidth;
  const fitsWithPrev =
    a.prevLeft !== null && a.currentLeft + a.currentWidth - a.prevLeft <= a.viewWidth;
  const left = fitsWithPrev && a.prevLeft !== null ? a.prevLeft : a.currentLeft;
  return Math.max(0, Math.min(left, max));
}
