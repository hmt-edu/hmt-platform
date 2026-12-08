import { describe, expect, it } from 'vitest';
import { editActions, pendingCount } from './editRequestLogic';
import type { SessionEditRequest } from './useSessionData';

const req = (over: Partial<SessionEditRequest>): SessionEditRequest => ({
  ticket_id: 't1',
  ticket_code: 'TK-1',
  student_id: 's1',
  target: 'DIEM_DANH',
  status_code: 'CHO_DUYET',
  decision_note: null,
  created_at: '2026-11-30T03:00:00Z',
  ...over,
});
const manager = { canApprove: true, isAdmin: false };
const admin = { canApprove: true, isAdmin: true };
const viewer = { canApprove: false, isAdmin: false };

describe('nút yêu cầu sửa sau Hoàn thành (C-30-15, R-GV-23, R-GIO-07)', () => {
  it('điểm danh: Quản lý cơ sở sửa thẳng hoặc từ chối, không có Duyệt', () => {
    expect(editActions(req({}), manager)).toEqual({ correct: true, approve: false, reject: true });
  });
  it('nhận xét: Quản lý cơ sở chưa duyệt được (tạm chỉ Admin)', () => {
    expect(editActions(req({ target: 'NHAN_XET' }), manager)).toEqual({
      correct: false,
      approve: false,
      reject: false,
    });
  });
  it('nhận xét: Admin duyệt hoặc từ chối', () => {
    expect(editActions(req({ target: 'NHAN_XET' }), admin)).toEqual({
      correct: false,
      approve: true,
      reject: true,
    });
  });
  it('không có Điểm danh · Duyệt thì chỉ xem', () => {
    expect(editActions(req({}), viewer)).toEqual({ correct: false, approve: false, reject: false });
  });
  it('yêu cầu đã xử lý thì không còn nút', () => {
    for (const status_code of ['DA_DUYET', 'TU_CHOI', 'DA_SUA', 'DA_DONG'] as const) {
      expect(editActions(req({ status_code }), admin)).toEqual({
        correct: false,
        approve: false,
        reject: false,
      });
    }
  });
  it('đếm yêu cầu chờ duyệt', () => {
    expect(pendingCount([req({}), req({ status_code: 'DA_SUA' }), req({ ticket_id: 't2' })])).toBe(
      2,
    );
  });
});
