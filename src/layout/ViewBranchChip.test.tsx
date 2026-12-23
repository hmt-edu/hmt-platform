import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { OpenMenuContext } from './openMenuContext';
import { ViewBranchChip } from './ViewBranchChip';

vi.mock('../nav/AccessContext', () => ({
  useAccess: () => ({ pickableBranches: [{ id: 'b5', code: 'CS5' }] }),
}));

describe('ViewBranchChip', () => {
  it('đang lọc một cơ sở: hiện chip, bấm thì mở menu', () => {
    const open = vi.fn();
    render(
      <OpenMenuContext.Provider value={open}>
        <ViewBranchChip branchId="b5" />
      </OpenMenuContext.Provider>,
    );
    fireEvent.click(screen.getByRole('button', { name: 'Cơ sở: CS5' }));
    expect(open).toHaveBeenCalledTimes(1);
  });

  it('«Tất cả cơ sở»: không có chip', () => {
    render(<ViewBranchChip branchId={null} />);
    expect(screen.queryByRole('button')).toBeNull();
  });
});
