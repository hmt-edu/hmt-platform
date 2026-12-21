// Màn Buổi dạy, buổi đã Hoàn thành: buổi Kiểm tra dẫn tới điểm kiểm tra, không ghi «nhận xét» (10.16, Ra soát 11:49 21/12).
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, render, screen } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router';
import { afterEach, expect, it, vi } from 'vitest';
import { SessionOverviewPage } from './SessionOverviewPage';

vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  rpc: (_db: unknown, name: string) => {
    if (name === 'session_attendance_clock')
      return Promise.resolve({
        state: null,
        seconds_left: 0,
        attendance_done: 3,
        attendance_total: 3,
      });
    if (name === 'teacher_attendance_sheet') return Promise.resolve({ statuses: [], students: [] });
    return Promise.resolve({ ...base, ...extra.value });
  },
}));

const extra: { value: Record<string, unknown> } = { value: {} };
const base = {
  session_id: 'g',
  status_code: 'DONE',
  class_code: 'LOP-GIA',
  subject_name: 'Toán',
  session_no: 5,
  total_sessions: 24,
  session_date: '2026-12-10',
  start_time: '18:00:00',
  end_time: '19:30:00',
  lines: [],
  prev_session_no: 4,
  prev_lines: [],
  prev_homework_state: null,
  homework_done: 0,
  homework_present: 0,
  teacher_name: 'Thầy Giả',
  branch_name: 'Cơ sở giả',
  room_name: '201',
};

afterEach(() => {
  cleanup();
  extra.value = {};
});

function show() {
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter initialEntries={['/gv/buoi/g']}>
        <Routes>
          <Route path="/gv/buoi/:sessionId" element={<SessionOverviewPage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  );
}

it('buổi Kiểm tra đã Hoàn thành: nút «Xem điểm kiểm tra» sang màn chấm kiểm tra, chữ ghi «điểm kiểm tra»', async () => {
  extra.value = { review_form: 'DIEM' };
  show();
  const link = await screen.findByRole('link', { name: 'Xem điểm kiểm tra' });
  expect(link.getAttribute('href')).toBe('/gv/buoi/g/cham-kiem-tra');
  expect(screen.queryByRole('link', { name: 'Xem nhận xét' })).toBeNull();
  expect(
    screen.getByText('Muốn sửa điểm danh hoặc điểm kiểm tra thì gửi ticket ở màn của bước đó.'),
  ).toBeTruthy();
});

it('buổi thường đã Hoàn thành: giữ «Xem nhận xét» và chữ «nhận xét»', async () => {
  show();
  const link = await screen.findByRole('link', { name: 'Xem nhận xét' });
  expect(link.getAttribute('href')).toBe('/gv/buoi/g/cham-nhan-xet');
  expect(
    screen.getByText('Muốn sửa điểm danh hoặc nhận xét thì gửi ticket ở màn của bước đó.'),
  ).toBeTruthy();
});
