// Tái hiện lỗi Ra soát 04:55 23/12: đổi Kỳ ở Chi tiết cơ sở, thẻ vẫn hiện số kỳ cũ dưới tiêu đề kỳ mới (#1639 sửa);
// rpc lỗi thì thử lại nhiều lượt trước khi ra thẻ lỗi (PR này). Dữ liệu giả, không gọi DB thật.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { useT2Section } from './useT2Data';

const state = vi.hoisted(() => ({ from: '2026-11-01', to: '2026-11-30' }));
const rpcMock = vi.hoisted(() => vi.fn<(...args: unknown[]) => Promise<unknown>>());

vi.mock('../../../lib/db', () => ({
  useDb: () => ({}),
  rpc: (...args: unknown[]) => rpcMock(...args),
}));
vi.mock('../reportContext', () => ({
  useReport: () => ({
    period: { from: state.from, to: state.to },
    cmp: 'prev',
    branch: { id: 'b-gia', code: 'CS-GIA', name: 'Cơ sở giả', slot: 1 },
    refreshKey: 0,
  }),
}));

function wrapper() {
  // Như máy chạy thật: mặc định của app có thử lại (src/lib/query.ts); hook phải tự tắt.
  const client = new QueryClient({ defaultOptions: { queries: { retry: 3, retryDelay: 1 } } });
  return ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
}

describe('Báo cáo KD › Chi tiết cơ sở: không giữ số kỳ cũ, lỗi báo ngay', () => {
  beforeEach(() => {
    rpcMock.mockReset();
    state.from = '2026-11-01';
    state.to = '2026-11-30';
  });

  it('đổi Kỳ: lúc đang tải kỳ mới không còn số của kỳ cũ', async () => {
    rpcMock.mockResolvedValueOnce({ meta: { as_of: '2026-11-30' }, metrics: { so: 'thang-11' } });
    rpcMock.mockReturnValueOnce(new Promise(() => undefined)); // kỳ mới chưa trả
    const { result, rerender } = renderHook(() => useT2Section('KET_QUA'), { wrapper: wrapper() });
    await waitFor(() => expect(result.current.data).toBeDefined());
    state.from = '2026-12-01';
    state.to = '2026-12-31';
    rerender();
    await waitFor(() => expect(result.current.isFetching).toBe(true));
    expect(result.current.data).toBeUndefined();
    expect(result.current.isPlaceholderData).toBe(false);
  });

  it('rpc lỗi: thẻ lỗi ngay sau MỘT lần gọi, không tự thử lại', async () => {
    rpcMock.mockRejectedValue(new Error('canceling statement due to statement timeout'));
    const { result } = renderHook(() => useT2Section('KET_QUA'), { wrapper: wrapper() });
    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(rpcMock).toHaveBeenCalledTimes(1);
    expect(result.current.data).toBeUndefined();
  });
});
