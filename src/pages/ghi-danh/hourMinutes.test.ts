import { describe, expect, it } from 'vitest';
import { hourMinutesTitle, hourText } from './hourMinutes';

describe('Soi UX Đào tạo dòng 41: giờ lẻ rê chuột thấy phút', () => {
  it('1,66 giờ (100 phút) có chú thích phút', () => {
    expect(hourMinutesTitle(1.66)).toBe('1,66 giờ = 100 phút');
  });
  it('giờ tròn hoặc nửa giờ không cần chú thích', () => {
    expect(hourMinutesTitle(25.5)).toBeUndefined();
    expect(hourMinutesTitle(14)).toBeUndefined();
    expect(hourMinutesTitle(0)).toBeUndefined();
  });
  it('số giờ đúng như hồ sơ ghi danh (tối đa hai chữ số lẻ), kèm chữ «giờ» (Tester 12:05 28/12)', () => {
    expect(hourText(9.09)).toBe('9,09 giờ');
    expect(hourText(1.66)).toBe('1,66 giờ');
    expect(hourText(38.34)).toBe('38,34 giờ');
    expect(hourText(25.5)).toBe('25,5 giờ');
    expect(hourText(20)).toBe('20 giờ');
  });
});
