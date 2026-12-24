// Soi UX Tuyển sinh dòng 24: hộp Tạo cơ hội từ lead không còn câu giải thích cơ chế (L1, C4D, khớp số điện thoại);
// hàng cơ hội cũ cho nút xuống dòng để hộp không cuộn ngang ở 1280.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import type { LeadCatalogs } from '../lead/useCatalogs';
import { CreateOpportunityDialog } from './CreateOpportunityDialog';

vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  useIntSetting: () => null,
  rpc: () =>
    Promise.resolve({
      rows: [{ id: 'o1', code: 'CO000001', stage_code: 'L1', student_name: 'Em Toán (giả)' }],
      total: 1,
    }),
}));

const catalogs = { name: () => null } as unknown as LeadCatalogs;
const lead = {
  id: 'l1',
  code: 'LD000001',
  parent_name: 'Chị Giả',
  parent_phone: '0900000000',
  student_name: null,
  need: null,
  students: [],
};

describe('Hộp Tạo cơ hội từ lead', () => {
  it('không có câu cơ chế; hàng cơ hội cũ cho xuống dòng', async () => {
    render(
      <QueryClientProvider client={new QueryClient()}>
        <CreateOpportunityDialog
          open
          onOpenChange={() => undefined}
          lead={lead}
          catalogs={catalogs}
          onCreated={() => Promise.resolve()}
          onOpenExisting={() => undefined}
        />
      </QueryClientProvider>,
    );
    const open = await screen.findByRole('button', { name: /Mở cơ hội cũ/ });
    expect(open.closest('li')?.className).toContain('flex-wrap');
    expect(document.body.textContent).not.toMatch(
      /C4D|bắt đầu ở giai đoạn L1|khớp theo số điện thoại/,
    );
  });
});
