// Ô «Hết giờ dự kiến» của phiếu tái tục (soi UX CSKH vòng hai, mig 1042).
import { describe, expect, it } from 'vitest';
import { upsaleEndText } from './upsaleTypes';

const fmt = (d: string) => `ngày ${d}`;

describe('upsaleEndText', () => {
  it('có ngày thì hiện ngày', () => {
    expect(upsaleEndText(20, '2027-03-27', fmt)).toBe('ngày 2027-03-27');
  });
  it('còn 0 giờ, không có ngày: «Đã hết giờ» thay ô trống', () => {
    expect(upsaleEndText(0, null, fmt)).toBe('Đã hết giờ');
  });
  it('còn giờ mà chưa có lịch, hoặc chưa có giờ: để trống', () => {
    expect(upsaleEndText(10, null, fmt)).toBeNull();
    expect(upsaleEndText(null, null, fmt)).toBeNull();
  });
});
