// Gọi sớm số của Báo cáo KD (Chat 11:46 28/12): khung gọi bốn phần khi được xem; màn dùng lại đúng lượt đó, không gọi lần hai.
// Dữ liệu giả, không gọi DB thật.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { usePrefetchReport } from './reportPrefetch';
import { useT2Section } from './t2/useT2Data';

const rpcMock = vi.hoisted(() => vi.fn<(...args: unknown[]) => Promise<unknown>>());
vi.mock('../../lib/db', () => ({
  useDb: () => ({}),
  rpc: (...args: unknown[]) => rpcMock(...args),
}));
vi.mock('./reportContext', () => ({
  useReport: () => ({
    period: { from: '2026-12-01', to: '2026-12-28' },
    cmp: 'prev',
    branch: { id: 'b-gia', code: 'CS-GIA', name: 'Cơ sở giả', slot: 1 },
    refreshKey: 0,
  }),
}));

const base = {
  period: { from: '2026-12-01', to: '2026-12-28' },
  cmp: 'prev' as const,
  refreshKey: 0,
};

function setup() {
  // staleTime như app (src/lib/query.ts): số vừa về coi là mới, màn không gọi lại.
  const client = new QueryClient({ defaultOptions: { queries: { staleTime: 60_000 } } }); // allow-number: như app
  const wrapper = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
  return { client, wrapper };
}
const tiers = () =>
  rpcMock.mock.calls.map((c) => (c[2] as { p_tier: string; p_section: string }).p_tier);

describe('Báo cáo KD: khung gọi sớm report_business', () => {
  beforeEach(() => {
    rpcMock.mockReset();
    rpcMock.mockResolvedValue({ meta: {}, metrics: {} });
  });

  it('Tổng quan công ty, được xem: gọi đủ bốn phần T1 ngay', async () => {
    const { wrapper } = setup();
    renderHook(
      () =>
        usePrefetchReport({ tier: 't1', screen: null, allowed: true, base, branchId: undefined }),
      { wrapper },
    );
    await waitFor(() => expect(rpcMock).toHaveBeenCalledTimes(4));
    expect(tiers()).toEqual(['T1', 'T1', 'T1', 'T1']);
    expect(rpcMock.mock.calls.map((c) => (c[2] as { p_section: string }).p_section)).toEqual([
      'KET_QUA',
      'TUYEN_SINH',
      'TAI_TUC',
      'LOP',
    ]);
  });

  it('chặn: không có quyền xem thì không gọi sớm', async () => {
    const { wrapper } = setup();
    renderHook(
      () =>
        usePrefetchReport({ tier: 't1', screen: null, allowed: false, base, branchId: undefined }),
      { wrapper },
    );
    await new Promise((r) => setTimeout(r, 20)); // allow-number: chờ hiệu ứng chạy
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it('chặn: màn bổ sung (Doanh số…) và Chi tiết cơ sở chưa có cơ sở thì không gọi sớm', async () => {
    const { wrapper } = setup();
    renderHook(
      () =>
        usePrefetchReport({
          tier: 't2',
          screen: 'doanh-so',
          allowed: true,
          base,
          branchId: 'b-gia',
        }),
      { wrapper },
    );
    renderHook(
      () =>
        usePrefetchReport({ tier: 't2', screen: null, allowed: true, base, branchId: undefined }),
      { wrapper },
    );
    await new Promise((r) => setTimeout(r, 20)); // allow-number: chờ hiệu ứng chạy
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it('Chi tiết cơ sở: màn dùng lại số khung đã gọi, mỗi phần chỉ MỘT lần gọi', async () => {
    const { wrapper } = setup();
    renderHook(
      () => usePrefetchReport({ tier: 't2', screen: null, allowed: true, base, branchId: 'b-gia' }),
      { wrapper },
    );
    await waitFor(() => expect(rpcMock).toHaveBeenCalledTimes(4));
    const { result } = renderHook(() => useT2Section('TAI_TUC'), { wrapper });
    await waitFor(() => expect(result.current.data).toBeDefined());
    expect(rpcMock).toHaveBeenCalledTimes(4);
    expect(tiers()).toEqual(['T2', 'T2', 'T2', 'T2']);
  });
});
