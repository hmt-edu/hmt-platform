import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { chartTitle, monthTag, staffCell, staffTitle, type RenewPreview } from './renewPreview';

const state = vi.hoisted(
  (): {
    data: RenewPreview | undefined;
    error: boolean;
    fetching: boolean;
    setBusy: (b: boolean) => void;
  } => ({
    data: undefined,
    error: false,
    fetching: false,
    setBusy: () => {},
  }),
);
vi.mock('./useRenewPreview', () => ({
  useRenewPreview: () => ({
    data: state.data,
    isError: state.error,
    isFetching: state.fetching,
    refetch: vi.fn(),
  }),
}));
vi.mock('../../reportContext', () => ({
  useReport: () => ({
    month: '2026-12',
    branch: { id: 'b4', code: 'CS4', name: 'Cơ sở giả', slot: 4 },
    setBusy: (b: boolean) => {
      state.setBusy(b);
    },
  }),
}));

const { TaiTucPage } = await import('../TaiTucPage');

const past = Array.from({ length: 12 }, (_, i) => ({
  month: `2026-${String(i + 1).padStart(2, '0')}-01`,
  chot: 6,
  due: 10,
  value: 60,
  future: false,
}));
const data: RenewPreview = {
  branch_id: 'b4',
  to: '2026-12-24',
  series: [
    ...past,
    { month: '2027-01-01', chot: 4, due: 10, value: 40, future: true },
    { month: '2027-02-01', chot: 1, due: 8, value: 12.5, future: true },
  ],
  staff: [
    {
      owner_id: 'u1',
      name: 'Nhân viên giả Một',
      no_ticket: false,
      months: [
        { month: '2027-01-01', due: 6, chot: 3, value: 50 },
        { month: '2027-02-01', due: 4, chot: 1, value: 25 },
      ],
    },
    {
      owner_id: 'u2',
      name: 'Nhân viên giả Hai',
      no_ticket: false,
      months: [{ month: '2027-01-01', due: 2, chot: 1, value: 50 }],
    },
    {
      owner_id: null,
      name: null,
      no_ticket: true,
      months: [
        { month: '2027-01-01', due: 2, chot: 0, value: 0 },
        { month: '2027-02-01', due: 4, chot: 0, value: 0 },
      ],
    },
  ],
  threshold_pct: 65,
};

describe('Màn Tái tục T+2: chọn câu, dựng bảng', () => {
  it('tên tháng ngắn: tháng năm khác năm kỳ có đuôi năm', () => {
    expect(monthTag('2026-11-01', '2026')).toBe('T11');
    expect(monthTag('2027-01-01', '2026')).toBe('T1/27');
  });
  it('câu kết luận theo tháng tới: đã chốt sớm / đến lượt, còn bao nhiêu em cần gọi', () => {
    expect(chartTitle(data)).toBe('Tháng 1 đã chốt sớm 4 trên 10 em (40%), còn 6 em cần gọi');
  });
  it('người có tỉ lệ chốt sớm thấp nhất trên hai tháng tới; bỏ dòng em chưa có phiếu', () => {
    // Một: 4/10; Hai: 1/2 → Một thấp hơn.
    expect(staffTitle(data)).toBe('Nhân viên giả Một mới chốt sớm 4 trên 10 em của hai tháng tới');
  });
  it('tháng không có phiếu thì ô là 0', () => {
    expect(staffCell(data.staff[1]!, '2027-02-01')).toMatchObject({ due: 0, chot: 0 });
  });
});

describe('Màn Tái tục T+2: hiển thị', () => {
  it('có biểu đồ, bảng theo nhân viên (dòng chưa có phiếu, dòng cả cơ sở) và thẻ Cách tính', () => {
    state.data = data;
    render(<TaiTucPage />);
    expect(
      screen.getByRole('heading', { level: 1, name: 'Tái tục, có xem trước 2 tháng' }),
    ).toBeTruthy();
    expect(screen.getByText('Tỉ lệ tái tục 12 tháng và 2 tháng tới')).toBeTruthy();
    expect(screen.getByText('T1/27 đến lượt')).toBeTruthy();
    expect(screen.getByText('T2/27 đến lượt')).toBeTruthy();
    expect(screen.getByText('Chưa có phiếu hoặc chưa giao')).toBeTruthy();
    expect(screen.getByText('Cả cơ sở')).toBeTruthy();
    expect(screen.getByText(/Vạch đứt là ngưỡng 65%/)).toBeTruthy();
    expect(screen.getByText('Mỗi em chỉ tính vào tháng em ấy đến lượt')).toBeTruthy();
  });
  it('kỳ đã qua (không có tháng tới): không có bảng nhân viên, không có dải tái tục sớm', () => {
    state.data = { ...data, series: past, staff: [] };
    render(<TaiTucPage />);
    expect(screen.getAllByText('Tỉ lệ tái tục 12 tháng').length).toBeGreaterThan(0);
    expect(screen.queryByText('Tái tục sớm theo nhân viên')).toBeNull();
  });
  it('Tổng quan công ty (T1): dòng chân bảng là «Cả công ty»', () => {
    state.data = { ...data, tier: 'T1', branch_id: null };
    render(<TaiTucPage />);
    expect(screen.getByText('Cả công ty')).toBeTruthy();
    expect(screen.queryByText('Cả cơ sở')).toBeNull();
  });
  it('kỳ không có số (thư code-e 16:20): chỉ ghi «Chưa có dữ liệu», không chú giải, không 0/0, không dòng tổng 0', () => {
    const zero = (p: (typeof data.series)[number]) => ({ ...p, chot: 0, due: 0, value: null });
    state.data = { ...data, series: data.series.map(zero), staff: [] };
    render(<TaiTucPage />);
    expect(screen.getAllByText('Chưa có dữ liệu trong kỳ này.').length).toBe(2);
    expect(screen.queryByText('Kỳ đang xem')).toBeNull();
    expect(screen.queryByText('0/0')).toBeNull();
    expect(screen.queryByText(/Số dưới mỗi cột/)).toBeNull();
    expect(screen.queryByText('Cả cơ sở')).toBeNull();
    expect(screen.getByText('Mỗi em chỉ tính vào tháng em ấy đến lượt')).toBeTruthy();
  });
  it('lỗi thì hiện thẻ lỗi có nút Tải lại', () => {
    state.data = undefined;
    state.error = true;
    render(<TaiTucPage />);
    expect(screen.getByRole('alert')).toBeTruthy();
    state.error = false;
  });

  it('báo khung đang tải rồi tải xong (để khung ghi «Số liệu tới hh:mm» như các màn khác; soi local 24/12)', () => {
    const calls: boolean[] = [];
    state.setBusy = (b) => {
      calls.push(b);
    };
    state.data = data;
    state.fetching = true;
    const { rerender, unmount } = render(<TaiTucPage />);
    state.fetching = false;
    rerender(<TaiTucPage />);
    expect(calls.slice(0, 2)).toEqual([true, false]);
    unmount();
    state.setBusy = () => {};
    state.data = undefined;
  });
});
