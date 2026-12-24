// Soát trạng thái trống (UX-I01, #1977; Tester ghi 2 thư Chat 02:15 25/12): kiểm bằng render, không dò chữ nguồn.
// Danh sách Lead chưa có dòng nào: có quyền tạo thì câu bước tiếp và nút «Tạo lead» mở trang tạo;
// không có quyền thì câu nói lead từ đâu tới và không có nút.
// Khuôn ListScreen thay bằng bản rút gọn chỉ vẽ khung trống (tiêu đề, câu, nút) để bài nhẹ.
import { fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { beforeEach, describe, expect, it, vi } from 'vitest';

type Empty = {
  title: string;
  hint: string;
  action?: { label: string; onClick: () => void } | undefined;
};

const seen = vi.hoisted(() => ({ canCreate: true, opened: [] as string[] }));
const empty = () => ({ data: { rows: [], total: 0 }, isError: false, isPending: false });

vi.mock('../../list/ListScreen', () => ({
  ListScreen: ({ emptyMessage }: { emptyMessage?: Empty }) => (
    <section>
      <h2>{emptyMessage?.title}</h2>
      <p>{emptyMessage?.hint}</p>
      {emptyMessage?.action && (
        <button type="button" onClick={emptyMessage.action.onClick}>
          {emptyMessage.action.label}
        </button>
      )}
    </section>
  ),
}));
vi.mock('../../list/Kanban', () => ({ KanbanBoard: () => null }));
vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  useIntSetting: () => 50, // allow-number: cỡ trang giả trong bài
}));
vi.mock('../../ui/toastContext', () => ({ useToast: () => () => undefined }));
vi.mock('../../layout/crumbTrail', () => ({
  useNavigateFrom: () => (to: string) => seen.opened.push(to),
}));
vi.mock('../../layout/ViewBranchChip', () => ({ ViewBranchChip: () => null }));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({
    branchFilter: null,
    pickableBranches: [],
    allBranches: [],
    can: (module: string, action: string) =>
      module === 'LEAD' && action === 'TAO' ? seen.canCreate : true,
    featureOn: () => true,
    setSelectedBranch: () => undefined,
  }),
}));
vi.mock('../../features/assign/useRecordStaff', async (orig) => ({
  ...(await orig<typeof import('../../features/assign/useRecordStaff')>()),
  useStaffFilterOptions: () => ({ owners: [], supporters: [] }),
}));
vi.mock('./useCatalogs', () => ({
  useLeadCatalogs: () => ({ options: () => [], filterOptions: () => [], data: [] }),
}));
vi.mock('./useLeadData', () => ({
  changeLeadStage: () => Promise.resolve(),
  exportLeads: () => Promise.resolve({ rows: [], total: 0 }),
  useLeadImportBatches: () => ({ data: [] }),
  useGroupCounts: empty,
  useLeadBoard: () => ({ data: undefined, isPending: false }),
  useLeadCancelOptions: () => ({ data: [] }),
  useLeadPage: empty,
  useLeafRows: () => ({ leaves: {}, more: () => undefined }),
  useRefreshLeads: () => () => undefined,
}));

const { LeadListPage } = await import('./LeadListPage');

function show() {
  render(
    <MemoryRouter initialEntries={['/crm/lead']}>
      <LeadListPage />
    </MemoryRouter>,
  );
}

describe('Lead: trống lần đầu (UX-I01)', () => {
  beforeEach(() => {
    seen.opened = [];
    sessionStorage.clear();
    localStorage.clear();
  });

  it('có quyền tạo: câu bước tiếp và nút Tạo lead mở trang tạo', () => {
    seen.canCreate = true;
    show();
    expect(screen.getByRole('heading', { name: 'Chưa có lead' })).toBeTruthy();
    expect(screen.getByText(/Bấm Tạo lead để ghi một lead, hoặc bấm Nhập/)).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Tạo lead' }));
    expect(seen.opened).toEqual(['/crm/lead/moi']);
  });

  it('không có quyền tạo: câu nói lead từ đâu tới, không có nút', () => {
    seen.canCreate = false;
    show();
    expect(screen.getByRole('heading', { name: 'Chưa có lead' })).toBeTruthy();
    expect(screen.getByText('Lead do sale tạo hoặc nhập từ file sẽ hiện ở đây.')).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Tạo lead' })).toBeNull();
  });
});
