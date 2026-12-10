// Đang mở màn Buổi dạy ở «Đến giờ» thì tự chuyển sang «Sắp hết hạn» khi máy chủ báo (#1236, Tester 23:55).
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { act, cleanup, render, screen } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router';
import { afterEach, expect, it, vi } from 'vitest';
import { SessionOverviewPage } from './SessionOverviewPage';

const server = vi.hoisted(() => ({ state: 'DEN_GIO', left: 700 }));
vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  rpc: (_db: unknown, name: string) => {
    if (name === 'session_attendance_clock')
      return Promise.resolve({
        state: server.state,
        seconds_left: server.left,
        attendance_done: 0,
        attendance_total: 1,
      });
    if (name === 'teacher_attendance_sheet') return Promise.resolve({ statuses: [], students: [] });
    return Promise.resolve({
      session_id: 'g',
      status_code: 'DA_CHOT',
      class_code: 'LOP-GIA',
      subject_name: 'Toán',
      session_no: 1,
      session_date: '2026-12-10',
      start_time: '18:00:00',
      end_time: '19:30:00',
      lines: [],
    });
  },
}));

afterEach(() => {
  cleanup();
  vi.useRealTimers();
});

it('hỏi lại máy chủ định kỳ nên đổi sang «Sắp hết hạn» khi chưa đóng màn', async () => {
  vi.useFakeTimers({ shouldAdvanceTime: true });
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter initialEntries={['/gv/buoi/g']}>
        <Routes>
          <Route path="/gv/buoi/:sessionId" element={<SessionOverviewPage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  );
  expect(await screen.findByText('Đến giờ lên lớp')).toBeTruthy();
  server.state = 'SAP_HET_HAN';
  server.left = 590;
  await act(async () => {
    await vi.advanceTimersByTimeAsync(16_000);
  });
  expect(await screen.findByText('Sắp hết hạn')).toBeTruthy();
});
