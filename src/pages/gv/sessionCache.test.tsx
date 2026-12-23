// E-30-30: lưu nội dung có thể làm buổi tự Done, nên mọi dữ liệu giữ trạng thái buổi phải làm mới ngay, không đợi tải lại trang.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { act, cleanup, renderHook } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, expect, it, vi } from 'vitest';
import { useSaveSessionContent } from './useSessionContent';

const db = {};
vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  useDb: () => db,
  rpc: () => Promise.resolve(1),
}));

afterEach(cleanup);

it('lưu nội dung thì màn chấm, bảng điểm danh, BTVN, điểm kiểm tra của buổi đều phải tải lại', async () => {
  const client = new QueryClient();
  const keys = [
    'gv-session-overview',
    'gv-review-sheet',
    'gv-attendance',
    'gv-homework-sheet',
    'gv-exam-sheet',
    'gv-session-export',
  ].map((name) => [name, 's1']);
  for (const key of [...keys, ['gv-review-sheet', 'khac']]) client.setQueryData(key, {});
  const { result } = renderHook(() => useSaveSessionContent('s1'), {
    wrapper: ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    ),
  });
  await act(() => result.current.mutateAsync({ lines: ['Nội dung'], homework: '', version: 0 }));
  for (const key of keys)
    expect([key[0], client.getQueryState(key)?.isInvalidated]).toEqual([key[0], true]);
  // Buổi khác không bị đụng.
  expect(client.getQueryState(['gv-review-sheet', 'khac'])?.isInvalidated).toBe(false);
});
