import { fireEvent, render, screen } from '@testing-library/react';
import { useState } from 'react';
import { createMemoryRouter, Link, RouterProvider } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { smartTarget } from '../record/smartButton';
import { Button } from './Button';
import { ChoiceDialog, DuplicateDialog, FormDialog, ReasonDialog, UnsavedGuard } from './Dialogs';

const REASONS = [
  { value: 'a', label: 'Nhập sai' },
  { value: 'khac', label: 'Khác', needsNote: true },
];

function Reason({ onConfirm }: { onConfirm: (r: { option: string; note: string }) => void }) {
  return (
    <ReasonDialog
      open
      onOpenChange={() => undefined}
      title="Huỷ phiếu"
      options={REASONS}
      confirmLabel="Xác nhận huỷ"
      onConfirm={onConfirm}
    />
  );
}

describe('ReasonDialog (hộp thoại ②)', () => {
  it('nút xác nhận mờ cho tới khi chọn lý do', () => {
    render(<Reason onConfirm={() => undefined} />);
    const confirm = screen.getByRole('button', { name: 'Xác nhận huỷ' });
    expect((confirm as HTMLButtonElement).disabled).toBe(true);
  });
});

function Choice({ onConfirm }: { onConfirm: () => void }) {
  const [value, setValue] = useState<string | null>(null);
  return (
    <ChoiceDialog
      open
      onOpenChange={() => undefined}
      title="Chọn lớp"
      columns={['Mã lớp', 'Không chọn được']}
      options={[
        { id: 'ok', cells: ['9A1', ''] },
        { id: 'sai', cells: ['9E1', ''], reasons: ['Đầy chỗ', 'Sai môn', 'Sai cơ sở'] },
      ]}
      value={value}
      onValueChange={setValue}
      canSubmit
      onConfirm={onConfirm}
    />
  );
}

describe('ChoiceDialog (K4d)', () => {
  it('dòng sai điều kiện chỉ hiện hai lý do rồi "+N lý do"', () => {
    render(<Choice onConfirm={() => undefined} />);
    expect(screen.getByText('Đầy chỗ')).toBeTruthy();
    expect(screen.getByText('Sai môn')).toBeTruthy();
    expect(screen.queryByText('Sai cơ sở')).toBeNull();
    expect(screen.getByText('+1 lý do')).toBeTruthy();
  });

  it('chọn dòng hợp lệ thì nút Chọn sáng và gọi onConfirm', () => {
    const onConfirm = vi.fn();
    render(<Choice onConfirm={onConfirm} />);
    const choose = screen.getByRole<HTMLButtonElement>('button', { name: 'Chọn' });
    expect(choose.disabled).toBe(true);
    fireEvent.click(screen.getAllByRole('radio')[0]!);
    expect(choose.disabled).toBe(false);
    fireEvent.click(choose);
    expect(onConfirm).toHaveBeenCalledOnce();
  });
});

describe('DuplicateDialog (K07c, TS-14)', () => {
  it('hai lựa chọn: gắn vào hồ sơ có sẵn hoặc vẫn tạo mới', () => {
    const onAttach = vi.fn();
    const onCreateNew = vi.fn();
    render(
      <DuplicateDialog
        open
        onOpenChange={() => undefined}
        existingCode="HS000123"
        existingName="Lê Gia Huy"
        onAttach={onAttach}
        onCreateNew={onCreateNew}
      />,
    );
    fireEvent.click(screen.getByRole('button', { name: 'Gắn vào hồ sơ có sẵn' }));
    fireEvent.click(screen.getByRole('button', { name: 'Vẫn tạo mới' }));
    expect(onAttach).toHaveBeenCalledOnce();
    expect(onCreateNew).toHaveBeenCalledOnce();
  });
});

describe('smartTarget (quy tắc smart button)', () => {
  it('nhiều bản ghi → danh sách; đúng một → mở thẳng; không có → danh sách rỗng hoặc tắt', () => {
    expect(smartTarget(2)).toBe('list');
    expect(smartTarget(1)).toBe('record');
    expect(smartTarget(0)).toBe('empty-list');
    expect(smartTarget(0, 'disabled')).toBe('none');
  });
});

describe('màu và thứ tự nút trong hộp (10.9)', () => {
  const icon = (name: string) => screen.getByRole('button', { name }).querySelector('svg');

  it('nút đỏ luôn có biểu tượng, nút thường thì không tự thêm', () => {
    render(
      <>
        <Button variant="danger">Từ chối</Button>
        <Button>Giữ lại</Button>
      </>,
    );
    expect(icon('Từ chối')).not.toBeNull();
    expect(icon('Giữ lại')).toBeNull();
  });

  it('FormDialog tone danger: nút xác nhận viền đỏ, có biểu tượng', () => {
    render(
      <FormDialog
        open
        onOpenChange={() => undefined}
        title="Huỷ buổi"
        tone="danger"
        confirmLabel="Huỷ buổi"
        canSubmit
        onSubmit={() => undefined}
      >
        <p>Lý do</p>
      </FormDialog>,
    );
    const confirm = screen.getByRole('button', { name: 'Huỷ buổi' });
    expect(confirm.className).toContain('text-danger-action');
    expect(confirm.querySelector('svg')).not.toBeNull();
  });

  it('ReasonDialog tone primary: nút cam, không biểu tượng huỷ', () => {
    render(
      <ReasonDialog
        open
        onOpenChange={() => undefined}
        title="Ghi nhận đã chi"
        options={REASONS}
        tone="primary"
        confirmLabel="Ghi nhận"
        onConfirm={() => undefined}
      />,
    );
    expect(icon('Ghi nhận')).toBeNull();
  });

  it('UnsavedGuard: «Rời trang» đứng trước, «Ở lại» ngoài cùng phải', async () => {
    const router = createMemoryRouter([
      {
        path: '/',
        element: (
          <>
            <Link to="/khac">Đi</Link>
            <UnsavedGuard when />
          </>
        ),
      },
      { path: '/khac', element: <p>Trang khác</p> },
    ]);
    render(<RouterProvider router={router} />);
    fireEvent.click(screen.getByRole('link', { name: 'Đi' }));
    await screen.findByRole('alertdialog');
    expect(screen.getAllByRole('button').map((b) => b.textContent)).toEqual(['Rời trang', 'Ở lại']);
  });
});
