// E-30-16: mở màn Buổi dạy thì các lời gọi đi cùng lúc, không đợi phần đầu buổi trả về.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, render, waitFor } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router';
import { afterEach, expect, it, vi } from 'vitest';
import { SessionOverviewPage } from './SessionOverviewPage';

const calls: string[] = [];
const db = {};

vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  useDb: () => db,
  // Không lời gọi nào trả lời: lời gọi nào đã đi là đi mà không đợi lời gọi khác.
  rpc: (_db: unknown, name: string) => {
    calls.push(name);
    return new Promise(() => undefined);
  },
}));

afterEach(cleanup);

it('gọi phần đầu buổi, bảng điểm danh và đồng hồ song song', async () => {
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter initialEntries={['/gv/buoi/buoi-gia']}>
        <Routes>
          <Route path="/gv/buoi/:sessionId" element={<SessionOverviewPage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  );
  await waitFor(() =>
    expect([...calls].sort()).toEqual([
      'session_attendance_clock',
      'session_overview',
      'teacher_attendance_sheet',
    ]),
  );
});
