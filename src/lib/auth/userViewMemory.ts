// Bản nhớ giao diện theo người dùng, lưu trong sessionStorage của thẻ trình duyệt (ví dụ kiểu xem Lịch dạy cổng GV).
// Mọi khoá bắt đầu bằng tiền tố dưới đây để AuthProvider xoá hết khi đổi người đăng nhập hoặc đăng xuất: máy dùng chung không lộ
// kiểu xem, chữ tìm kiếm của người trước cho người sau.
export const USER_VIEW_PREFIX = 'hmt.view.';

export function clearUserViewMemory(): void {
  try {
    for (const key of Object.keys(window.sessionStorage)) {
      if (key.startsWith(USER_VIEW_PREFIX)) window.sessionStorage.removeItem(key);
    }
  } catch {
    // Trình duyệt chặn lưu trữ: không có gì để xoá.
  }
}
