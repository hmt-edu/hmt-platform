import { describe, expect, it } from 'vitest';
import { weekNote, weekTiles, type WeekSummary } from './weekSummary';

const none = { done: 0, on_time: 0, late: 0, unstamped: 0, rate: null };
const week: WeekSummary = {
  week_start: '2026-11-30',
  week_end: '2026-12-06',
  sessions: { done: 1, total: 15 },
  hours: { done: 1.5, total: 22.5 },
  on_time: { this_week: none, last_week: { ...none, done: 4, on_time: 3, late: 1, rate: 75 } },
};

describe('khối Tuần này', () => {
  it('ba ô số và dòng so tuần trước đúng khung', () => {
    expect(weekTiles(week).map((t) => t.value)).toEqual(['1/15', '1,5/22,5', '—']);
    expect(weekNote(week)).toBe(
      'Chưa có buổi Hoàn thành tuần này. Tuần trước: 3/4 buổi đúng hạn (75%).',
    );
  });

  it('tuần này có buổi Hoàn thành thì hiện tỉ số; tuần trước trống thì không có dòng phụ', () => {
    const w: WeekSummary = {
      ...week,
      on_time: { this_week: { ...none, done: 2, on_time: 2, rate: 100 }, last_week: none },
    };
    expect(weekTiles(w)[2]?.value).toBe('2/2');
    expect(weekNote(w)).toBe('');
  });
});
