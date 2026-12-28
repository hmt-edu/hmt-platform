import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { matchesSearch } from './scheduleListLogic';
import type { MySession } from './todayLogic';
import { useStudentSearch } from './useStudentSearch';

type St = { rpc: ReturnType<typeof vi.fn> };
const st = vi.hoisted((): St => ({ rpc: vi.fn() }));
vi.mock('../../lib/db', () => ({ useDb: () => ({}), rpc: st.rpc }));
vi.mock('../../lib/useDebounced', () => ({ useDebounced: <T,>(v: T) => v }));

const row = (id: string, code: string) =>
  ({ session_id: id, class_code: code, subject_name: 'Toán' }) as unknown as MySession;
const s1 = row('s1', 'T8A');
const s2 = row('s2', 'T8B');
const rows = [s1, s2];

function wrap() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
}

describe('useStudentSearch: ô tìm Lịch dạy theo tên học sinh (mig 1133)', () => {
  beforeEach(() => st.rpc.mockReset());

  it('buổi có em trùng tên thì khớp ô tìm; buổi khác không', async () => {
    st.rpc.mockResolvedValue(['s2']);
    const { result } = renderHook(() => useStudentSearch(rows, 'Ánh'), { wrapper: wrap() });
    await waitFor(() => expect(matchesSearch(result.current(s2), 'Ánh')).toBe(true));
    expect(matchesSearch(result.current(s1), 'Ánh')).toBe(false);
    expect(st.rpc).toHaveBeenCalledWith({}, 'teacher_sessions_by_student', {
      p_session_ids: ['s1', 's2'],
      p_q: 'Ánh',
    });
  });

  it('một chữ thì không hỏi máy chủ, vẫn lọc theo môn, mã lớp', () => {
    const { result } = renderHook(() => useStudentSearch(rows, 'B'), { wrapper: wrap() });
    expect(st.rpc).not.toHaveBeenCalled();
    expect(matchesSearch(result.current(s2), 'B')).toBe(true);
    expect(matchesSearch(result.current(s1), 'B')).toBe(false);
  });

  it('ô tìm trống không hỏi máy chủ', () => {
    renderHook(() => useStudentSearch(rows, '  '), { wrapper: wrap() });
    expect(st.rpc).not.toHaveBeenCalled();
  });
});
