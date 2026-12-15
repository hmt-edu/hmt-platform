// Hộp gọn cổng Giáo viên (artifact S05 «Đánh dấu có mặt cả lớp?», «Làm lại điểm danh?»): chân hộp không kẻ ngang;
// hộp CRM mặc định giữ đường kẻ (Chat 23:30 15/12 việc 4).
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, expect, it } from 'vitest';
import { ConfirmDialog, NoticeDialog } from './Dialogs';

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

it('plain: thân hộp chữ xám, cỡ thân (nhỏ hơn tiêu đề)', () => {
  render(
    <ConfirmDialog
      open
      onOpenChange={() => undefined}
      title="Làm lại điểm danh?"
      description="Câu giả"
      confirmLabel="Xoá và làm lại"
      plain
      onConfirm={() => undefined}
    />,
  );
  const body = screen.getByText('Câu giả').closest('.overflow-y-auto');
  expect(body?.className).toContain('text-fg-muted');
  expect(body?.className).toContain('text-body');
  expect(body?.className).not.toContain('text-body-lg');
});

it('hộp báo gọn (không còn em để tick nhanh): không biểu tượng, không khung màu, nút «Huỷ» trắng viền', () => {
  render(
    <NoticeDialog
      open
      onOpenChange={() => undefined}
      title="Đánh dấu có mặt cả lớp?"
      message="Câu báo giả"
      closeLabel="Huỷ"
    />,
  );
  const dialog = screen.getByRole('alertdialog');
  expect(dialog.querySelectorAll('svg')).toHaveLength(0);
  expect(screen.getByText('Câu báo giả').className).not.toMatch(/danger|warning/);
  expect(screen.getByRole('button', { name: 'Huỷ' }).className).not.toContain('bg-action');
});
