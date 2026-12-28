// Khung Báo cáo: menu chung KHỐI KINH DOANH theo bản mẫu 24/12 (thư Chat 11:40): bốn màn bổ sung sau Tổng quan công ty, Chi tiết cơ sở.
import { fireEvent, render, screen, within } from '@testing-library/react';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { BranchDetailPage, CompanyOverviewPage, ScreenPending } from './ReportPages';
import { DoanhSoPage } from './man/DoanhSoPage';
import { NhanVienPage } from './man/NhanVienPage';
import { TaiTucPage } from './man/TaiTucPage';
import { ReportShell } from './ReportShell';

// Chuông thông báo (Q-136) có bài riêng ở src/layout/NotificationBell.test.tsx; ở đây chỉ thử khung Báo cáo.
// Gọi sớm số (reportPrefetch) có bài riêng; khung ở đây không có DB.
vi.mock('./reportPrefetch', () => ({ usePrefetchReport: () => undefined }));
vi.mock('../../layout/NotificationBell', () => ({
  NotificationBell: ({ within }: { within?: string }) => (
    <span data-testid="chuong" data-within={within} />
  ),
}));

const BRANCHES = [
  { id: 'b1', code: 'CS1', name: 'Cơ sở Giả Một', is_office: false },
  { id: 'b2', code: 'CS2', name: 'Cơ sở Giả Hai', is_office: false },
  { id: 'b5', code: 'CS5', name: 'Cơ sở Giả Năm', is_office: false },
  // Cơ sở dạy học nhưng nằm trong tham số «không đưa vào báo cáo KD» (mig 926, như Hội sở CS3).
  { id: 'b3', code: 'CS3', name: 'Cơ sở Giả Ba', is_office: false },
];

const who = vi.hoisted(() => ({ modules: new Set<string>(), all: false, own: 'b1' }));

vi.mock('../../layout/useProduct', () => ({ useProduct: () => undefined }));
// Màn Tái tục T+2 (Code B) gọi DB; bài khung chỉ cần tiêu đề và dòng kỳ, nên số để «đang tải».
vi.mock('./man/tai-tuc/useRenewPreview', () => ({
  useRenewPreview: () => ({ data: undefined, isError: false, refetch: () => undefined }),
}));
// Bài này chỉ thử khung; màn Tổng quan (14.2) gọi DB nên thay bằng tiêu đề và dòng kỳ của khung.
vi.mock('./tong-quan/CompanyOverview', async () => {
  const { useEffect } = await import('react');
  const { useReport } = await import('./reportContext');
  const { monthLabel } = await import('./reportNav');
  return {
    CompanyOverview: () => {
      const r = useReport();
      const { setBusy } = r;
      // Giả lượt tải số: đang tải rồi xong, để khung ghi giờ cập nhật.
      useEffect(() => {
        setBusy(true);
        const t = setTimeout(() => setBusy(false), 0);
        return () => clearTimeout(t);
      }, [setBusy]);
      return (
        <>
          <h1>Tổng quan công ty</h1>
          <div>{`${monthLabel(r.month)} · ${r.branches.length} cơ sở`}</div>
        </>
      );
    },
  };
});
// Nội dung các phần của Chi tiết cơ sở (14.3) gọi dữ liệu riêng; bài này chỉ kiểm khung.
vi.mock('./t2/BranchSections', () => ({ BranchSections: () => null }));
// Màn Doanh số, So sánh nhân viên (Code D) gọi DB: bài kiểm khung chỉ cần tiêu đề và dòng meta, không tải số.
vi.mock('./man/nhan-vien/staffData', () => ({
  useStaffCompare: () => ({
    isFetching: false,
    isError: false,
    data: undefined,
    refetch: () => undefined,
  }),
}));
vi.mock('./man/doanh-so/salesData', () => ({
  useSalesBreakdown: () => ({
    isFetching: false,
    isError: false,
    data: undefined,
    refetch: () => undefined,
  }),
}));
vi.mock('./excludedBranches', async (orig) => ({
  ...(await orig<typeof import('./excludedBranches')>()),
  useExcludedBranches: () => new Set(['CS3']),
}));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({
    can: (m: string, a: string) => a === 'XEM' && who.modules.has(m),
    canAnyModule: () => true,
    featureOn: () => true,
    isAdmin: false,
    seesAllBranches: who.all,
    teachingBranches: BRANCHES,
    pickableBranches: who.all ? BRANCHES : BRANCHES.filter((b) => b.id === who.own),
    defaultBranchId: who.own,
  }),
}));

