// Chuông ở cổng Giáo viên (#1234, Tester): đích ngoài cổng chỉ đánh dấu đã đọc, không đi tới.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter, useLocation } from 'react-router';
import { afterEach, expect, it, vi } from 'vitest';
import { ToastProvider } from '../ui/Toast';
import { NotificationBell } from './NotificationBell';

const read = vi.hoisted(() => vi.fn(() => Promise.resolve(1)));
const row = vi.hoisted(() => ({ entity_type: 'LEAD', entity_id: 'l1' }));
const db = vi.hoisted(() => {
  const chain = {
    select: () => chain,
    order: () => chain,
    limit: () => chain,
    is: () => Promise.resolve({ count: 1, error: null }),
  };
  return { schema: () => ({ from: () => chain }) };
});

vi.mock('../lib/db', async (original) => ({
  ...(await original<typeof import('../lib/db')>()),
  useDb: () => db,
  rpc: read,
  useIntSetting: () => 50,
  fetchRows: () =>
    Promise.resolve({
      rows: [
        {
          id: 'n1',
          kind: 'X',
          title: 'Phiếu giả ở CRM',
          entity_type: row.entity_type,
          entity_id: row.entity_id,
          actor_id: null,
          read_at: null,
          created_at: new Date().toISOString(),
        },
      ],
    }),
}));

afterEach(cleanup);

function Where() {
  return <p data-testid="noi">{useLocation().pathname}</p>;
}

it.each([
  ['/gv', '/gv'],
  [undefined, '/crm/lead/l1'],
])('within=%s thì bấm thông báo CRM dẫn tới %s', async (within, at) => {
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter initialEntries={['/gv']}>
        <ToastProvider>
          <NotificationBell within={within} />
          <Where />
        </ToastProvider>
      </MemoryRouter>
    </QueryClientProvider>,
  );
  fireEvent.click(screen.getByRole('button', { name: /^Thông báo/ }));
  fireEvent.click(await screen.findByRole('button', { name: /Phiếu giả ở CRM/ }));
  await waitFor(() => expect(screen.getByTestId('noi').textContent).toBe(at));
  expect(read).toHaveBeenCalled();
  read.mockClear();
});

// #1639 (Tester 23:43): khung Báo cáo gắn chuông with within="/crm" thì thông báo lớp (CLASS) ra đích /gv và báo
// «không có màn riêng trong cổng Giáo viên». Ngoài cổng Giáo viên, chuông không truyền within: không có câu đó.
it('ngoài cổng Giáo viên (không within): thông báo lớp không báo «cổng Giáo viên»', async () => {
  row.entity_type = 'CLASS';
  row.entity_id = 'c1';
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter initialEntries={['/crm/bao-cao-kd/tong-quan']}>
        <ToastProvider>
          <NotificationBell />
          <Where />
        </ToastProvider>
      </MemoryRouter>
    </QueryClientProvider>,
  );
  fireEvent.click(screen.getByRole('button', { name: /^Thông báo/ }));
  fireEvent.click(await screen.findByRole('button', { name: /Phiếu giả ở CRM/ }));
  await waitFor(() => expect(read).toHaveBeenCalled());
  expect(screen.queryByText(/cổng Giáo viên/)).toBeNull();
  expect(screen.getByTestId('noi').textContent).not.toMatch(/^\/gv/);
  row.entity_type = 'LEAD';
  row.entity_id = 'l1';
  read.mockClear();
});
