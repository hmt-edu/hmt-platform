// Rà Sale trên staging 23/12: hộp chặn «Tạo cơ hội» có nút «Chuyển sang C4C» nhưng hộp chuyển giai đoạn mở ra chưa chọn C4C.
import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { LeadStageDialog } from './LeadStageDialog';

const options = [
  { value: 'C4A', label: 'C4A Cần gửi thêm thông tin' },
  { value: 'C4C', label: 'C4C Đủ điều kiện tạo cơ hội' },
];
const base = {
  open: true,
  onOpenChange: () => undefined,
  subtitle: 'LD000001 · Chị Giả · đang ở C1 Data mới',
  stageLabel: 'C4 Khách hàng tiềm năng',
  stageCode: 'C4',
  options,
  onSubmit: () => Promise.resolve(),
};

describe('hộp chuyển giai đoạn lead', () => {
  it('mở từ lối tắt «Chuyển sang C4C» thì Sub-stage chọn sẵn C4C, nút Chuyển giai đoạn bấm được', () => {
    render(<LeadStageDialog {...base} initialSubstage="C4C" />);
    expect(screen.getByRole('combobox', { name: 'Sub-stage' }).textContent).toContain('C4C');
    expect(screen.getByRole('button', { name: 'Chuyển giai đoạn' })).toHaveProperty(
      'disabled',
      false,
    );
  });

  it('mở thường thì Sub-stage trống, chưa bấm được', () => {
    render(<LeadStageDialog {...base} />);
    expect(screen.getByRole('button', { name: 'Chuyển giai đoạn' })).toHaveProperty(
      'disabled',
      true,
    );
  });
});
