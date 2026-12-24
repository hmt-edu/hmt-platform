import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { describe, expect, it, vi } from 'vitest';

const seen = vi.hoisted(() => ({ calls: [] as unknown[], tier: 't1' }));
vi.mock('../../../../lib/db', () => ({
  useDb: () => ({}),
  rpc: (_s: unknown, fn: string, args: unknown) => {
    seen.calls.push({ fn, args });
    return Promise.resolve({ series: [], staff: [] });
  },
}));
vi.mock('../../reportContext', () => ({
  useReport: () => ({
    tier: seen.tier,
    period: { to: '2026-12-31' },
    branch: { id: 'b4', code: 'CS4', name: 'Cơ sở giả', slot: 4 },
    refreshKey: 0,
  }),
}));

const { useRenewPreview } = await import('./useRenewPreview');

const wrap = ({ children }: { children: ReactNode }) => (
  <QueryClientProvider client={new QueryClient()}>{children}</QueryClientProvider>
);

describe('Màn Tái tục T+2: gọi số theo loại báo cáo (khung menu chạy ở cả hai tầng)', () => {
  it('Tổng quan công ty: gọi T1, không gửi cơ sở (cộng dồn mọi cơ sở trong phạm vi)', async () => {
    seen.calls = [];
    seen.tier = 't1';
    renderHook(() => useRenewPreview(), { wrapper: wrap });
    await waitFor(() => expect(seen.calls.length).toBe(1));
    expect(seen.calls[0]).toEqual({
      fn: 'report_renew_preview',
      args: { p_tier: 'T1', p_branch: null, p_to: '2026-12-31' },
    });
  });
  it('Chi tiết cơ sở: gọi T2 với cơ sở đang chọn', async () => {
    seen.calls = [];
    seen.tier = 't2';
    renderHook(() => useRenewPreview(), { wrapper: wrap });
    await waitFor(() => expect(seen.calls.length).toBe(1));
    expect(seen.calls[0]).toEqual({
      fn: 'report_renew_preview',
      args: { p_tier: 'T2', p_branch: 'b4', p_to: '2026-12-31' },
    });
  });
});
