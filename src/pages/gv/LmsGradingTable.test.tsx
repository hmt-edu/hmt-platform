// B-1205-01: bảng «Lưu cả bảng» của GV-18 (bản máy tính). Dữ liệu giả, không phải dữ liệu thật.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { RouterProvider, createMemoryRouter } from 'react-router';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { ToastContext } from '../../ui/toastContext';
import { LmsGradingTable } from './LmsGradingTable';
import type { GradingListRow } from './lmsGrading';

const rpc = vi.fn();
vi.mock('../../lib/db', () => ({
  rpc: (...args: unknown[]) => rpc(...args) as unknown,
  useDb: () => ({}),
  errorOf: (e: unknown) => ({ message: e instanceof Error ? e.message : 'Lỗi' }),
}));

// Thang điểm BTVN lấy từ Cài đặt (mig 875): giả 10, bước 0,5.
vi.mock('./useHomeworkScale', () => ({ useHomeworkScale: () => ({ max: 10, step: 0.5 }) }));

const mk = (id: string, over: Partial<GradingListRow> = {}): GradingListRow => ({
  student_id: id,
  student_code: id,
  full_name: `Em ${id}`,
  submit_state: 'DA_NOP',
  is_late: false,
  attempt_count: 1,
  submitted_at: null,
  grade_status_code: null,
  score: null,
  graded: false,
  note: null,
  version: 0,
  absent: false,
  ...over,
});
const rows = [mk('a'), mk('b', { submit_state: 'CHUA_NOP' })];

function setup() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const router = createMemoryRouter([
    {
      path: '/',
      element: (
        <QueryClientProvider client={client}>
          <ToastContext.Provider value={() => undefined}>
            <LmsGradingTable rows={rows} classId="c1" assignmentId="g1" />
          </ToastContext.Provider>
        </QueryClientProvider>
      ),
    },
  ]);
  render(<RouterProvider router={router} />);
}
const saveAll = () => screen.getByRole('button', { name: 'Lưu cả bảng' });

describe('Lưu cả bảng (GV-18, máy tính)', () => {
  beforeEach(() => rpc.mockReset());

  it('chưa sửa gì thì nút Lưu cả bảng khoá; sửa hai em thì gửi một lần, chỉ em đã sửa', async () => {
    setup();
    expect(saveAll().hasAttribute('disabled')).toBe(true);
    fireEvent.change(screen.getByLabelText('Trạng thái BTVN của Em a'), {
      target: { value: 'DA_CHAM' },
    });
    fireEvent.change(screen.getByLabelText('Điểm của Em a'), { target: { value: '4' } });
    fireEvent.change(screen.getByLabelText('Trạng thái BTVN của Em b'), {
      target: { value: 'NOP_SAU' },
    });
    expect(screen.getByText('Đã sửa 2 em, chưa lưu.')).toBeTruthy();
    rpc.mockResolvedValueOnce({ saved: 2 });
    fireEvent.click(saveAll());
    await waitFor(() => expect(rpc).toHaveBeenCalledTimes(1));
    expect(rpc).toHaveBeenCalledWith({}, 'lms_save_grades', {
      p_assignment_id: 'g1',
      p_items: [
        { student_id: 'a', status_code: 'DA_CHAM', score: 4, note: '', expected_version: 0 },
        { student_id: 'b', status_code: 'NOP_SAU', score: null, note: '', expected_version: 0 },
      ],
    });
    await waitFor(() => expect(screen.getByText('Chưa sửa em nào.')).toBeTruthy());
  });

  it('em chưa nộp chỉ có Nộp sau và Không làm (R-LMS-02)', () => {
    setup();
    const select = screen.getByLabelText<HTMLSelectElement>('Trạng thái BTVN của Em b');
    const opts = Array.from(select.options).map((o) => o.text);
    expect(opts).toEqual(['Chưa chấm', 'Không làm', 'Nộp sau']);
  });

  it('dòng sửa dở (Đã chấm chưa chọn điểm): không gửi, báo tên em', async () => {
    setup();
    fireEvent.change(screen.getByLabelText('Trạng thái BTVN của Em a'), {
      target: { value: 'DA_CHAM' },
    });
    fireEvent.click(saveAll());
    await waitFor(() => expect(screen.getByText('Em a: Chọn điểm.')).toBeTruthy());
    expect(rpc).not.toHaveBeenCalled();
  });

  it('máy chủ từ chối: hiện lỗi, giữ nguyên chỗ đã sửa để lưu lại', async () => {
    setup();
    fireEvent.change(screen.getByLabelText('Trạng thái BTVN của Em b'), {
      target: { value: 'KHONG_LAM' },
    });
    rpc.mockRejectedValueOnce(new Error('Em b: Em này vừa được người khác chấm, tải lại để xem.'));
    fireEvent.click(saveAll());
    await waitFor(() => expect(screen.getByText(/vừa được người khác chấm/)).toBeTruthy());
    expect(screen.getByText('Đã sửa 1 em, chưa lưu.')).toBeTruthy();
  });
});
