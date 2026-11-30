import { describe, expect, it } from 'vitest';
import { EMPTY_SESSION_STATE, buildSessionFilters, withPendingFilter } from './sessionLogic';

describe('BUOI-01 lọc theo nhãn', () => {
  it('gộp lọc nhanh và lọc nâng cao thành filters.labels, bỏ mã lạ', () => {
    const filters = buildSessionFilters(
      {
        ...EMPTY_SESSION_STATE,
        quick: { labels: ['QUA_HAN', 'LA'] },
        conditions: [{ id: '1', field: 'labels', op: 'in', value: ['TRE_HAN', 'QUA_HAN'] }],
      },
      [],
    );
    expect(filters.labels).toEqual(['QUA_HAN', 'TRE_HAN']);
  });
  it('không chọn nhãn thì không gửi khoá; vào «Chưa hoàn tất» thì bỏ tick nhãn', () => {
    expect(buildSessionFilters(EMPTY_SESSION_STATE, [])).not.toHaveProperty('labels');
    expect(
      withPendingFilter({ ...EMPTY_SESSION_STATE, quick: { labels: ['QUA_HAN'] } }).quick.labels,
    ).toEqual([]);
  });
});
