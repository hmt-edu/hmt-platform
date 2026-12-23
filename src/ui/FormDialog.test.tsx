// Mẫu B11 (khuôn K08): hộp FormDialog đã có dữ liệu nhập thì bấm nền hoặc Esc không đóng mà hỏi trước; chưa nhập gì thì đóng bình thường; nút Huỷ đóng thẳng.
import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { FormDialog } from './Dialogs';
import { TextField } from './Field';

function setup() {
  const onOpenChange = vi.fn();
  render(
    <FormDialog
      open
      onOpenChange={onOpenChange}
      title="Giao sale"
      confirmLabel="Giao"
      canSubmit={false}
      onSubmit={() => undefined}
    >
      <TextField label="Ghi chú" />
    </FormDialog>,
  );
  return onOpenChange;
}

describe('FormDialog: không đóng khi hộp đã có dữ liệu', () => {
  it('chưa nhập gì: Esc đóng hộp', () => {
    const onOpenChange = setup();
    fireEvent.keyDown(screen.getByRole('dialog'), { key: 'Escape' });
    expect(onOpenChange).toHaveBeenCalledWith(false);
  });

  it('đã nhập: Esc không đóng, hiện hỏi «Bỏ nội dung đang nhập?»; Tiếp tục nhập giữ hộp', () => {
    const onOpenChange = setup();
    fireEvent.input(screen.getByLabelText('Ghi chú'), { target: { value: 'abc' } });
    fireEvent.keyDown(screen.getByRole('dialog'), { key: 'Escape' });
    expect(onOpenChange).not.toHaveBeenCalled();
    expect(screen.getByText('Bỏ nội dung đang nhập?')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Tiếp tục nhập' }));
    expect(onOpenChange).not.toHaveBeenCalled();
  });

  it('đã nhập rồi chọn Bỏ nội dung: hộp đóng', () => {
    const onOpenChange = setup();
    fireEvent.input(screen.getByLabelText('Ghi chú'), { target: { value: 'abc' } });
    fireEvent.keyDown(screen.getByRole('dialog'), { key: 'Escape' });
    fireEvent.click(screen.getByRole('button', { name: 'Bỏ nội dung' }));
    expect(onOpenChange).toHaveBeenCalledWith(false);
  });

  it('nút Huỷ luôn đóng thẳng dù đã nhập', () => {
    const onOpenChange = setup();
    fireEvent.input(screen.getByLabelText('Ghi chú'), { target: { value: 'abc' } });
    fireEvent.click(screen.getByRole('button', { name: 'Huỷ' }));
    expect(onOpenChange).toHaveBeenCalledWith(false);
  });
});

describe('FormDialog: nút phụ «Lưu nháp» (A-1205-04)', () => {
  const render2 = (canSubmit: boolean, busy = false) => {
    const onSubmit = vi.fn();
    const onSecondary = vi.fn();
    render(
      <FormDialog
        open
        onOpenChange={() => undefined}
        title="Tạo phiếu"
        confirmLabel="Tạo và gửi duyệt"
        secondaryLabel="Lưu nháp"
        onSecondary={onSecondary}
        canSubmit={canSubmit}
        busy={busy}
        onSubmit={onSubmit}
      >
        <TextField label="Lý do" />
      </FormDialog>,
    );
    return { onSubmit, onSecondary };
  };

  it('bấm «Lưu nháp» gọi hàm phụ, không gọi nút chính', () => {
    const { onSubmit, onSecondary } = render2(true);
    fireEvent.click(screen.getByRole('button', { name: 'Lưu nháp' }));
    expect(onSecondary).toHaveBeenCalledTimes(1);
    expect(onSubmit).not.toHaveBeenCalled();
  });
  it('bấm «Tạo và gửi duyệt» gọi nút chính, không gọi nút phụ', () => {
    const { onSubmit, onSecondary } = render2(true);
    fireEvent.click(screen.getByRole('button', { name: 'Tạo và gửi duyệt' }));
    expect(onSubmit).toHaveBeenCalledTimes(1);
    expect(onSecondary).not.toHaveBeenCalled();
  });
  it('chặn: không cho gửi (canSubmit sai) thì nút phụ cũng khoá', () => {
    const { onSecondary } = render2(false);
    const button = screen.getByRole('button', { name: 'Lưu nháp' });
    expect((button as HTMLButtonElement).disabled).toBe(true);
    fireEvent.click(button);
    expect(onSecondary).not.toHaveBeenCalled();
  });
  it('chặn: đang lưu (busy) thì nút phụ khoá, không bấm hai lần', () => {
    const { onSecondary } = render2(true, true);
    const button = screen.getByRole('button', { name: 'Lưu nháp' });
    expect((button as HTMLButtonElement).disabled).toBe(true);
    fireEvent.click(button);
    expect(onSecondary).not.toHaveBeenCalled();
  });
  it('không truyền nút phụ thì không hiện nút nào thêm', () => {
    render(
      <FormDialog
        open
        onOpenChange={() => undefined}
        title="Giao sale"
        confirmLabel="Giao"
        canSubmit
        onSubmit={() => undefined}
      >
        <TextField label="Ghi chú" />
      </FormDialog>,
    );
    expect(screen.queryByRole('button', { name: 'Lưu nháp' })).toBeNull();
  });
});
