// GD-02 hộp Điều chỉnh giờ (Soi UX Đào tạo dòng 154): gõ quá trần giờ mỗi lần thì chỉ hiện dòng lỗi, không lặp thêm dòng gợi ý cùng chữ.
import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { ToastProvider } from '../../ui/Toast';
import { AdjustHoursDialog } from './AdjustHoursDialog';

vi.mock('./useEnrollmentData', () => ({
  useAdjustMaxHours: () => ({ data: 20 }),
  useAdjustHours: () => ({ isPending: false, mutateAsync: vi.fn() }),
}));
vi.mock('../lead/useCatalogs', () => ({
  useLeadCatalogs: () => ({ options: () => [{ value: 'SUA_SAI', label: 'Sửa sai' }] }),
}));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({ allBranches: [{ id: 'b9', code: 'CS9', name: 'Thử nghiệm' }] }),
}));

function show() {
  render(
    <ToastProvider>
      <AdjustHoursDialog
        enrollmentId="e1"
        branchCode="CS9"
        remaining={39.5}
        open
        onClose={() => {}}
      />
    </ToastProvider>,
  );
}

describe('Điều chỉnh giờ: gợi ý trần giờ và lỗi không lặp chữ (dòng 154)', () => {
  it('chưa gõ: hiện gợi ý «Tối đa 20 giờ mỗi lần.»', () => {
    show();
    expect(screen.getAllByText(/Tối đa 20 giờ mỗi lần/)).toHaveLength(1);
  });
  it('gõ 100 giờ: chỉ còn dòng lỗi, không thêm dòng gợi ý', () => {
    show();
    fireEvent.change(screen.getByLabelText(/Số giờ/), { target: { value: '100' } });
    const lines = screen.getAllByText(/Tối đa 20 giờ mỗi lần/);
    expect(lines).toHaveLength(1);
    expect(lines[0]?.textContent).toMatch(/chia nhiều lần/);
  });
});
