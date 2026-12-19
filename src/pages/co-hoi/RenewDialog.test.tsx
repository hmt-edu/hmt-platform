import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { RenewDialog } from './RenewDialog';

const staffCall = vi.fn();
vi.mock('../../features/assign/useAssignableStaff', () => ({
  useAssignableStaff: (...args: unknown[]) => {
    staffCall(...args);
    return { data: [], isPending: false, isError: false };
  },
}));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({ teachingBranches: [{ id: 'b1', code: 'CS1', name: 'Một' }] }),
}));

const show = (canAssign: boolean, onRenew = vi.fn(() => Promise.resolve())) => {
  render(
    <RenewDialog
      open
      onOpenChange={() => undefined}
      codes={['CO1', 'CO2']}
      branchCodes={['CS1', 'CS1']}
      canAssign={canAssign}
      onRenew={onRenew}
    />,
  );
  return onRenew;
};

describe('Hộp Tái khai thác hàng loạt (V5-LOI-01, C6)', () => {
  it('có ô người phụ trách chung, không bắt buộc: để trống thì gửi null cho máy chủ tự chọn', async () => {
    const onRenew = show(true);
    expect(screen.getByRole('combobox', { name: 'Nhân sự phụ trách' }).textContent).toContain(
      'Giữ người phụ trách cũ',
    );
    expect(staffCall).toHaveBeenLastCalledWith('OPPORTUNITY', 'b1', true);
    fireEvent.click(screen.getByRole('button', { name: 'Tái khai thác' }));
    await waitFor(() => expect(onRenew).toHaveBeenCalledWith(null));
  });
  it('không có quyền Giao việc thì không có ô chọn người, vẫn tái khai thác được', () => {
    show(false);
    expect(screen.queryByRole('combobox', { name: 'Nhân sự phụ trách' })).toBeNull();
    expect(staffCall).toHaveBeenLastCalledWith('OPPORTUNITY', 'b1', false);
    expect(screen.getByRole('button', { name: 'Tái khai thác' })).toHaveProperty('disabled', false);
  });
});
