import { fireEvent, render, screen } from '@testing-library/react';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { ToastProvider } from '../../ui/Toast';
import type { SalesTargetData } from './salesTargetLogic';
import { SalesTargetPage } from './SalesTargetPage';

const state = vi.hoisted((): { data: SalesTargetData | null; saved: unknown[] } => ({
  data: null,
  saved: [],
}));

vi.mock('./useSalesTargets', () => ({
  useSalesTargets: () => ({ data: state.data, isError: false, refetch: vi.fn() }),
  useSalesTargetHistory: () => ({ data: undefined, isPending: true, isError: false }),
  saveSalesTargets: (_s: unknown, month: string, branch: string, rows: unknown) => {
    state.saved.push({ month, branch, rows });
    return Promise.resolve(1);
  },
}));
vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  useIntSetting: () => 50,
}));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({
    branchFilter: null,
    defaultBranchId: 'b2',
    seesAllBranches: false,
    teachingBranches: [{ id: 'b2', code: 'CS2', name: 'Cầu Giấy', is_office: false }],
  }),
}));

const base: SalesTargetData = {
  month: '2027-01-01',
  prev_month: '2026-12-01',
  has_targets: true,
  prev_has_targets: true,
  last_saved_at: '2026-12-28T03:00:00Z',
  last_saved_by: 'Trưởng cơ sở giả',
  rows: [
    {
      user_id: 'u1',
      name: 'Nhân viên giả Một',
      role_name: 'Tuyển sinh',
      targets: { HS_MOI: 7, DS_MOI: 50000000 },
      prev_targets: { HS_MOI: 6 },
      achieved: { hs_moi: 5, ds_moi: 41000000, ds_tai_tuc: 0 },
    },
    {
      user_id: 'u2',
      name: 'Nhân viên giả Hai',
      role_name: 'Chăm sóc khách hàng',
      targets: { DS_TAI_TUC: 30000000 },
      prev_targets: null,
      achieved: { hs_moi: 1, ds_moi: 0, ds_tai_tuc: 20000000 },
    },
  ],
};

const open = () => {
  const router = createMemoryRouter([{ path: '/', element: <SalesTargetPage /> }]);
  render(
    <ToastProvider>
      <RouterProvider router={router} />
    </ToastProvider>,
  );
};

beforeEach(() => {
  state.saved = [];
});

describe('CH-10 Mục tiêu tháng (MT01)', () => {
  it('tổng cơ sở tự cộng ngay khi sửa, dòng sửa có nhãn «Có thay đổi chưa lưu»', () => {
    state.data = base;
    open();
    expect(screen.getByText('Tháng 01/2027')).toBeTruthy();
    expect(screen.getByText('Lưu lần cuối', { exact: false }).textContent).toContain(
      'Trưởng cơ sở giả',
    );
    expect(screen.queryByText('Có thay đổi chưa lưu')).toBeNull();
    fireEvent.change(screen.getByLabelText('HS mới của Nhân viên giả Một'), {
      target: { value: '8' },
    });
    expect(screen.getByText('Có thay đổi chưa lưu')).toBeTruthy();
    // Ô tổng HS mới (thẻ và dòng tổng) = 8.
    expect(screen.getAllByText('8').length).toBeGreaterThanOrEqual(2);
    expect(screen.getByText('Tháng 12/2026 đã đạt')).toBeTruthy();
  });

  it('tiền nhập có dấu chấm ngăn nghìn; Lưu chỉ gửi ô đã đổi', async () => {
    state.data = base;
    open();
    const ds = screen.getByLabelText<HTMLInputElement>('DS mới của Nhân viên giả Hai');
    fireEvent.change(ds, { target: { value: '17000000' } });
    expect(ds.value).toBe('17.000.000');
    fireEvent.click(screen.getByRole('button', { name: 'Lưu mục tiêu' }));
    await screen.findByText('Đã lưu mục tiêu tháng 01/2027 cho CS2');
    expect(state.saved).toEqual([
      {
        month: '2027-01-01',
        branch: 'b2',
        rows: [{ user_id: 'u2', kind: 'DS_MOI', value: '17000000' }],
      },
    ]);
  });

  it('chưa sửa gì thì nút Lưu khoá', () => {
    state.data = base;
    open();
    expect(screen.getByRole<HTMLButtonElement>('button', { name: 'Lưu mục tiêu' }).disabled).toBe(
      true,
    );
  });
});

