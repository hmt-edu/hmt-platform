// Chữ của thanh dưới trang Chấm nhận xét (B-30-70): nút Lưu khoá phải nói lý do (D-30-70 mục 5). Không đổi luật lưu.

/** Câu cạnh nút Lưu: chưa lưu, chưa có thay đổi, hay chỉ xem. */
export function saveHint({ editable, dirty }: { editable: boolean; dirty: boolean }): string {
  if (!editable) return 'Chỉ xem: buổi đã Done hoặc chưa chốt danh sách';
  return dirty ? 'Chưa lưu' : 'Chưa có thay đổi để lưu';
}
