// Tester 05:30 23/12: cohort Tầng 1 (Tổng quan công ty) cũng phải báo lỗi ngay như các khối khác, không tự thử lại. Dữ liệu giả.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { describe, expect, it, vi } from 'vitest';
import { useCohort } from './data';

const rpcMock = vi.hoisted(() => vi.fn<(...args: unknown[]) => Promise<unknown>>());

vi.mock('../../../lib/db', () => ({
  useDb: () => ({}),
  rpc: (...args: unknown[]) => rpcMock(...args),
}));
vi.mock('../reportContext', () => ({
  useReport: () => ({ refreshKey: 0 }),
}));

describe('Báo cáo KD › Tổng quan: cohort lỗi báo ngay', () => {
  it('rpc lỗi: thẻ lỗi sau MỘT lần gọi, không tự thử lại', async () => {
    rpcMock.mockRejectedValue(new Error('canceling statement due to statement timeout'));
    // Như máy chạy thật: mặc định của app có thử lại (src/lib/query.ts); hook phải tự tắt.
    const client = new QueryClient({ defaultOptions: { queries: { retry: 3, retryDelay: 1 } } });
    const wrapper = ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
    const { result } = renderHook(() => useCohort('CHOT', 'TUAN'), { wrapper });
    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(rpcMock).toHaveBeenCalledTimes(1);
  });
});