function open(path: string) {
  const router = createMemoryRouter(
    [
      {
        path: '/crm/bao-cao-kd',
        element: <ReportShell />,
        children: [
          { path: 'tong-quan', element: <CompanyOverviewPage /> },
          { path: 'co-so', element: <BranchDetailPage /> },
          ...(['tong-quan', 'co-so'] as const).flatMap((t) => [
            { path: `${t}/doanh-so`, element: <DoanhSoPage /> },
            { path: `${t}/tai-tuc`, element: <TaiTucPage /> },
            { path: `${t}/nhan-vien`, element: <NhanVienPage /> },
            // Màn Thu nợ (Code E) gọi DB: bài khung dùng tệp chờ chung.
            { path: `${t}/thu-no`, element: <ScreenPending title="Thu nợ" /> },
          ]),
        ],
      },
      { path: '/crm', element: <p>Trang CRM</p> },
    ],
    { initialEntries: [path] },
  );
  render(<RouterProvider router={router} />);
  return router;
}

const sidebar = () => screen.getByRole('complementary', { name: 'Điều hướng báo cáo' });

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(new Date('2026-12-21T03:00:00Z'));
  window.localStorage.clear();
});
afterEach(() => vi.useRealTimers());

describe('Menu chung Khối Kinh doanh (bản mẫu 24/12)', () => {
  it('sidebar có đủ sáu mục theo thứ tự; ở Tổng quan công ty, màn mới mở dưới Tổng quan (toàn công ty)', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN', 'BC_KD_CO_SO']);
    who.all = true;
    const router = open('/crm/bao-cao-kd/tong-quan');
    const sb = within(sidebar());
    const labels = [
      'Tổng quan công ty',
      'Chi tiết cơ sở',
      'Doanh số, HS mới',
      'Tái tục, xem trước T+2',
      'So sánh nhân viên',
      'Thu nợ',
    ];
    expect(
      sb
        .getAllByRole('link')
        .map((a) => a.textContent)
        .filter((t) => labels.includes(t ?? '')),
    ).toEqual(labels);
    fireEvent.click(sb.getByRole('link', { name: 'Thu nợ' }));
    expect(router.state.location.pathname).toBe('/crm/bao-cao-kd/tong-quan/thu-no');
    expect(screen.getByRole('heading', { name: 'Thu nợ' })).toBeTruthy();
    expect(screen.getByText('Toàn công ty · Tháng 12/2026')).toBeTruthy();
    expect(sb.getByRole('link', { name: 'Thu nợ' }).getAttribute('aria-current')).toBe('page');
    // Chat 14:42: màn Doanh số ở Tổng quan công ty cũng ghi «Toàn công ty» như ba màn kia.
    fireEvent.click(sb.getByRole('link', { name: 'Doanh số, HS mới' }));
    expect(router.state.location.pathname).toBe('/crm/bao-cao-kd/tong-quan/doanh-so');
    expect(screen.getByText('Toàn công ty · Tháng 12/2026')).toBeTruthy();
    fireEvent.click(sb.getByRole('link', { name: 'Thu nợ' }));
    expect(
      sb.getByRole('link', { name: 'Tổng quan công ty' }).getAttribute('aria-current'),
    ).toBeNull();
    // Tầng 1 không có ô chọn cơ sở.
    expect(screen.queryByRole('button', { name: /^Cơ sở/ })).toBeNull();
  });

  it('ở Chi tiết cơ sở: màn mới xem một cơ sở; đổi cơ sở ở lại đúng màn; sang màn khác giữ bộ lọc', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN', 'BC_KD_CO_SO']);
    who.all = true;
    const router = open('/crm/bao-cao-kd/co-so/tai-tuc?cs=CS1&ky=2026-11');
    // Tiêu đề màn theo bản mẫu 24/12 (VW.tt); mục menu vẫn là «Tái tục, xem trước T+2».
    expect(screen.getByRole('heading', { name: 'Tái tục, có xem trước 2 tháng' })).toBeTruthy();
    expect(screen.getByText('CS1 · Tháng 11/2026')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: /^Cơ sở CS1/ }));
    fireEvent.click(screen.getByRole('option', { name: 'CS5' }));
    expect(router.state.location.pathname).toBe('/crm/bao-cao-kd/co-so/tai-tuc');
    expect(router.state.location.search).toBe('?cs=CS5&ky=2026-11');
    fireEvent.click(within(sidebar()).getByRole('link', { name: 'So sánh nhân viên' }));
    expect(router.state.location.pathname).toBe('/crm/bao-cao-kd/co-so/nhan-vien');
    expect(router.state.location.search).toBe('?cs=CS5&ky=2026-11');
    expect(
      within(sidebar()).getByRole('link', { name: 'Chi tiết cơ sở' }).getAttribute('aria-current'),
    ).toBeNull();
  });

  it('chặn: chỉ có Chi tiết cơ sở thì màn mới mở dưới Chi tiết cơ sở của mình, không có đường Tổng quan', () => {
    who.modules = new Set(['BC_KD_CO_SO']);
    who.all = false;
    who.own = 'b2';
    const router = open('/crm/bao-cao-kd/co-so');
    fireEvent.click(within(sidebar()).getByRole('link', { name: 'Doanh số, HS mới' }));
    expect(router.state.location.pathname).toBe('/crm/bao-cao-kd/co-so/doanh-so');
    expect(screen.getByText('CS2 · Tháng 12/2026')).toBeTruthy();
  });
});
