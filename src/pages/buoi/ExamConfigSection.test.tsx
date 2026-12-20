import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { ToastProvider } from '../../ui/Toast';
import { ExamConfigSection } from './ExamConfigSection';

let form = 'DIEM';
const rpc = vi.fn().mockResolvedValue(null);
const rows = (table: string) =>
  table === 'class_session' ? { review_form: form } : { scope_text: 'Chương 3', max_score: 10 };
const from = (table: string) => {
  const result = () => Promise.resolve({ data: rows(table), error: null });
  const q = { select: () => q, eq: () => q, single: result, maybeSingle: result };
  return q;
};
// Bảng ở schema app: gọi thiếu .schema('app') thì không có `from`.
const db = { schema: (name: string) => (name === 'app' ? { from } : null) };

vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  rpc: (...args: unknown[]) => rpc(...args) as unknown,
  useDb: () => db,
}));

const wrapper = ({ children }: { children: ReactNode }) => (
  <QueryClientProvider client={new QueryClient()}>
    <ToastProvider>{children}</ToastProvider>
  </QueryClientProvider>
);
const show = (canEdit: boolean) =>
  render(<ExamConfigSection sessionId="s1" canEdit={canEdit} />, { wrapper });

afterEach(() => {
  cleanup();
  rpc.mockClear();
  form = 'DIEM';
});

describe('khối «Bài kiểm tra» ở chi tiết buổi', () => {
  it('sửa rồi Lưu: gọi set_exam_config với điểm tổng', async () => {
    show(true);
    fireEvent.click(await screen.findByRole('button', { name: 'Sửa bài kiểm tra' }));
    fireEvent.change(screen.getByLabelText('Điểm tối đa'), { target: { value: '7,5' } });
    fireEvent.click(screen.getByRole('button', { name: 'Lưu' }));
    await waitFor(() =>
      expect(rpc).toHaveBeenCalledWith(db, 'set_exam_config', {
        p_session_id: 's1',
        p_scope: 'Chương 3',
        p_max_score: 7.5,
        p_mode: 'TONG',
      }),
    );
  });
  it('không quyền sửa: chỉ xem', async () => {
    show(false);
    expect(await screen.findByText('Chương 3')).toBeTruthy();
    expect(screen.queryByRole('button')).toBeNull();
  });
  it('buổi thường: không hiện khối', async () => {
    form = 'TIEU_CHI';
    show(true);
    await new Promise((resolve) => setTimeout(resolve, 0));
    expect(screen.queryByText('Bài kiểm tra')).toBeNull();
  });
});
