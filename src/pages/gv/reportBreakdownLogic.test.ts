import { describe, expect, it } from 'vitest';
import { asBreakdown, sharePct } from './reportBreakdownLogic';

describe('GV16 giờ dạy theo loại', () => {
  it('tỷ lệ làm tròn số nguyên, tổng 0 thì không có tỷ lệ', () => {
    expect(sharePct(36, 48)).toBe(75);
    expect(sharePct(4, 48)).toBe(8);
    expect(sharePct(0, 0)).toBeNull();
  });
  it('chỉ nhận câu trả lời đủ khoá', () => {
    expect(asBreakdown(null)).toBeUndefined();
    expect(asBreakdown({ total_hours: 1 })).toBeUndefined();
    const ok = {
      total_hours: 0,
      sessions: 0,
      by_session_group: [],
      by_class_kind: [],
      by_class: [],
    };
    expect(asBreakdown(ok)).toEqual(ok);
  });
});
