// Soi UX CSKH dòng 7: Hạn phản hồi quá hạn báo đỏ; đã phản hồi, đã huỷ, đã đóng thì không báo.
import { describe, expect, it } from 'vitest';
import { dueDistance, dueSpan, responseDue } from './ticketDue';

const now = new Date('2026-12-23T15:00:00Z');
const base = {
  first_response_at: null,
  response_due_at: '2026-12-22T15:26:00Z',
  status_code: 'MOI',
};

describe('responseDue', () => {
  it('chưa phản hồi, đã qua hạn: Quá hạn', () => {
    expect(responseDue(base, now)).toEqual({ kind: 'overdue', at: base.response_due_at });
  });
  it('chưa tới hạn: chỉ ghi hạn', () => {
    expect(responseDue({ ...base, response_due_at: '2026-12-24T15:00:00Z' }, now).kind).toBe('due');
  });
  it('đã phản hồi: ghi lúc phản hồi, không báo quá hạn', () => {
    expect(responseDue({ ...base, first_response_at: '2026-12-22T10:00:00Z' }, now).kind).toBe(
      'done',
    );
  });
  it('ticket đã huỷ hoặc đã đóng: không báo quá hạn', () => {
    expect(responseDue({ ...base, status_code: 'DA_HUY' }, now).kind).toBe('due');
    expect(responseDue({ ...base, status_code: 'DA_DONG' }, now).kind).toBe('due');
  });
});

describe('dueDistance: Hạn xử lý đọc nhanh còn, quá bao lâu (Soi UX CSKH dòng 46)', () => {
  const now = new Date('2026-12-23T16:00:00Z'); // 23:00 giờ Việt Nam
  it('còn hạn: đếm giờ, dưới một giờ đếm phút, từ hai ngày đếm ngày', () => {
    expect(dueDistance('2026-12-24T07:57:00Z', now)).toBe('còn 15 giờ');
    expect(dueDistance('2026-12-23T16:40:00Z', now)).toBe('còn 40 phút');
    expect(dueDistance('2026-12-26T16:00:00Z', now)).toBe('còn 3 ngày');
  });
  it('quá hạn: «quá N giờ»', () => {
    expect(dueDistance('2026-12-23T13:00:00Z', now)).toBe('quá 3 giờ');
    expect(dueSpan('2026-12-23T13:00:00Z', now)).toBe('3 giờ');
  });
});
