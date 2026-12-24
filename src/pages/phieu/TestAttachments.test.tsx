// Thẻ «Tệp đính kèm» của Phiếu Test (mig 782). Dữ liệu giả, máy chủ giả.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { HmtError } from '../../lib/db';
import { TestAttachments, type TestFile } from './TestAttachments';
import { testFileLabel } from './testFileLabel';

const db = {};
const rpc = vi.fn();
const fetchFileBlob = vi.fn();
vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  rpc: (...args: unknown[]) => rpc(...args) as unknown,
  useDb: () => db,
}));
vi.mock('../../lib/files/fileApi', () => ({
  fetchFileBlob: (...args: unknown[]) => fetchFileBlob(...args) as unknown,
  uploadFiles: vi.fn(),
}));
vi.mock('../../ui/toastContext', () => ({ useToast: () => vi.fn() }));

const file = (over: Partial<TestFile> = {}): TestFile => ({
  id: 'f1',
  mime_type: 'image/webp',
  size_bytes: 1000,
  has_thumb: true,
  created_at: '2026-12-02T03:00:00.000Z',
  uploaded_by_name: 'Giả A',
  ...over,
});

const wrap = (node: ReactNode) => (
  <QueryClientProvider client={new QueryClient({ defaultOptions: { queries: { retry: false } } })}>
    {node}
  </QueryClientProvider>
);

beforeEach(() => {
  URL.createObjectURL = vi.fn(() => 'blob:x');
  URL.revokeObjectURL = vi.fn();
  fetchFileBlob.mockResolvedValue(new Blob(['x']));
});
afterEach(() => {
  cleanup();
  rpc.mockReset();
  fetchFileBlob.mockReset();
});

describe('TestAttachments', () => {
  it('gọi danh sách theo mã phiếu và hiện ảnh thu nhỏ qua file-view (không link Drive)', async () => {
    rpc.mockResolvedValue([
      file(),
      file({ id: 'f2', mime_type: 'application/pdf', has_thumb: false }),
    ]);
    render(wrap(<TestAttachments testId="t1" canUpload />));
    expect(await screen.findByRole('img', { name: 'Bài làm 1' })).toBeTruthy();
    expect(rpc.mock.calls[0]?.slice(1)).toEqual(['list_test_files', { p_test_id: 't1' }]);
    expect(fetchFileBlob).toHaveBeenCalledWith(db, 'f1', { thumb: true });
    expect(screen.getByRole('button', { name: 'Mở tệp 2 (PDF)' })).toBeTruthy();
    expect(fetchFileBlob).toHaveBeenCalledTimes(1); // PDF không có ảnh thu nhỏ để tải
  });

  it('chưa có ảnh: ghi rõ; có quyền Sửa thì có nút thêm ảnh', async () => {
    rpc.mockResolvedValue([]);
    render(wrap(<TestAttachments testId="t1" canUpload />));
    expect(await screen.findByText('Chưa có ảnh bài làm.')).toBeTruthy();
    expect(screen.getByText('Thêm ảnh bài làm')).toBeTruthy();
  });

  it('không có quyền Sửa (hoặc phiếu Huỷ): không hiện nút thêm ảnh', async () => {
    rpc.mockResolvedValue([file()]);
    render(wrap(<TestAttachments testId="t1" canUpload={false} />));
    await screen.findByRole('img', { name: 'Bài làm 1' });
    expect(screen.queryByText('Thêm ảnh bài làm')).toBeNull();
  });

  it('máy chủ từ chối xem (không có quyền Xem phiếu): hiện câu của máy chủ, không hiện nút', async () => {
    rpc.mockRejectedValue(
      Object.assign(new Error('x'), {
        code: 'HMT_KHONG_CO_QUYEN',
        message: 'Bạn không có quyền xem ảnh của phiếu này.',
      }),
    );
    render(wrap(<TestAttachments testId="t1" canUpload={false} />));
    await waitFor(() => expect(screen.queryByText('Đang tải…')).toBeNull());
    expect(screen.queryByRole('img')).toBeNull();
  });
});

