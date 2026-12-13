// Chuông ở cổng Giáo viên (#1234, Tester): đích ngoài cổng chỉ đánh dấu đã đọc, không đi tới.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter, useLocation } from 'react-router';
import { afterEach, expect, it, vi } from 'vitest';
import { ToastProvider } from '../ui/Toast';
import { NotificationBell } from './NotificationBell';

const read = vi.hoisted(() => vi.fn(() => Promise.resolve(1)));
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
          entity_type: 'LEAD',
          entity_id: 'l1',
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
