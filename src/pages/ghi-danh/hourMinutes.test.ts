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
  it('cả cột một kiểu số lẻ, kèm chữ «giờ» (HMT-14)', () => {
    expect(hourText(1.66)).toBe('1,7 giờ');
    expect(hourText(38.34)).toBe('38,3 giờ');
    expect(hourText(25.5)).toBe('25,5 giờ');
    expect(hourText(20)).toBe('20 giờ');
  });
});
