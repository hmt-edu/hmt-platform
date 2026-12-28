import { act, fireEvent, render, screen, within } from '@testing-library/react';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { BranchDetailPage, CompanyOverviewPage } from './ReportPages';
import { ReportShell } from './ReportShell';

// Chuông thông báo (Q-136) có bài riêng ở src/layout/NotificationBell.test.tsx; ở đây chỉ thử khung Báo cáo.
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
// Gọi sớm số (reportPrefetch) có bài riêng; khung ở đây không có DB.
vi.mock('./reportPrefetch', () => ({ usePrefetchReport: () => undefined }));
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

describe('Khung Báo cáo Kinh doanh (14.1)', () => {
  it('Trưởng cơ sở: mở /crm/bao-cao-kd về Tổng quan công ty, sidebar có cả hai loại và bốn phần', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN', 'BC_KD_CO_SO']);
    who.all = false;
    const router = open('/crm/bao-cao-kd');
    expect(router.state.location.pathname).toBe('/crm/bao-cao-kd/tong-quan');
    expect(screen.getByRole('heading', { name: 'Tổng quan công ty' })).toBeTruthy();
    const sb = within(sidebar());
    expect(sb.getByRole('link', { name: 'Tổng quan công ty' }).getAttribute('aria-current')).toBe(
      'page',
    );
    expect(sb.getByRole('link', { name: 'Chi tiết cơ sở' })).toBeTruthy();
    for (const s of ['Kết quả', 'Tuyển sinh', 'Tái tục & quy mô', 'Lớp'])
      expect(sb.getByText(s)).toBeTruthy();
    expect(sb.getByText('sắp có')).toBeTruthy();
    // Tổng quan công ty không có ô chọn cơ sở (concept mục 7).
    expect(screen.queryByRole('button', { name: /^Cơ sở/ })).toBeNull();
  });

  it('chặn: nhân viên không có Tổng quan công ty, mở /crm/bao-cao-kd vào thẳng Chi tiết cơ sở của mình', () => {
    who.modules = new Set(['BC_KD_CO_SO']);
    who.all = false;
    who.own = 'b2';
    const router = open('/crm/bao-cao-kd');
    expect(router.state.location.pathname).toBe('/crm/bao-cao-kd/co-so');
    expect(within(sidebar()).queryByRole('link', { name: 'Tổng quan công ty' })).toBeNull();
    expect(screen.getByRole('heading', { name: 'CS2' })).toBeTruthy();
    // Chỉ chọn được cơ sở của mình: cơ sở lạ trên URL về cơ sở mặc định.
    act(() => void router.navigate('/crm/bao-cao-kd/co-so?cs=CS5'));
    expect(screen.getByRole('heading', { name: 'CS2' })).toBeTruthy();
  });

  it('đổi Kỳ ghi vào URL, ô Kỳ có dấu × để về tháng đang chạy', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN', 'BC_KD_CO_SO']);
    who.all = true;
    const router = open('/crm/bao-cao-kd/tong-quan');
    fireEvent.click(screen.getByRole('button', { name: /^Kỳ Tháng 12\/2026/ }));
    fireEvent.click(screen.getByRole('option', { name: 'Tháng 11/2026' }));
    expect(router.state.location.search).toBe('?ky=2026-11');
    expect(screen.getByText(/^Tháng 11\/2026 · 3 cơ sở$/)).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Về tháng đang chạy' }));
    expect(router.state.location.search).toBe('');
  });

  it('Chi tiết cơ sở: chọn cơ sở khác giữ Kỳ, So với', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN', 'BC_KD_CO_SO']);
    who.all = true;
    const router = open('/crm/bao-cao-kd/co-so?cs=CS1&so=cung-ky');
    expect(screen.getByRole('button', { name: /So với Cùng kỳ năm trước/ })).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: /^Cơ sở CS1/ }));
    fireEvent.click(screen.getByRole('option', { name: 'CS5' }));
    expect(router.state.location.search).toBe('?cs=CS5&so=cung-ky');
    expect(screen.getByRole('heading', { name: 'CS5' })).toBeTruthy();
  });

  it('mig 926: cơ sở trong tham số bỏ khỏi báo cáo KD; người ở cơ sở đó mặc định vào cơ sở kinh doanh đầu tiên', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN', 'BC_KD_CO_SO']);
    who.all = true;
    who.own = 'b3';
    window.sessionStorage.clear(); // bỏ cơ sở đã xem gần nhất của bài trước
    try {
      open('/crm/bao-cao-kd/co-so');
      expect(screen.getByRole('heading', { name: 'CS1' })).toBeTruthy();
      fireEvent.click(screen.getByRole('button', { name: /^Cơ sở CS1/ }));
      expect(screen.queryByRole('option', { name: 'CS3' })).toBeNull();
      expect(screen.getByRole('option', { name: 'CS5' })).toBeTruthy();
    } finally {
      who.own = 'b1';
    }
  });

  it('sáng/tối và thu gọn sidebar nhớ trên máy', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN']);
    open('/crm/bao-cao-kd/tong-quan');
    const root = document.querySelector('.bc');
    const wasDark = root?.classList.contains('dark') ?? false;
    fireEvent.click(screen.getByRole('button', { name: 'Sáng / tối' }));
    expect(root?.classList.contains('dark')).toBe(!wasDark);
    expect(window.localStorage.getItem('hmt.bc.theme')).toBe(wasDark ? 'light' : 'dark');
    fireEvent.click(screen.getByRole('button', { name: 'Thu gọn' }));
    expect(document.querySelector('.app')?.classList.contains('collapsed')).toBe(true);
    expect(window.localStorage.getItem('hmt.bc.sidebar')).toBe('1');
  });

  it('dòng đầu khung: một mốc «Số liệu tới hh:mm dd/mm» lúc tải số xong, phụ đề không ghi ngày (Chat 00:44 22/12)', async () => {
    who.modules = new Set(['BC_KD_TONG_QUAN', 'BC_KD_CO_SO']);
    who.all = true;
    open('/crm/bao-cao-kd/tong-quan');
    // Giờ máy giả: 03:00 UTC ngày 21 = 10:00 ngày 21 ở VN.
    expect(await screen.findByText('Số liệu tới 10:00 21/12')).toBeTruthy();
    // Cả màn chỉ một mốc ngày: không còn chữ «đến hết».
    expect(document.body.textContent).not.toContain('đến hết');
  });

  it('logo bấm về CRM', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN']);
    open('/crm/bao-cao-kd/tong-quan');
    expect(screen.getByTitle('Về CRM').getAttribute('href')).toBe('/crm');
  });

  it('nút chữ «Về CRM» đầu sidebar mở /crm cùng tab (14.6)', () => {
    who.modules = new Set(['BC_KD_CO_SO']);
    open('/crm/bao-cao-kd/co-so');
    const back = within(sidebar()).getByRole('link', { name: 'Về CRM' });
    expect(back.getAttribute('href')).toBe('/crm');
    expect(back.getAttribute('target')).toBeNull();
  });

  it('Q-136: thanh trên có chuông thông báo (mở đích trong CRM) và nút «Về CRM»', () => {
    who.modules = new Set(['BC_KD_TONG_QUAN']);
    open('/crm/bao-cao-kd/tong-quan');
    // Không within (chế độ cổng Giáo viên): chuông mở đích CRM như CrmShell (Tester #1639).
    expect(screen.getByTestId('chuong').getAttribute('data-within')).toBeNull();
    const links = screen.getAllByRole('link', { name: 'Về CRM' });
    const top = links.filter((l) => !sidebar().contains(l));
    expect(top).toHaveLength(1);
    expect(top[0]?.getAttribute('href')).toBe('/crm');
  });
});
