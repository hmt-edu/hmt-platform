// Bóng mép cột ghim phải chỉ hiện khi bảng còn phần khuất bên phải (Tester dòng 31: Tái tục ở 1633px, cột Xử lý đè đuôi nhãn Giai đoạn).
import { describe, expect, it } from 'vitest';
import { hasHiddenEnd } from './scrollEnd';

describe('bảng còn phần khuất bên phải', () => {
  it('bảng rộng hơn khung, chưa cuộn: còn khuất', () => {
    expect(hasHiddenEnd(0, 1100, 1170)).toBe(true);
  });
  it('đã cuộn hết: không còn khuất (kể cả lệch 1px do làm tròn)', () => {
    expect(hasHiddenEnd(70, 1100, 1170)).toBe(false);
    expect(hasHiddenEnd(69.5, 1100, 1170)).toBe(false);
  });
  it('bảng vừa khung: không còn khuất', () => {
    expect(hasHiddenEnd(0, 1100, 1100)).toBe(false);
  });
});
