// Hỗ trợ cổng Giáo viên, kiểu Kanban (khung GV2-06): mã yêu cầu mở được (R-GV-25) là đường dẫn sang chi tiết.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { afterEach, expect, it, vi } from 'vitest';
import { TeacherTicketsPage } from './TeacherTicketsPage';

const row = (id: string, code: string, can_open: boolean) => ({
  id,
  code,
  title: `Yêu cầu giả ${code}`,
  ticket_type: 'GV',
  status_code: 'MOI',
  priority_code: 'THUONG',
  sla_state: 'KHONG',
  created_at: '2026-11-30T10:00:00+07:00',
  can_open,
});

const rpcMock = vi.hoisted(() => vi.fn());

vi.mock('./useCatalogOptions', () => ({ useCatalogOptions: () => [] }));
vi.mock('./useTicketPriorities', () => ({ useTicketPriorityNames: () => (c: string) => c }));
vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  useIntSetting: () => 50,
  rpc: (...args: unknown[]): Promise<unknown> => rpcMock(...args) as Promise<unknown>,
}));

afterEach(() => {
  rpcMock.mockReset();
});

function serve() {
  rpcMock.mockResolvedValue({
    total: 2,
    rows: [row('t1', 'TK-GIA-1', true), row('t2', 'TK-GIA-2', false)],
    status_counts: { MOI: 2 },
  });
}

afterEach(cleanup);

it('Kanban: yêu cầu mở được là đường dẫn, yêu cầu của người khác chỉ là chữ', async () => {
  serve();
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter>
        <TeacherTicketsPage />
      </MemoryRouter>
    </QueryClientProvider>,
  );
  fireEvent.click(await screen.findByRole('button', { name: 'Kanban' }));
  const board = await screen.findByRole('region', { name: 'Kanban yêu cầu' });
  const link = await vi.waitFor(() => {
    const found = [...board.querySelectorAll('a')].find((a) => a.textContent === 'TK-GIA-1');
    expect(found).toBeDefined();
    return found!;
  });
  expect(link.getAttribute('href')).toBe('/gv/ho-tro/t1');
  expect(board.textContent).toContain('TK-GIA-2');
  expect([...board.querySelectorAll('a')].some((a) => a.textContent === 'TK-GIA-2')).toBe(false);
});

it('mở từ Chi tiết lớp (?lop=): máy chủ nhận p_class_id của lớp đó', async () => {
  serve();
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter initialEntries={['/gv/ho-tro?lop=lop-1']}>
        <TeacherTicketsPage />
      </MemoryRouter>
    </QueryClientProvider>,
  );
  await vi.waitFor(() => {
    const calls = rpcMock.mock.calls.filter((c) => c[1] === 'teacher_ticket_list');
    expect(calls.length).toBeGreaterThan(0);
    expect((calls[0]?.[2] as { p_class_id?: string }).p_class_id).toBe('lop-1');
  });
});
