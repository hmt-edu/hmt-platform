import { describe, expect, it } from 'vitest';
import { FIT_MIN_PX, fitHeight } from './fitViewport';

describe('Bảng cao vừa màn (khung 1: không hai thanh cuộn dọc)', () => {
  it('trừ đúng phần trên và dưới bảng', () => {
    expect(fitHeight(800, 260, 90)).toBe(450);
  });
  it('màn quá thấp thì giữ mức thấp nhất, để trang cuộn', () => {
    expect(fitHeight(500, 400, 120)).toBe(FIT_MIN_PX);
  });
});
