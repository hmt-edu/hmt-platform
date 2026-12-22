// Nút «Xuất kiểm tra đối soát» đứng riêng ở màn Nhập dữ liệu (Chat 00:10 23/12): chọn cơ sở rồi xuất, không cần vừa nạp xong.
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';

const goi = vi.hoisted(() => ({ calls: [] as unknown[][] }));
vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useDb: () => ({}),
}));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({
    allBranches: [
      { id: 'b0', code: 'HS', name: 'Hội sở', is_office: true },
      { id: 'b1', code: 'CS1', name: 'Cơ sở một', is_office: false },
      { id: 'b9', code: 'CS9', name: 'Thử nghiệm', is_office: false },
    ],
  }),
}));
vi.mock('./useBundleImport', () => ({
  newExportSalt: () => 'muoi-gia-0123456789abcdef',
  downloadExportCheck: (...args: unknown[]) => {
    goi.calls.push(args);
    return Promise.resolve();
  },
}));

import { ExportCheckDialog } from './exportCheckUi';

describe('Xuất kiểm tra đối soát đứng riêng', () => {
  it('chỉ liệt kê cơ sở dạy học; chưa chọn cơ sở thì chưa xuất được', () => {
    render(<ExportCheckDialog open onOpenChange={() => undefined} />);
    expect(screen.queryByLabelText(/Hội sở/)).toBeNull();
    expect(screen.getByLabelText('CS1 · Cơ sở một')).toBeTruthy();
    expect((screen.getByRole('button', { name: 'Xuất' }) as HTMLButtonElement).disabled).toBe(true);
  });

  it('xuất đúng các cơ sở đã chọn theo thứ tự danh sách, rồi hiện muối một lần', async () => {
    const onOpenChange = vi.fn();
    render(<ExportCheckDialog open onOpenChange={onOpenChange} />);
    fireEvent.click(screen.getByLabelText('CS9 · Thử nghiệm'));
    fireEvent.click(screen.getByLabelText('CS1 · Cơ sở một'));
    fireEvent.click(screen.getByRole('button', { name: 'Xuất' }));
    await waitFor(() => expect(screen.getByText('muoi-gia-0123456789abcdef')).toBeTruthy());
    expect(goi.calls[0]?.slice(1)).toEqual([['CS1', 'CS9'], 'muoi-gia-0123456789abcdef']);
    // Đã xuất thì khoá nút Xuất (muốn xuất lại thì mở hộp lần nữa, muối mới).
    expect((screen.getByRole('button', { name: 'Xuất' }) as HTMLButtonElement).disabled).toBe(true);
    fireEvent.click(screen.getByRole('button', { name: 'Đã ghi lại, ẩn muối' }));
    expect(onOpenChange).toHaveBeenCalledWith(false);
  });
});
