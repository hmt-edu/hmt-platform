import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { describe, expect, it, vi } from 'vitest';
import { useVisibleNotes } from './useAttendanceData';

// Trang đầu trả ngay; trang sau treo, như lúc mạng chậm.
const read = vi.fn((ids: string[]) =>
  ids[0] === 's1'
    ? Promise.resolve({
        data: [{ session_id: 's1', student_id: 'e1', ops_visible_note: 'Em đau tay' }],
        error: null,
      })
    : new Promise(() => undefined),
);
const builder = {
  select: () => builder,
  in: (_: string, ids: string[]) => ({ eq: () => ({ not: () => read(ids) }) }),
};
// Bảng nằm ở schema app: gọi thiếu .schema('app') thì không có `from` và bài kiểm trượt (lỗi 404 trên staging).
const db = { schema: (name: string) => (name === 'app' ? { from: () => builder } : null) };

vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  useDb: () => db,
}));

describe('đọc ghi chú gửi giáo viên', () => {
  it('đổi trang: đang tải thì là chưa biết, không lấy ghi chú của trang trước', async () => {
    const client = new QueryClient();
    const wrapper = ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
    const hook = renderHook((ids: string[]) => useVisibleNotes(ids), {
      wrapper,
      initialProps: ['s1'],
    });
    await waitFor(() => expect(hook.result.current.data?.get('s1:e1')).toBe('Em đau tay'));
    hook.rerender(['s2']);
    expect(hook.result.current.data).toBeUndefined();
  });
});
