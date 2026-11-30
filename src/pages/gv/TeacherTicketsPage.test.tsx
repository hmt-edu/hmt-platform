// C-30-29 (anh Trường thử staging 30/11): tab Kanban ở /gv/ho-tro không ra cột nào vì mã ticket trên thẻ
// (TicketCode) tự gọi lại chính nó khi ticket mở được chi tiết. Dữ liệu giả, không phải dữ liệu thật.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { fireEvent, render, screen, within } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { TicketPage, TicketRow } from './ticketLogic';
import { TeacherTicketsPage } from './TeacherTicketsPage';

const rpc = vi.fn();
vi.mock('../../lib/db', () => ({
  rpc: (...args: unknown[]) => rpc(...args) as unknown,
  useDb: () => ({}),
  errorOf: (e: unknown) => ({ message: e instanceof Error ? e.message : 'Lỗi', code: null }),
}));
vi.mock('./useTicketPriorities', () => ({ useTicketPriorityNames: () => (code: string) => code }));

function row(over: Partial<TicketRow>): TicketRow {
  return {
    id: 'id-1',
    code: 'GV-GIA-0001',
    title: 'Máy chiếu giả',
    ticket_type: 'GV',
    category_name: 'Phòng, máy chiếu, mạng',
    status_code: 'MOI',
    class_code: 'LOP-GIA-01',
    student_name: null,
    created_at: '2026-11-30T10:00:00Z',
    group_name: 'Cơ sở vật chất, học liệu',
    priority_code: 'BINH_THUONG',
    resolve_due_at: null,
    sla_state: 'KHONG',
    assignee_name: null,
    nature_code: 'PHAN_ANH',
    can_open: true,
    ...over,
  };
}

const page: TicketPage = {
  total: 2,
  rows: [
    row({}),
    row({
      id: 'id-2',
      code: 'GV-GIA-0002',
      title: 'Ticket người khác tạo',
      status_code: 'DANG_XU_LY',
      can_open: false,
    }),
  ],
  status_counts: { MOI: 1, DANG_XU_LY: 1 },
};

function setup() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  render(
    <QueryClientProvider client={client}>
      <MemoryRouter>
        <TeacherTicketsPage />
      </MemoryRouter>
    </QueryClientProvider>,
  );
}

describe('Hỗ trợ cổng Giáo viên: Kanban (C-30-29)', () => {
  beforeEach(() => {
    rpc.mockReset();
    rpc.mockResolvedValue(page);
  });

  it('bấm Kanban: ra đủ 7 cột, mã ticket mở được là liên kết, ticket người khác tạo chỉ là chữ', async () => {
    setup();
    await screen.findByText('2 yêu cầu');
    fireEvent.click(screen.getByRole('button', { name: 'Kanban' }));
    const board = await screen.findByRole('region', { name: 'Kanban yêu cầu' });
    expect(within(board).getAllByRole('heading', { level: 2 })).toHaveLength(7);
    expect(within(board).getByRole('link', { name: 'GV-GIA-0001' }).getAttribute('href')).toBe(
      '/gv/ho-tro/id-1',
    );
    expect(within(board).getByText('GV-GIA-0002').closest('a')).toBeNull();
  });

  it('bảng: mã ticket người khác tạo không phải liên kết', async () => {
    setup();
    const table = await screen.findByRole('table', { name: 'Yêu cầu hỗ trợ' });
    expect(within(table).getByRole('link', { name: 'GV-GIA-0001' })).toBeTruthy();
    expect(within(table).getByText('GV-GIA-0002').closest('a')).toBeNull();
  });
});
