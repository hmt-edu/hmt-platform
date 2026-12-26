// Chat 10:08 26/12 (Tổng quan công ty tải chậm): tham số ngưỡng đọc trong MỘT lần gọi get_settings_numeric (mig 1119), không 10 lần riêng. Dữ liệu giả.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { describe, expect, it, vi } from 'vitest';
import { THRESHOLD_KEYS, toThresholds, useThresholds } from './data';

const rpcMock = vi.hoisted(() => vi.fn<(...args: unknown[]) => Promise<unknown>>());

vi.mock('../../../lib/db', () => ({
  useDb: () => ({}),
  rpc: (...args: unknown[]) => rpcMock(...args),
}));

describe('Báo cáo KD › Tổng quan: tham số ngưỡng', () => {
  it('một lần gọi get_settings_numeric với đủ khoá ngưỡng', async () => {
    rpcMock.mockResolvedValue({ bc_min_sample: 20, bc_dropout_bad_pct: '7.5' });
    const client = new QueryClient();
    const wrapper = ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
    const { result } = renderHook(() => useThresholds(), { wrapper });
    await waitFor(() => expect(result.current.bc_min_sample).toBe(20));
    expect(result.current.bc_dropout_bad_pct).toBe(7.5);
    expect(rpcMock).toHaveBeenCalledTimes(1);
    expect(rpcMock.mock.calls[0]?.[1]).toBe('get_settings_numeric');
    expect(rpcMock.mock.calls[0]?.[2]).toEqual({ p_keys: [...THRESHOLD_KEYS] });
  });

  it('khoá thiếu hoặc không phải số thì bỏ vạch', () => {
    expect(
      toThresholds({ bc_min_sample: null, bc_fill_low_pct: 'x', bc_fill_high_pct: 90 }),
    ).toEqual({
      bc_fill_high_pct: 90,
    });
    expect(toThresholds(undefined)).toEqual({});
  });
});
