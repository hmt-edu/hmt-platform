// Màn Buổi dạy: «Buổi trước», «BTVN cần chấm», tổng số buổi (mig 825).
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, render, screen } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router';
import { afterEach, expect, it, vi } from 'vitest';
import { SessionOverviewPage } from './SessionOverviewPage';

vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  rpc: (_db: unknown, name: string) => {
    if (name === 'session_attendance_clock') return new Promise(() => undefined);
    if (name === 'teacher_attendance_sheet') return Promise.resolve({ statuses: [], students: [] });
    return Promise.resolve({ ...base, ...extra.value });
  },
}));

const extra: { value: Record<string, unknown> } = { value: {} };
const base = {
  session_id: 'g',
  status_code: 'DA_CHOT',
  class_code: 'LOP-GIA',
  subject_name: 'Toán',
  session_no: 16,
  total_sessions: 24,
  session_date: '2026-12-10',
  start_time: '18:00:00',
  end_time: '19:30:00',
  lines: [],
  prev_session_no: 15,
  prev_lines: ['Ôn tập giả', 'Luyện tập giả'],
  prev_homework_text: 'Bài giả 1 đến 3',
  prev_homework_state: 'CAN_CHAM',
  homework_done: 0,
  homework_present: 5,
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

it('hiện tổng số buổi, nội dung buổi trước và bài cần chấm', async () => {
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter initialEntries={['/gv/buoi/g']}>
        <Routes>
          <Route path="/gv/buoi/:sessionId" element={<SessionOverviewPage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  );
  expect(await screen.findByText('LOP-GIA · Buổi 16 / 24')).toBeTruthy();
  expect(screen.getByText('Buổi trước (Buổi 15)')).toBeTruthy();
  expect(screen.getByText('Ôn tập giả · Luyện tập giả')).toBeTruthy();
  expect(screen.getByText('Bài giả 1 đến 3 (giao ở Buổi 15) · đã chấm 0/5 em')).toBeTruthy();
});

it('tên buổi dùng gạch ngang, giáo viên ghi «(giáo viên chính)», phòng có cơ sở đứng trước (artifact S03)', async () => {
  show();
  expect(await screen.findByText('Thầy Giả (giáo viên chính)')).toBeTruthy();
  expect(screen.getByText('Toán – Buổi 16')).toBeTruthy();
  expect(screen.getByText('Cơ sở giả · Phòng 201')).toBeTruthy();
});

it('buổi đầu lớp không có buổi trước: ẩn cả dòng «Buổi trước»', async () => {
  extra.value = { session_no: 1, prev_session_no: null, prev_lines: [], prev_homework_state: null };
  show();
  expect(await screen.findByText('LOP-GIA · Buổi 1 / 24')).toBeTruthy();
  expect(screen.queryByText(/^Buổi trước/)).toBeNull();
});

it('buổi trước chưa ghi nội dung: vẫn hiện dòng, nói rõ chưa ghi', async () => {
  extra.value = { prev_lines: [] };
  show();
  expect(await screen.findByText('Buổi trước (Buổi 15)')).toBeTruthy();
  expect(screen.getByText('Chưa ghi nội dung')).toBeTruthy();
});
