import { describe, expect, it } from 'vitest';
import { scoreTicks, scoredRows, spreadLabels, type ReviewTrendRow } from './reviewChartLogic';

const row = (id: string, a: number | null, b: number | null = null): ReviewTrendRow => ({
  session_id: id,
  session_no: 1,
  session_date: '2026-11-30',
  THAI_DO: a,
  TIEP_THU: b,
  VAN_DUNG: null,
});

describe('biểu đồ điểm nhận xét cả lớp', () => {
  it('bỏ buổi chưa có điểm nào', () => {
    expect(scoredRows([row('a', null), row('b', null, 4)]).map((r) => r.session_id)).toEqual(['b']);
  });
  it('trục bao trọn điểm, chừa một vạch dưới, không xuống dưới 0', () => {
    expect(scoreTicks([row('a', 3.2, 4.1)])).toEqual([2.5, 3, 3.5, 4, 4.5]);
    expect(scoreTicks([row('a', 0.2)])).toEqual([0, 0.5]);
    expect(scoreTicks([row('a', null)])).toEqual([]);
  });
  it('nhãn trùng chỗ được đẩy cách nhau', () => {
    expect(spreadLabels([{ y: 50 }, { y: 10 }, { y: 51 }], 14).map((l) => l.y)).toEqual([
      10, 50, 64,
    ]);
  });
});
