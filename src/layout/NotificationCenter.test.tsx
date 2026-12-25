// Ô nổi gộp của chuông CRM (Q-197, Chat 13:41): bấm «Mở» đi tới danh sách Thông báo lọc Chưa đọc (/crm/thong-bao?chua-doc=1).
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter, useLocation } from 'react-router';
import { afterEach, expect, it, vi } from 'vitest';
import { ToastProvider } from '../ui/Toast';
import { NotificationBell } from './NotificationBell';
import { NotificationCenter } from './NotificationCenter';

const at = new Date().toISOString();
const item = (id: string) => ({
  id,
  kind: 'CO_HOI_MOI',
  title: `Cơ hội mới ${id}`,
  entity_type: 'OPPORTUNITY',
  entity_id: id,
  ref_kind: null,
  created_at: at,
  play_sound: true,
  sound_code: 'CHUONG',
});

const call = vi.hoisted(() =>
  vi.fn((_db: unknown, fn: string) =>
    Promise.resolve(
      fn === 'notification_poll'
        ? {
            next_since: new Date().toISOString(),
            unread: 2,
            more: false,
            volume: 80,
            mute_until: null,
            items: [item('a'), item('b')],
          }
        : 1,
    ),
  ),
);
const db = vi.hoisted(() => {
  const chain = {
    select: () => chain,
    order: () => chain,
    limit: () => chain,
    eq: () => Promise.resolve({ data: [{ code: 'CO_HOI_MOI', name: 'Cơ hội mới' }], error: null }),
    is: () => Promise.resolve({ count: 2, error: null }),
  };
  return { schema: () => ({ from: () => chain }) };
});

vi.mock('../lib/db', async (original) => ({
  ...(await original<typeof import('../lib/db')>()),
  useDb: () => db,
  rpc: call,
  useIntSetting: () => 50,
  fetchRows: () => Promise.resolve({ rows: [] }),
}));

afterEach(() => {
  cleanup();
  window.localStorage.clear();
});

function Where() {
  const l = useLocation();
  return <p data-testid="noi">{l.pathname + l.search}</p>;
}

it('ô nổi gộp «2 cơ hội mới»: bấm Mở thì tới danh sách Thông báo lọc Chưa đọc', async () => {
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter initialEntries={['/crm']}>
        <ToastProvider>
          <NotificationCenter kindName={(k) => (k === 'CO_HOI_MOI' ? 'Cơ hội mới' : null)}>
            <NotificationBell />
            <Where />
          </NotificationCenter>
        </ToastProvider>
      </MemoryRouter>
    </QueryClientProvider>,
  );
  await screen.findByText('2 cơ hội mới');
  fireEvent.click(screen.getByRole('button', { name: 'Mở' }));
  await vi.waitFor(() =>
    expect(screen.getByTestId('noi').textContent).toBe('/crm/thong-bao?chua-doc=1'),
  );
});
