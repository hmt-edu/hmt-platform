// Hồ sơ 360 gọi sớm các khối phụ từ id trên URL (Chat 13:51 28/12): đủ ba lệnh song song, theo quyền; khối dùng lại, không gọi lặp.
// Dữ liệu giả, không gọi DB thật.
import { QueryClient, QueryClientProvider, useQuery } from '@tanstack/react-query';
import { renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { chatterQuery } from '../../features/chatter/chatterQuery';
import { usePrefetchStudentRecord } from './studentRecordPrefetch';

const rpcMock = vi.hoisted(() => vi.fn<(...args: unknown[]) => Promise<unknown>>());
const perms = vi.hoisted(() => ({ set: new Set<string>() }));
vi.mock('../../lib/db', () => ({
  useDb: () => ({}),
  rpc: (...args: unknown[]) => rpcMock(...args),
}));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({ can: (m: string, a: string) => perms.set.has(`${m}.${a}`) }),
}));

const ID = 'hs-gia-1';
function setup() {
  const client = new QueryClient({ defaultOptions: { queries: { staleTime: 60_000 } } }); // allow-number: như app
  const wrapper = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
  return wrapper;
}
const names = () => rpcMock.mock.calls.map((c) => c[1] as string).sort();

describe('Hồ sơ 360: gọi sớm khối phụ', () => {
  beforeEach(() => {
    rpcMock.mockReset();
    rpcMock.mockResolvedValue([]);
  });

  it('được xem Học sinh và Lịch hẹn: gọi ngay tóm tắt, ghi chú + lịch sử, lịch sắp tới', async () => {
    perms.set = new Set(['STUDENT.XEM', 'APPOINTMENT.XEM']);
    renderHook(() => usePrefetchStudentRecord(ID), { wrapper: setup() });
    await waitFor(() => expect(rpcMock).toHaveBeenCalledTimes(4));
    expect(names()).toEqual([
      'get_student_summary',
      'list_record_appointments',
      'record_history',
      'record_notes',
    ]);
  });

  it('chặn: không được xem Học sinh thì không gọi sớm gì', async () => {
    perms.set = new Set(['APPOINTMENT.XEM']);
    renderHook(() => usePrefetchStudentRecord(ID), { wrapper: setup() });
    await new Promise((r) => setTimeout(r, 20)); // allow-number: chờ hiệu ứng chạy
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it('chặn: không được xem Lịch hẹn thì không gọi sớm lịch sắp tới', async () => {
    perms.set = new Set(['STUDENT.XEM']);
    renderHook(() => usePrefetchStudentRecord(ID), { wrapper: setup() });
    await waitFor(() => expect(rpcMock).toHaveBeenCalledTimes(3));
    expect(names()).not.toContain('list_record_appointments');
  });

  it('khối Chatter dựng sau dùng lại số đã gọi sớm, không gọi lần hai', async () => {
    perms.set = new Set(['STUDENT.XEM']);
    const wrapper = setup();
    renderHook(() => usePrefetchStudentRecord(ID), { wrapper });
    await waitFor(() => expect(rpcMock).toHaveBeenCalledTimes(3));
    const { result } = renderHook(() => useQuery(chatterQuery({} as never, 'STUDENT', ID)), {
      wrapper,
    });
    await waitFor(() => expect(result.current.data).toBeDefined());
    expect(rpcMock).toHaveBeenCalledTimes(3);
  });

  it('lỗi một khối không chặn các khối khác', async () => {
    perms.set = new Set(['STUDENT.XEM', 'APPOINTMENT.XEM']);
    rpcMock.mockImplementation((_db, name) =>
      name === 'get_student_summary' ? Promise.reject(new Error('lỗi giả')) : Promise.resolve([]),
    );
    renderHook(() => usePrefetchStudentRecord(ID), { wrapper: setup() });
    await waitFor(() => expect(rpcMock).toHaveBeenCalledTimes(4));
  });
});
