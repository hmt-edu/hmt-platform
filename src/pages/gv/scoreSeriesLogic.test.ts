import { describe, expect, it } from 'vitest';
import { scoredSessions, toChartScale, type ScoreSeriesRow } from './scoreSeriesLogic';

const row = (hw: number | null, t: number | null): ScoreSeriesRow => ({
  session_id: 'x' + String(hw) + String(t),
  session_no: 1,
  session_date: '2026-12-01',
  type_code: null,
  homework_avg: hw,
  test_avg: t,
  test_max: 10,
});

describe('GV11 điểm BTVN và kiểm tra', () => {
  it('bỏ buổi không có điểm nào', () => {
    expect(scoredSessions([row(null, null), row(4, null), row(null, 8)])).toHaveLength(2);
  });
  it('đổi về thang 10 để vẽ, thiếu điểm hoặc thang sai thì null', () => {
    expect(toChartScale(4, 5)).toBe(8);
    expect(toChartScale(7, 10)).toBe(7);
    expect(toChartScale(null, 5)).toBeNull();
    expect(toChartScale(4, 0)).toBeNull();
    expect(toChartScale(4, null)).toBeNull();
  });
});
