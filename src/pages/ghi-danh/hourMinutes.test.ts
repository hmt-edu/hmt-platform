import { describe, expect, it } from 'vitest';
import { hourMinutesTitle } from './hourMinutes';

describe('Soi UX Đào tạo dòng 41: giờ lẻ rê chuột thấy phút', () => {
  it('1,66 giờ (100 phút) có chú thích phút', () => {
    expect(hourMinutesTitle(1.66)).toBe('1,66 giờ = 100 phút');
  });
  it('giờ tròn hoặc nửa giờ không cần chú thích', () => {
    expect(hourMinutesTitle(25.5)).toBeUndefined();
    expect(hourMinutesTitle(14)).toBeUndefined();
    expect(hourMinutesTitle(0)).toBeUndefined();
  });
});
