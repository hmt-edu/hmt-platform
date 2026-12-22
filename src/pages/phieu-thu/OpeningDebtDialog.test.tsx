// TC-02 Thu nợ đầu kỳ (KT-06 soi UX 22/12): nhãn «Phụ huynh» chỉ hiện một lần (Combobox tự vẽ nhãn).
import { render, screen } from '@testing-library/react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { OpeningDebtDialog } from './OpeningDebtDialog';

vi.mock('../../lib/db', async (original) => ({
  ...(await original<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  useIntSetting: () => null,
  rpc: vi.fn(() => new Promise(() => {})),
}));
vi.mock('../lead/useCatalogs', () => ({
  useLeadCatalogs: () => ({ options: () => [], name: () => null }),
}));
vi.mock('../../ui/toastContext', () => ({ useToast: () => () => undefined }));
vi.mock('./useReceiptData', () => ({ useRefreshReceipts: () => () => Promise.resolve() }));

describe('Hộp Thu nợ đầu kỳ', () => {
  it('nhãn «Phụ huynh» không lặp hai lần', () => {
    render(
      <QueryClientProvider client={new QueryClient()}>
        <MemoryRouter>
          <OpeningDebtDialog open onOpenChange={() => undefined} />
        </MemoryRouter>
      </QueryClientProvider>,
    );
    expect(screen.getAllByText('Phụ huynh')).toHaveLength(1);
    expect(screen.getByRole('combobox', { name: /Phụ huynh/ })).toBeTruthy();
  });
});
