import { describe, expect, it } from 'vitest';
import { LEVEL_ROLE_LABEL } from './phieuTypes';
import { TASK_ACTION_DONE, waitingApprovalText } from './taskText';

describe('Câu chữ phiếu nghiệp vụ (Soi UX CS-06)', () => {
  const first = Object.keys(LEVEL_ROLE_LABEL)[0] ?? '';
  it('chờ duyệt: nói vai trò và người duyệt của cấp hiện tại', () => {
    expect(waitingApprovalText(1, [first], 'Người duyệt giả')).toBe(
      `Phiếu đang chờ ${LEVEL_ROLE_LABEL[first]} (Người duyệt giả) duyệt ở cấp 1. Bạn không có lượt duyệt ở cấp này.`,
    );
  });
  it('chưa biết người duyệt: chỉ nói vai trò', () => {
    expect(waitingApprovalText(1, [first], null)).toContain(`chờ ${LEVEL_ROLE_LABEL[first]} duyệt`);
  });
  it('thông báo sau thao tác nói đúng việc', () => {
    expect(TASK_ACTION_DONE.approve).toBe('Đã duyệt');
    expect(TASK_ACTION_DONE.execute).toBe('Đã thực hiện');
  });
});
