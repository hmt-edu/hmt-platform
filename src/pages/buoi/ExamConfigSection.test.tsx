import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { ToastProvider } from '../../ui/Toast';
import { ExamConfigSection } from './ExamConfigSection';

let form = 'DIEM';
let scored = 0;
const rpc = vi.fn().mockResolvedValue(null);
const rows = (table: string) =>
  table === 'class_session' ? { review_form: form } : { scope_text: 'Chương 3', max_score: 10 };
const from = (table: string) => {
  const result = () => Promise.resolve({ data: rows(table), error: null });
  // exam_score: đếm số em đã chấm (head + count), chờ trực tiếp trên câu truy vấn.
  const counted = Promise.resolve({ data: null, error: null, count: scored });
  const q = {
    select: () => q,
    eq: () => q,
    single: result,
    maybeSingle: result,
    then: (ok: (v: unknown) => unknown, ko?: (e: unknown) => unknown) => counted.then(ok, ko),
  };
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
  scored = 0;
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
  it('đã có điểm chấm: ô Điểm tối đa khoá sẵn kèm dòng giải thích, Phạm vi vẫn sửa và Lưu được', async () => {
    scored = 2;
    show(true);
    fireEvent.click(await screen.findByRole('button', { name: 'Sửa bài kiểm tra' }));
    const max = screen.getByLabelText<HTMLInputElement>('Điểm tối đa');
    expect(max.disabled).toBe(true);
    expect(screen.getByText('Đã có điểm chấm, không đổi được điểm tối đa.')).toBeTruthy();
    fireEvent.change(screen.getByLabelText('Phạm vi kiến thức'), { target: { value: 'Chương 4' } });
    fireEvent.click(screen.getByRole('button', { name: 'Lưu' }));
    await waitFor(() =>
      expect(rpc).toHaveBeenCalledWith(db, 'set_exam_config', {
        p_session_id: 's1',
        p_scope: 'Chương 4',
        p_max_score: 10,
        p_mode: 'TONG',
      }),
    );
  });
  it('chưa có điểm: ô Điểm tối đa sửa được, gợi ý «Mặc định 10»', async () => {
    show(true);
    fireEvent.click(await screen.findByRole('button', { name: 'Sửa bài kiểm tra' }));
    expect(screen.getByLabelText<HTMLInputElement>('Điểm tối đa').disabled).toBe(false);
    expect(screen.getByText('Mặc định 10')).toBeTruthy();
  });
});
