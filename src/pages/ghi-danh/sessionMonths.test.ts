import { describe, expect, it } from 'vitest';
import { sessionMonths } from './sessionMonths';

describe('sessionMonths: lịch buổi sắp tới của lớp', () => {
  it('chỉ có tháng có buổi, đúng thứ tự', () => {
    const m = sessionMonths(['2027-01-04', '2026-12-07', '2026-12-14']);
    expect(m.map((x) => x.label)).toEqual(['Tháng 12/2026', 'Tháng 1/2027']);
  });
  it('tuần bắt đầu thứ 2: 01/12/2026 là thứ 3 nên đứng ô thứ hai', () => {
    const [m] = sessionMonths(['2026-12-07']);
    expect(m?.weeks[0]?.slice(0, 2)).toEqual([null, '2026-12-01']);
    expect(m?.weeks.every((w) => w.length === 7)).toBe(true);
    expect(m?.weeks.flat().filter(Boolean)).toHaveLength(31);
  });
  it('không có buổi thì không có tháng', () => {
    expect(sessionMonths([])).toEqual([]);
  });
});
