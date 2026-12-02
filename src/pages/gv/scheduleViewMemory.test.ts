import { describe, expect, it } from 'vitest';
import { initialScheduleState } from './scheduleListLogic';
import { parseRemembered, type RememberedView } from './scheduleViewMemory';

const view: RememberedView = {
  mode: 'ds',
  calendar: 'tuan',
  monday: '2026-11-30',
  month: '2026-11-01',
  list: initialScheduleState('no'),
  savedOn: '2026-12-02',
};

describe('nhớ kiểu xem Lịch dạy', () => {
  it('đọc lại đúng cái đã lưu', () => {
    expect(parseRemembered(JSON.stringify(view))).toEqual(view);
  });
  it('trống, hỏng hoặc sai dạng thì bỏ', () => {
    expect(parseRemembered(null)).toBeNull();
    expect(parseRemembered('không phải json')).toBeNull();
    expect(parseRemembered('{"mode":"la"}')).toBeNull();
    expect(parseRemembered(JSON.stringify({ ...view, mode: 'bang' }))).toBeNull();
    expect(parseRemembered(JSON.stringify({ ...view, monday: '30/11' }))).toBeNull();
    expect(parseRemembered(JSON.stringify({ ...view, list: { search: 1 } }))).toBeNull();
  });
  it('khoảng lịch có thể trống (chưa chọn)', () => {
    expect(parseRemembered(JSON.stringify({ ...view, calendar: null }))?.calendar).toBeNull();
  });
});
