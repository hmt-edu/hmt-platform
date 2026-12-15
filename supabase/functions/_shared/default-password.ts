// Mật khẩu mặc định cho tài khoản mới và Đặt lại mật khẩu (anh Trường chốt 15/12/2026: không gửi email, dùng mật khẩu mặc định, bắt đổi lần đầu).
// Giá trị nằm ở tham số hệ thống `default_password` (chỉ Admin đọc; migration 879). Migration chỉ để chuỗi giữ chỗ vì repo công khai:
// còn chuỗi giữ chỗ nghĩa là Admin chưa đặt, KHÔNG được cấp tài khoản. Thuần TypeScript để Vitest kiểm được.

/** Chuỗi giữ chỗ migration 879 đặt cho tham số default_password. */
export const DEFAULT_PASSWORD_UNSET = '__CHUA_DAT__';

export const DEFAULT_PASSWORD_MISSING = {
  code: 'HMT_CHUA_DAT_MAT_KHAU_MAC_DINH',
  message: 'Chưa đặt mật khẩu mặc định. Vào Cài đặt tham số để đặt trước khi cấp tài khoản.',
} as const;

/** Trả mật khẩu mặc định dùng được, hoặc null nếu chưa đặt (rỗng, không phải chữ, hoặc còn chuỗi giữ chỗ). */
export function usableDefaultPassword(value: unknown): string | null {
  if (typeof value !== 'string' || value.trim() === '' || value === DEFAULT_PASSWORD_UNSET) return null;
  return value;
}
