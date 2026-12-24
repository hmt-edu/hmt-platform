import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { EMPTY_TEXT } from '../../stateText';
import type { StaffCompare, StaffCompareRow } from './staffData';

const total: StaffCompareRow = {
  key: null,
  name: null,
  hs: 0,
  hs_target: null,
  new: 0,
  new_target: null,
  renew: 0,
  renew_target: null,
  rate: null,
  rate_due: 0,
  rate_chot: 0,
  rate_target: null,
  tested: 0,
  closed: 0,
  open: 0,
  hs_status: null,
  new_status: null,
  renew_status: null,
  rate_status: null,
};
const empty: StaffCompare = {
  meta: {
    tier: 'T1',
    from: '2026-12-01',
    to: '2026-12-24',
    days_total: 31,
    days_elapsed: 24,
    as_of: '2026-12-24',
  },
  staff: [],
  total,
};
vi.mock('./staffData', () => ({
  useStaffCompare: () => ({ data: empty, isError: false, isFetching: false, refetch: vi.fn() }),
}));
vi.mock('../../reportContext', () => ({
  useReport: () => ({
    tier: 't1',
    month: '2026-12',
    branch: null,
    setBusy: vi.fn(),
    period: { pace: 0.5 },
  }),
}));

const { NhanVienPage } = await import('../NhanVienPage');

describe('So sánh nhân viên khi chưa có số (Chat 15:48 24/12)', () => {
  it('thẻ trống không lặp câu trống dưới tiêu đề «Chưa có …»', () => {
    render(<NhanVienPage />);
    expect(screen.getByText('Chưa có mục tiêu HS mới theo nhân viên')).toBeTruthy();
    expect(screen.getByText('Chưa có học sinh test trong kỳ')).toBeTruthy();
    // Chỉ còn bảng tổng hợp (tiêu đề không nói trống) giữ câu «Chưa có dữ liệu…».
    expect(screen.getAllByText(EMPTY_TEXT)).toHaveLength(1);
  });
  it('cả hàng trống thì hai thẻ thấp lại theo nội dung', () => {
    const { container } = render(<NhanVienPage />);
    const cards = [...container.querySelectorAll('.gd > .card')];
    expect(cards.slice(0, 2).every((c) => c.classList.contains('hauto'))).toBe(true);
  });
});
