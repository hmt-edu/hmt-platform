import { fireEvent, render, screen } from '@testing-library/react';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { BranchDetailPage, CompanyOverviewPage } from './ReportPages';
import { ReportShell } from './ReportShell';

// Chuông thông báo (Q-136) có bài riêng ở src/layout/NotificationBell.test.tsx; ở đây chỉ thử khung Báo cáo.
// Gọi sớm số (reportPrefetch) có bài riêng; khung ở đây không có DB.
vi.mock('./reportPrefetch', () => ({ usePrefetchReport: () => undefined }));
vi.mock('../../layout/NotificationBell', () => ({ NotificationBell: () => null }));

const BRANCHES = [
  { id: 'b1', code: 'CS1', name: 'Cơ sở Giả Một', is_office: false },
  { id: 'b2', code: 'CS2', name: 'Cơ sở Giả Hai', is_office: false },
  { id: 'b5', code: 'CS5', name: 'Cơ sở Giả Năm', is_office: false },
];

const who = vi.hoisted(() => ({ modules: new Set<string>(), all: false, own: 'b1' }));

vi.mock('../../layout/useProduct', () => ({ useProduct: () => undefined }));
// Nội dung các phần của Chi tiết cơ sở (14.3) gọi dữ liệu riêng; bài này chỉ kiểm bộ lọc.
vi.mock('./t2/BranchSections', () => ({ BranchSections: () => null }));
// Tham số «không đưa vào báo cáo KD» (mig 926): bài này không bỏ cơ sở nào.
vi.mock('./excludedBranches', async (orig) => ({
  ...(await orig<typeof import('./excludedBranches')>()),
  useExcludedBranches: () => new Set<string>(),
}));
// Màn Tổng quan công ty (14.2) gọi DB; bài này chỉ kiểm bộ lọc của khung.
vi.mock('./tong-quan/CompanyOverview', () => ({
  CompanyOverview: () => <h1>Tổng quan công ty</h1>,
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
        ],
      },
      { path: '/crm', element: <p>Trang CRM</p> },
    ],
    { initialEntries: [path] },
  );
  render(<RouterProvider router={router} />);
  return router;
}

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(new Date('2026-12-21T03:00:00Z'));
  window.localStorage.clear();
  window.sessionStorage.clear();
});
afterEach(() => vi.useRealTimers());

describe('Báo cáo Kinh doanh: giữ bộ lọc (14.5)', () => {
  it('link chia sẻ mở đúng Cơ sở, Kỳ, So với ghi trên URL', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN', 'BC_KD_CO_SO']);
    who.all = true;
    open('/crm/bao-cao-kd/co-so?cs=CS2&ky=2026-11&so=cung-ky');
    expect(screen.getByRole('heading', { name: 'CS2' })).toBeTruthy();
    expect(screen.getByRole('button', { name: /So với Cùng kỳ năm trước/ })).toBeTruthy();
    expect(screen.getByRole('button', { name: /Kỳ Tháng 11\/2026/ })).toBeTruthy();
  });

  it('sang Tổng quan công ty rồi quay lại Chi tiết cơ sở: giữ cơ sở đã chọn và Kỳ', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN', 'BC_KD_CO_SO']);
    who.all = true;
    const router = open('/crm/bao-cao-kd/co-so?cs=CS5&ky=2026-11');
    fireEvent.click(screen.getByRole('link', { name: /Tổng quan công ty/ }));
    expect(router.state.location.pathname).toBe('/crm/bao-cao-kd/tong-quan');
    expect(router.state.location.search).toBe('?ky=2026-11');
    fireEvent.click(screen.getByRole('link', { name: /^Chi tiết cơ sở/ }));
    expect(router.state.location.search).toBe('?cs=CS5&ky=2026-11');
    expect(screen.getByRole('heading', { name: 'CS5' })).toBeTruthy();
  });

  it('mở Chi tiết cơ sở không ghi cơ sở (từ menu CRM): về cơ sở đã xem gần nhất trong phiên', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN', 'BC_KD_CO_SO']);
    who.all = true;
    window.sessionStorage.setItem('hmt.view.bckd.cs', 'CS2');
    open('/crm/bao-cao-kd/co-so');
    expect(screen.getByRole('heading', { name: 'CS2' })).toBeTruthy();
  });

  it('chặn: cơ sở nhớ hay ghi trên link ngoài phạm vi người xem thì về cơ sở của mình', () => {
    who.modules = new Set(['BC_KD_CO_SO']);
    who.all = false;
    who.own = 'b1';
    window.sessionStorage.setItem('hmt.view.bckd.cs', 'CS5');
    open('/crm/bao-cao-kd/co-so?cs=CS2');
    expect(screen.getByRole('heading', { name: 'CS1' })).toBeTruthy();
  });
});
