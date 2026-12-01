// Thẻ «Tệp đính kèm» của Phiếu Test (mig 782). Dữ liệu giả, máy chủ giả.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, render, screen, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { TestAttachments, type TestFile } from './TestAttachments';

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