describe('CH-10 Mục tiêu tháng (MT02, tháng chưa nhập)', () => {
  it('màn trống có Chép từ tháng trước và Nhập từ đầu; Chép điền số tháng trước', () => {
    state.data = {
      ...base,
      has_targets: false,
      last_saved_at: null,
      last_saved_by: null,
      rows: base.rows.map((r) => ({ ...r, targets: null })),
    };
    open();
    expect(screen.getByText('Tháng 01/2027 chưa có mục tiêu')).toBeTruthy();
    expect(screen.getByText('Chưa nhập')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Chép từ tháng 12/2026' }));
    expect(screen.getByLabelText<HTMLInputElement>('HS mới của Nhân viên giả Một').value).toBe('6');
    expect(screen.getByText('Có thay đổi chưa lưu')).toBeTruthy();
  });

  it('tháng chưa từng lưu: Huỷ thay đổi về lại màn trống', () => {
    state.data = {
      ...base,
      has_targets: false,
      last_saved_at: null,
      rows: base.rows.map((r) => ({ ...r, targets: null })),
    };
    open();
    fireEvent.click(screen.getByRole('button', { name: 'Nhập từ đầu' }));
    fireEvent.click(screen.getByRole('button', { name: 'Huỷ thay đổi' }));
    expect(screen.getByText('Tháng 01/2027 chưa có mục tiêu')).toBeTruthy();
  });

  it('tháng trước cũng chưa có thì chỉ có Nhập từ đầu', () => {
    state.data = {
      ...base,
      has_targets: false,
      prev_has_targets: false,
      last_saved_at: null,
      rows: base.rows.map((r) => ({ ...r, targets: null })),
    };
    open();
    expect(screen.queryByRole('button', { name: /Chép từ tháng/ })).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Nhập từ đầu' }));
    expect(screen.getByLabelText<HTMLInputElement>('HS mới của Nhân viên giả Một').value).toBe('');
  });

  it('tháng đã kết thúc: cảnh báo sửa sẽ đổi % đạt', () => {
    state.data = { ...base, month: '2026-01-01', prev_month: '2025-12-01' };
    open();
    expect(screen.getByText('Tháng đã kết thúc, sửa sẽ đổi % đạt trên báo cáo.')).toBeTruthy();
  });
});

describe('Mig 1075 (BC-3): ô thứ tư Tỉ lệ tái tục', () => {
  const rateData: SalesTargetData = {
    ...base,
    rows: [
      { ...base.rows[0]!, renew: { due: 15, prev_chot: 3, prev_due: 4 } },
      { ...base.rows[1]!, renew: { due: 5, prev_chot: 1, prev_due: 4 } },
    ],
  };

  it('gõ «85,5» giữ dấu phẩy; tỉ lệ cơ sở là trung bình theo em đến lượt; Lưu gửi phần nghìn', async () => {
    state.data = rateData;
    open();
    expect(screen.getByText('Em đến lượt T1')).toBeTruthy();
    const a = screen.getByLabelText<HTMLInputElement>('Tỉ lệ tái tục của Nhân viên giả Một');
    fireEvent.change(a, { target: { value: '85,' } });
    expect(a.value).toBe('85,');
    fireEvent.change(a, { target: { value: '85,5' } });
    fireEvent.change(screen.getByLabelText('Tỉ lệ tái tục của Nhân viên giả Hai'), {
      target: { value: '60' },
    });
    // (85,5 × 15 + 60 × 5) ÷ 20 = 79,125 → 79,1% ở thẻ và dòng tổng (không phải 145,5%).
    expect(screen.getAllByText('79,1%').length).toBeGreaterThanOrEqual(2);
    // Tháng trước đạt (3 + 1) ÷ (4 + 4) = 50%.
    expect(screen.getByText('Tháng 12/2026 đạt 50%')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Lưu mục tiêu' }));
    await screen.findByText('Đã lưu mục tiêu tháng 01/2027 cho CS2');
    expect(state.saved).toEqual([
      {
        month: '2027-01-01',
        branch: 'b2',
        rows: [
          { user_id: 'u1', kind: 'TI_LE_TAI_TUC', value: '855' },
          { user_id: 'u2', kind: 'TI_LE_TAI_TUC', value: '600' },
        ],
      },
    ]);
  });

  it('chặn: gõ «85,57» thì ô viền đỏ, báo sai, khoá Lưu; sửa lại thì mở (rà soát 13:09)', () => {
    state.data = rateData;
    open();
    const a = screen.getByLabelText<HTMLInputElement>('Tỉ lệ tái tục của Nhân viên giả Một');
    fireEvent.change(a, { target: { value: '85,57' } });
    fireEvent.blur(a);
    expect(a.value).toBe('85,57'); // không cắt bớt
    expect(a.getAttribute('aria-invalid')).toBe('true');
    expect(screen.getByText(/Ô Tỉ lệ tái tục gõ sai/)).toBeTruthy();
    const save = screen.getByRole<HTMLButtonElement>('button', { name: 'Lưu mục tiêu' });
    expect(save.disabled).toBe(true);
    fireEvent.change(a, { target: { value: '85,5' } });
    expect(a.getAttribute('aria-invalid')).toBeNull();
    expect(screen.queryByText(/Ô Tỉ lệ tái tục gõ sai/)).toBeNull();
    expect(save.disabled).toBe(false);
  });
});
