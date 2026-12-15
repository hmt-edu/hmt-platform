import { describe, expect, it } from 'vitest';
import { DEFAULT_PASSWORD_UNSET, usableDefaultPassword } from './default-password.ts';

describe('mật khẩu mặc định (đọc từ tham số)', () => {
  it('còn chuỗi giữ chỗ thì chưa đặt: không cấp tài khoản', () => {
    expect(usableDefaultPassword(DEFAULT_PASSWORD_UNSET)).toBeNull();
  });
  it('rỗng, khoảng trắng, null, không phải chữ đều coi là chưa đặt', () => {
    expect(usableDefaultPassword('')).toBeNull();
    expect(usableDefaultPassword('   ')).toBeNull();
    expect(usableDefaultPassword(null)).toBeNull();
    expect(usableDefaultPassword(12345678)).toBeNull();
  });
  it('đã đặt thì trả đúng giá trị, không cắt xén', () => {
    expect(usableDefaultPassword('Mau#Thu2026')).toBe('Mau#Thu2026');
  });
});
