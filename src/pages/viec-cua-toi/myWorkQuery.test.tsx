// «Việc của tôi» gọi sớm list_my_work ở route (Chat 13:51 28/12): một lệnh, đúng cỡ trang, cơ sở đang xem; màn dùng lại, không gọi lặp.
// Dữ liệu giả, không gọi DB thật.
import { QueryClient, QueryClientProvider, useQuery } from '@tanstack/react-query';
import { render, renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { PrefetchMyWork, myWorkQuery } from './myWorkQuery';

const rpcMock = vi.hoisted(() => vi.fn<(...args: unknown[]) => Promise<unknown>>());
type St = { pageSize: number | null; selected: string; all: boolean };
const st = vi.hoisted((): St => ({ pageSize: 50, selected: 'ALL', all: true }));
vi.mock('../../lib/db', () => ({
  useDb: () => ({}),
  rpc: (...args: unknown[]) => rpcMock(...args),
  useIntSetting: () => st.pageSize,
}));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({ seesAllBranches: st.all, selectedBranch: st.selected }),
}));
vi.mock('../../nav/access', () => ({ ALL_BRANCHES: 'ALL' }));

function setup() {
  const client = new QueryClient({ defaultOptions: { queries: { staleTime: 60_000 } } }); // allow-number: như app
  return ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
}

describe('Việc của tôi: gọi sớm list_my_work', () => {
  beforeEach(() => {
    rpcMock.mockReset();
    rpcMock.mockResolvedValue({ total: 0, cards: [] });
    st.pageSize = 50; // allow-number: cỡ trang giả
    st.selected = 'ALL';
  });

  it('gọi một lệnh trang đầu, cỡ trang theo tham số; màn dùng lại, không gọi lần hai', async () => {
    const wrapper = setup();
    render(<PrefetchMyWork />, { wrapper });
    await waitFor(() => expect(rpcMock).toHaveBeenCalledTimes(1));
    expect(rpcMock.mock.calls[0]?.[2]).toEqual({ p_filters: {}, p_limit: 50, p_offset: 0 });
    const { result } = renderHook(() => useQuery(myWorkQuery({} as never, null, 1, 50)), {
      wrapper,
    });
    await waitFor(() => expect(result.current.data).toBeDefined());
    expect(rpcMock).toHaveBeenCalledTimes(1);
  });

  it('xem một cơ sở: lọc đúng cơ sở đó', async () => {
    st.selected = 'cs-gia';
    render(<PrefetchMyWork />, { wrapper: setup() });
    await waitFor(() => expect(rpcMock).toHaveBeenCalledTimes(1));
    expect(rpcMock.mock.calls[0]?.[2]).toMatchObject({ p_filters: { branch_id: 'cs-gia' } });
  });

  it('chặn: chưa có cỡ trang thì chưa gọi', async () => {
    st.pageSize = null;
    render(<PrefetchMyWork />, { wrapper: setup() });
    await new Promise((r) => setTimeout(r, 20)); // allow-number: chờ hiệu ứng chạy
    expect(rpcMock).not.toHaveBeenCalled();
  });
});
