import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { EMPTY_TEXT } from '../stateText';
import type { DebtReport } from './useDebtReport';

const empty: DebtReport = {
  meta: {
    tier: 'T1',
    as_of: '2026-12-24',
    month: '2026-12-01',
    prev_month: '2026-11-01',
    band_1_days: 15,
    band_2_days: 30,
    branches: [],
  },
  totals: {
    owed: 0,
    owed_students: 0,
    overdue: 0,
    collected: 0,
    collected_students: 0,
    collected_prev: 0,
    ontime_rate: null,
    ontime_rate_prev: null,
  },
  aging: [],
  by_staff: [],
  by_branch: [],
  collected_months: ['2026-11-01', '2026-12-01'].map((month) => ({ month, amount: 0 })),
  top_overdue: [],
};
vi.mock('./useDebtReport', async (orig) => ({
  ...(await orig<typeof import('./useDebtReport')>()),
  useDebtReport: () => ({ data: empty, isError: false, isFetching: false, refetch: vi.fn() }),
}));
vi.mock('../reportContext', async (orig) => ({
  ...(await orig<typeof import('../reportContext')>()),
  useReport: () => ({ tier: 't1', branch: null, setBusy: vi.fn() }),
}));

const { DebtPage } = await import('./DebtPage');

describe('Thu nợ khi chưa có số (Chat 15:48, Ra soát 16:13)', () => {
  it('thẻ trống không lặp câu trống, không ghi đơn vị khi không có cột', () => {
    render(
      <MemoryRouter>
        <DebtPage />
      </MemoryRouter>,
    );
    expect(screen.queryByText(EMPTY_TEXT)).toBeNull();
    expect(screen.queryByText('Đơn vị: triệu đồng')).toBeNull();
  });
  it('mọi tháng thu 0: không vẽ cột, cả hàng thấp lại', () => {
    const { container } = render(
      <MemoryRouter>
        <DebtPage />
      </MemoryRouter>,
    );
    const cards = [...container.querySelectorAll('.gd > .card')].slice(1);
    expect(cards).toHaveLength(4);
    expect(cards.every((c) => c.classList.contains('hauto'))).toBe(true);
    expect(container.querySelector('.gd svg')).toBeNull();
  });
});
