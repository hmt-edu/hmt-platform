import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, render, waitFor } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { AuthContext, type AuthState } from '../../lib/auth/authContext';
import { TeacherReportPage } from './TeacherReportPage';

describe('GV2-07 Báo cáo', () => {
  // D-30-16: danh sách lớp và ô Lớp từng dùng hai khoá khác nhau nên gọi teacher_report_classes hai lần.
  it('chưa lọc thì chỉ gọi teacher_report_classes một lần', async () => {
    const rpc = vi.fn((fn: string) =>
      Promise.resolve({
        data: fn === 'teacher_report_summary' ? null : { rows: [], total: 0 },
        error: null,
      }),
    );
    const auth = { supabase: { schema: () => ({ rpc }) } } as unknown as AuthState;
    render(
      <QueryClientProvider client={new QueryClient()}>
        <AuthContext.Provider value={auth}>
          <MemoryRouter initialEntries={['/gv/bao-cao?tab=lop-hoc']}>
            <TeacherReportPage />
          </MemoryRouter>
        </AuthContext.Provider>
      </QueryClientProvider>,
    );
    await waitFor(
      () => expect(rpc.mock.calls.some(([fn]) => fn === 'teacher_report_classes')).toBe(true),
      { timeout: 10_000 },
    );
    expect(rpc.mock.calls.filter(([fn]) => fn === 'teacher_report_classes')).toHaveLength(1);
    cleanup();
  }, 20_000);

  // Ra soát 13:40: ô «Tháng» ẩn khi in nên bản in/PDF mất chữ tháng; có dòng riêng chỉ hiện khi in.
  it('bản in có dòng chữ tháng riêng (ô chọn tháng ẩn khi in)', async () => {
    const rpc = vi.fn(() => Promise.resolve({ data: { rows: [], total: 0 }, error: null }));
    const auth = { supabase: { schema: () => ({ rpc }) } } as unknown as AuthState;
    const { container } = render(
      <QueryClientProvider client={new QueryClient()}>
        <AuthContext.Provider value={auth}>
          <MemoryRouter initialEntries={['/gv/bao-cao']}>
            <TeacherReportPage />
          </MemoryRouter>
        </AuthContext.Provider>
      </QueryClientProvider>,
    );
    const line = await waitFor(() => {
      const el = container.querySelector('[data-print-month]');
      if (!el) throw new Error('chưa có dòng tháng khi in');
      return el;
    });
    expect(line.textContent).toMatch(/^Tháng \d{2}\/\d{4}$/);
    expect(line.className).toContain('hidden');
    expect(line.className).toContain('print:block');
    cleanup();
  }, 20_000);
});
