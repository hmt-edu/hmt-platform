// Việc đêm 30/11 mục 3: màn cổng Giáo viên tải lỗi thì có nút Thử lại; lỗi nghiệp vụ ở khối phụ thì ẩn khối.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { ReactElement } from 'react';
import { MemoryRouter, Route, Routes } from 'react-router';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { HomeMyTickets } from './HomeMyTickets';
import { HomeWeek } from './HomeWeek';
import { TeacherTicketDetailPage } from './TeacherTicketDetailPage';

const server = vi.hoisted(() => ({ calls: 0, code: 'HMT_LOI' }));
const db = {};

vi.mock('../../lib/db', async (original) => {
  const real = await original<typeof import('../../lib/db')>();
  return {
    ...real,
    useDb: () => db,
    rpc: () => {
      server.calls += 1;
      return Promise.reject(new real.HmtError(server.code, 'Lỗi giả'));
    },
  };
});
vi.mock('../../ui/toastContext', () => ({ useToast: () => () => undefined }));

beforeEach(() => {
  server.calls = 0;
  server.code = 'HMT_LOI';
});
afterEach(cleanup);

function show(element: ReactElement, path = '/', at = '/') {
  render(
    <QueryClientProvider
      client={new QueryClient({ defaultOptions: { queries: { retry: false } } })}
    >
      <MemoryRouter initialEntries={[at]}>
        <Routes>
          <Route path={path} element={element} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  );
}

it.each([
  ['Tuần này', <HomeWeek key="w" todayKey="2026-11-30" />],
  ['Yêu cầu của tôi', <HomeMyTickets key="t" />],
])('khối «%s»: lỗi mạng thì báo và Thử lại gọi lại máy chủ', async (title, element) => {
  show(element);
  fireEvent.click(await screen.findByRole('button', { name: 'Thử lại' }));
  expect(screen.getByText(new RegExp(`Chưa tải được khối «${title}»`))).toBeTruthy();
  await waitFor(() => expect(server.calls).toBe(2));
});

it('khối phụ: lỗi nghiệp vụ (phân hệ chưa bật) thì ẩn', async () => {
  server.code = 'HMT_TINH_NANG_TAT';
  show(<HomeMyTickets />);
  await waitFor(() => expect(server.calls).toBe(1));
  expect(screen.queryByRole('button', { name: 'Thử lại' })).toBeNull();
});

it('Chi tiết yêu cầu: tải lỗi có Thử lại; không tìm thấy thì chỉ có đường về', async () => {
  show(<TeacherTicketDetailPage />, '/gv/ho-tro/:ticketId', '/gv/ho-tro/t1');
  fireEvent.click(await screen.findByRole('button', { name: 'Thử lại' }));
  await waitFor(() => expect(server.calls).toBe(2));
  cleanup();
  server.code = 'HMT_KHONG_TIM_THAY';
  show(<TeacherTicketDetailPage />, '/gv/ho-tro/:ticketId', '/gv/ho-tro/t1');
  expect(await screen.findByRole('link', { name: 'Về Hỗ trợ' })).toBeTruthy();
  expect(screen.queryByRole('button', { name: 'Thử lại' })).toBeNull();
});
