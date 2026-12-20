// #1234 (Ra soát): buổi hôm nay gọi riêng, không bị trần số dòng của 13 ngày trước cắt mất.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { afterEach, expect, it, vi } from 'vitest';
import { vnDayBounds } from '../../lib/vnDay';
import { TeacherTodayPage } from './TeacherTodayPage';

const calls = vi.hoisted(() => [] as { p_from?: string; p_to?: string }[]);
vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  rpc: (_db: unknown, name: string, args: { p_from?: string; p_to?: string }) => {
    if (name === 'teacher_home_overview')
      return Promise.resolve({
        attendance_rate: 90.6,
        attendance_days: 1,
        homework_rate: null,
        homework_weeks: 0,
        review_avg: null,
        review_delta: null,
        trend: [],
      });
    if (name !== 'teacher_my_sessions') return new Promise(() => undefined);
    calls.push(args);
    const today = args.p_from === args.p_to;
    return Promise.resolve({
      total: today ? 1 : 500,
      rows: today
        ? [
            {
              session_id: 'h',
              class_id: 'c',
              class_code: 'LOP-GIA-HOM-NAY',
              subject_name: 'Toán',
              session_no: 1,
              session_date: args.p_from,
              start_time: '18:00:00',
              end_time: '19:30:00',
              type_code: 'CHINH',
              status_code: 'DA_CHOT',
              my_role: 'GIAO_VIEN',
              has_content: false,
              deadline_at: new Date().toISOString(),
              pending_reason: null,
            },
          ]
        : [],
    });
  },
}));
vi.mock('../../lib/auth/authContext', () => ({ useAuth: () => ({ claims: null }) }));
vi.mock('./HomeNotices', () => ({ HomeNotices: () => null }));

afterEach(cleanup);

it('13 ngày trước quá trần số dòng thì buổi hôm nay vẫn đủ', async () => {
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter>
        <TeacherTodayPage />
      </MemoryRouter>
    </QueryClientProvider>,
  );
  expect(await screen.findByRole('link', { name: 'Vào lớp' })).toBeTruthy();
  const today = vnDayBounds().dateKey;
  expect(calls.some((c) => c.p_from === today && c.p_to === today)).toBe(true);
  expect(calls.some((c) => c.p_to !== undefined && c.p_to < today)).toBe(true);
});

it('S01: phần trăm làm tròn số nguyên, Truy cập nhanh giữ lối vào chấm bài', async () => {
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter>
        <TeacherTodayPage />
      </MemoryRouter>
    </QueryClientProvider>,
  );
  expect(await screen.findByText('91%')).toBeTruthy();
  const quick = screen.getByRole('region', { name: 'Truy cập nhanh' });
  expect([...quick.querySelectorAll('a')].map((a) => a.textContent)).toEqual([
    'Lịch dạy',
    'Việc nợ',
    'Bài tập cần chấm',
  ]);
});
