// Tester 19:00: nhóm «Tuần test» đang mở, đổi bộ lọc ngày thì lần tải lại phải dùng phần giao với bộ lọc MỚI (hook thật useLeafRows).
import { act, renderHook, waitFor } from '@testing-library/react';
import { afterEach, expect, it, vi } from 'vitest';
import { useLeafRows } from '../lead/useLeadData';
import { mergeTestFilters, testGroupFilter } from './testFilters';

const rpc = vi.fn();
vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  rpc: (...args: unknown[]) => rpc(...args) as unknown,
  useDb: () => ({}),
}));

afterEach(() => rpc.mockReset());

const DECEMBER = { from: '2026-11-30T17:00:00.000Z', to: '2026-12-31T17:00:00.000Z' };
const NOVEMBER = { from: '2026-10-31T17:00:00.000Z', to: '2026-11-30T17:00:00.000Z' };
const onError = () => undefined;

it('mở tuần 30/11 khi lọc tháng 12 rồi đổi sang tháng 11: lần gọi sau chỉ còn ngày 30/11', async () => {
  rpc.mockResolvedValue({ total: 0, rows: [] });
  const { result, rerender } = renderHook(
    ({ base, key }: { base: Record<string, unknown>; key: string }) =>
      useLeafRows(
        base,
        'time_asc',
        50,
        key,
        onError,
        'list_student_tests',
        undefined,
        mergeTestFilters,
      ),
    { initialProps: { base: DECEMBER, key: 'thang-12' } },
  );
  act(() =>
    result.current.toggle(
      'g:test_at=2026-11-30',
      testGroupFilter('test_at', '2026-11-30', { test_at: 'tuan' }) ?? {},
      true,
    ),
  );
  await waitFor(() => expect(rpc).toHaveBeenCalledTimes(1));
  expect(rpc.mock.calls[0]?.[2]).toMatchObject({
    p_filters: { from: '2026-11-30T17:00:00.000Z', to: '2026-12-06T17:00:00.000Z' },
  });
  rerender({ base: NOVEMBER, key: 'thang-11' });
  await waitFor(() => expect(rpc).toHaveBeenCalledTimes(2));
  expect(rpc.mock.calls[1]?.[2]).toMatchObject({
    p_filters: { from: '2026-11-29T17:00:00.000Z', to: '2026-11-30T17:00:00.000Z' },
  });
});

it('màn khác (không truyền hàm ghép): nhóm ghi đè như cũ', async () => {
  rpc.mockResolvedValue({ total: 0, rows: [] });
  const { result } = renderHook(() =>
    useLeafRows({ stage: ['L1'], q: 'a' }, null, 50, 'k', onError, 'list_leads'),
  );
  act(() => result.current.toggle('g', { stage: ['L2'] }, true));
  await waitFor(() => expect(rpc).toHaveBeenCalledTimes(1));
  expect(rpc.mock.calls[0]?.[2]).toEqual({
    p_filters: { stage: ['L2'], q: 'a' },
    p_limit: 50,
    p_offset: 0,
  });
});
