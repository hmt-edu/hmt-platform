// Code E 17:21 (#1994): ô Vai nhận lấy cả bảng vai, có cả Học sinh, Phụ huynh. Chỉ lấy vai nhân sự (cổng CRM, Giáo viên).
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { expect, it, vi } from 'vitest';

const seen = vi.hoisted(() => ({ overlaps: [] as { col: string; value: unknown }[] }));

vi.mock('../../lib/db', async (orig) => {
  const chain = {
    select: () => chain,
    eq: () => chain,
    overlaps: (col: string, value: unknown) => {
      seen.overlaps.push({ col, value });
      return chain;
    },
    order: () =>
      Promise.resolve({ data: [{ code: 'SALES', name: 'Tư vấn tuyển sinh' }], error: null }),
  };
  return {
    ...(await orig<typeof import('../../lib/db')>()),
    useDb: () => ({ schema: () => ({ from: () => chain }) }),
  };
});

const { useNotificationOptions } = await import('./notificationConfig');

it('Vai nhận chỉ gồm vai nhân sự: hỏi bảng vai theo cổng crm, gv (không Học sinh, Phụ huynh)', async () => {
  const client = new QueryClient();
  const wrapper = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
  const { result } = renderHook(() => useNotificationOptions(), { wrapper });
  await waitFor(() => expect(result.current.isSuccess).toBe(true));
  expect(seen.overlaps).toEqual([{ col: 'portals', value: ['crm', 'gv'] }]);
});
