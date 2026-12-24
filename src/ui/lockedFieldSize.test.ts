// Soi UX Tuyển sinh dòng 68: ô Sub-stage khoá ở chi tiết lead không cắt chữ.
import { describe, expect, it } from 'vitest';
import { lockedFieldSize } from './lockedFieldSize';

describe('lockedFieldSize', () => {
  it('đủ chỗ cho cả câu dài cộng biểu tượng khoá', () => {
    const text = 'C4D Tạo cơ hội thành công';
    expect(lockedFieldSize(text)).toBeGreaterThan([...text].length);
  });
  it('chuỗi rỗng vẫn là số dương', () => {
    expect(lockedFieldSize('')).toBeGreaterThan(0);
  });
});
