// Hộp gọn cổng Giáo viên (artifact S05 «Đánh dấu có mặt cả lớp?», «Làm lại điểm danh?»): chân hộp không kẻ ngang;
// hộp CRM mặc định giữ đường kẻ (Chat 23:30 15/12 việc 4).
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, expect, it } from 'vitest';
import { ConfirmDialog } from './Dialogs';

afterEach(cleanup);

const footerOf = (label: string) => screen.getByRole('button', { name: label }).parentElement;

it('plain: chân hộp không có đường kẻ ngang', () => {
  render(
    <ConfirmDialog
      open
      onOpenChange={() => undefined}
      title="Làm lại điểm danh?"
      confirmLabel="Xoá và làm lại"
      plain
      onConfirm={() => undefined}
    />,
  );
  expect(footerOf('Xoá và làm lại')?.className).not.toContain('border-t');
});

it('mặc định (CRM): chân hộp giữ đường kẻ ngang', () => {
  render(
    <ConfirmDialog
      open
      onOpenChange={() => undefined}
      title="Duyệt đơn?"
      confirmLabel="Duyệt"
      onConfirm={() => undefined}
    />,
  );
  expect(footerOf('Duyệt')?.className).toContain('border-t');
});
