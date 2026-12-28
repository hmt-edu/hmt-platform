// Tester 10:16 28/12: tab «Ghi danh» của Đơn chỉ có câu giải thích. Khung BH05_thu: bảng ghi danh đơn đã sinh.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';

const rpc = vi.fn();
vi.mock('../../lib/db', () => ({
  useDb: () => ({}),
  useIntSetting: () => 100, // allow-number: cỡ trang giả của bài thử
  rpc: (...args: unknown[]) => rpc(...args) as unknown,
  errorOf: (e: unknown) => ({ message: String(e) }),
}));

import { OrderEnrollmentsTab } from './OrderEnrollmentsTab';

const ROW = {
  id: 'gd-1',
  code: 'GD000001',
  student_name: 'Học sinh Giả',
  class_code: 'CS9-TOAN-K08-A',
  granted_hours: 24, // allow-number: giờ giả
  status_code: 'DANG_HOC',
  status_name: 'Đang học',
};

function setup(canView = true) {
  const open = vi.fn();
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter>
        <OrderEnrollmentsTab orderId="don-1" canView={canView} depositMin={null} open={open} />
      </MemoryRouter>
    </QueryClientProvider>,
  );
  return open;
}

describe('tab «Ghi danh» của Đơn hàng', () => {
  it('liệt kê ghi danh của đơn (lọc order_id), bấm dòng mở hồ sơ ghi danh', async () => {
    rpc.mockResolvedValue({ total: 1, rows: [ROW] });
    const open = setup();
    expect(await screen.findAllByText('GD000001')).not.toHaveLength(0);
    expect(rpc).toHaveBeenCalledWith(
      {},
      'enrollment_list',
      expect.objectContaining({ p_filters: { order_id: 'don-1' } }),
    );
    expect(screen.getAllByText('CS9-TOAN-K08-A')).not.toHaveLength(0);
    expect(screen.getAllByText('Đang học')).not.toHaveLength(0);
    fireEvent.click(screen.getAllByText('Học sinh Giả')[0]!);
    expect(open).toHaveBeenCalledWith('/crm/ghi-danh/gd-1');
  });

  it('đơn chưa sinh ghi danh thì nói rõ, không bảng trống câm', async () => {
    rpc.mockResolvedValue({ total: 0, rows: [] });
    setup();
    expect(await screen.findByText(/Đơn chưa sinh ghi danh nào/)).toBeTruthy();
  });

  it('không có quyền Ghi danh · Xem thì không gọi máy chủ, chỉ hiện câu giải thích', () => {
    rpc.mockClear();
    setup(false);
    expect(rpc).not.toHaveBeenCalled();
    expect(screen.getByText(/Ghi danh sinh khi tiền đã vào đủ cọc tối thiểu/)).toBeTruthy();
  });
});
