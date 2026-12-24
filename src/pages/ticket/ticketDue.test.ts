// Soi UX CSKH dòng 7: Hạn phản hồi quá hạn báo đỏ; đã phản hồi, đã huỷ, đã đóng thì không báo.
import { describe, expect, it } from 'vitest';
import { responseDue } from './ticketDue';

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