describe('TestAttachments: xoá ảnh bài làm (mig 1091, Q-190)', () => {
  const list = () => [file(), file({ id: 'f2', uploaded_by_name: 'Giả B' })];

  it('có quyền Sửa: mỗi ảnh có nút Xoá đặt tên cho trình đọc; không quyền thì không có', async () => {
    rpc.mockResolvedValue(list());
    const { unmount } = render(wrap(<TestAttachments testId="t1" canUpload />));
    expect(await screen.findByRole('button', { name: 'Xoá tệp 1' })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Xoá tệp 2' })).toBeTruthy();
    unmount();
    render(wrap(<TestAttachments testId="t1" canUpload={false} />));
    await screen.findByRole('img', { name: 'Bài làm 1' });
    expect(screen.queryByRole('button', { name: /^Xoá tệp/ })).toBeNull();
  });

  it('bấm Xoá: hộp hỏi lại nêu đúng ảnh nào; Huỷ thì không gọi máy chủ', async () => {
    rpc.mockResolvedValue(list());
    render(wrap(<TestAttachments testId="t1" canUpload />));
    fireEvent.click(await screen.findByRole('button', { name: 'Xoá tệp 2' }));
    const dialog = await screen.findByRole('alertdialog');
    expect(dialog.textContent).toContain(testFileLabel(file({ uploaded_by_name: 'Giả B' }), 1));
    expect(dialog.textContent).toContain('Tệp 2 · Giả B');
    fireEvent.click(screen.getByRole('button', { name: 'Huỷ' }));
    await waitFor(() => expect(screen.queryByRole('alertdialog')).toBeNull());
    expect(rpc.mock.calls.some((c) => c[1] === 'delete_test_file')).toBe(false);
  });

  it('xác nhận: gọi delete_test_file đúng mã ảnh rồi tải lại danh sách', async () => {
    rpc.mockImplementation((_db: unknown, fn: string) =>
      Promise.resolve(fn === 'delete_test_file' ? null : list()),
    );
    render(wrap(<TestAttachments testId="t1" canUpload />));
    fireEvent.click(await screen.findByRole('button', { name: 'Xoá tệp 2' }));
    fireEvent.click(await screen.findByRole('button', { name: 'Xoá ảnh' }));
    await waitFor(() => expect(screen.queryByRole('alertdialog')).toBeNull());
    expect(rpc.mock.calls.find((c) => c[1] === 'delete_test_file')?.[2]).toEqual({
      p_file_id: 'f2',
    });
    expect(rpc.mock.calls.filter((c) => c[1] === 'list_test_files').length).toBeGreaterThanOrEqual(
      2,
    );
  });

  it('máy chủ từ chối (phiếu đã Huỷ): câu của máy chủ hiện trong hộp, hộp giữ nguyên', async () => {
    rpc.mockImplementation((_db: unknown, fn: string) =>
      fn === 'delete_test_file'
        ? Promise.reject(
            new HmtError(
              'HMT_PHIEU_TRANG_THAI_SAI',
              'Phiếu đã huỷ chỉ xem được. Mở lại phiếu trước nếu cần xoá ảnh.',
            ),
          )
        : Promise.resolve(list()),
    );
    render(wrap(<TestAttachments testId="t1" canUpload />));
    fireEvent.click(await screen.findByRole('button', { name: 'Xoá tệp 1' }));
    fireEvent.click(await screen.findByRole('button', { name: 'Xoá ảnh' }));
    expect(await screen.findByText(/Phiếu đã huỷ chỉ xem được/)).toBeTruthy();
    expect(screen.getByRole('alertdialog')).toBeTruthy();
  });
});

describe('testFileLabel', () => {
  it('ghi số thứ tự, người tải, giờ; thiếu người tải thì bỏ phần đó', () => {
    expect(testFileLabel(file(), 0)).toMatch(/^Tệp 1 · Giả A · /);
    expect(testFileLabel(file({ uploaded_by_name: null }), 2)).toMatch(/^Tệp 3 · \d/);
  });
});
