import { describe, expect, it } from 'vitest';
import { classSessionRange, sessionTitle } from './classSessionsLogic';

describe('khối Buổi học của Chi tiết lớp', () => {
  it('tên buổi kèm thứ và ngày', () => {
    expect(sessionTitle({ session_no: 20, session_date: '2026-11-30' })).toBe('Buổi 20 · T2 30/11');
    expect(sessionTitle({ session_no: null, session_date: '2026-12-06' })).toBe('Buổi · CN 06/12');
  });
  it('khoảng tải bao quanh hôm nay', () => {
    const r = classSessionRange('2026-11-30');
    expect(r.from < '2026-11-30').toBe(true);
    expect(r.to > '2026-11-30').toBe(true);
  });
});
