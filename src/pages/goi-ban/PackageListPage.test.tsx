// Chat 17:45 24/12: bật Group By ở Gói bán, ô đếm ghi «1–0 / 79» vì màn vẫn truyền pager của danh sách phẳng.
// Đang nhóm thì màn không truyền pager (như Lead), ô đếm khuôn chung ghi «N · k nhóm».
import { render } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';

const seen = vi.hoisted(() => {
  const state: { group: string[]; pager: unknown; set: boolean } = {
    group: [],
    pager: undefined,
    set: false,
  };
  return state;
});

vi.mock('../../list/ListScreen', () => ({
  ListScreen: ({ pager }: { pager?: unknown }) => {
    seen.pager = pager;
    seen.set = true;
    return null;
  },
}));
vi.mock('../../list/listMemory', () => ({
  useRememberedListState: (init: { group: string[] }) => [
    { ...init, group: seen.group },
    () => undefined,
  ],
}));
vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useIntSetting: () => 50, // allow-number: cỡ trang giả trong bài
}));
vi.mock('./PackageDialogs', () => ({
  ActivePackageDialog: () => null,
  CreatePackageDialog: () => null,
  EditPackageDialog: () => null,
}));
vi.mock('../../ui/toastContext', () => ({ useToast: () => () => undefined }));
vi.mock('../../nav/AccessContext', () => ({ useAccess: () => ({ can: () => true }) }));
vi.mock('../lead/useCatalogs', () => ({
  useLeadCatalogs: () => ({ name: () => undefined, options: () => [] }),
}));
vi.mock('../lead/useLeadData', () => ({
  useLeafRows: () => ({ leaves: {}, more: () => undefined }),
}));
vi.mock('./usePackageData', async (orig) => ({
  ...(await orig<typeof import('./usePackageData')>()),
  useRefreshPackages: () => () => undefined,
  usePackagePage: () => ({ data: { total: 79, rows: [] }, isPending: false, isError: false }),
  usePackageGroupCounts: () => ({
    data: { total: 79, groups: [{ k1: 'LC', l1: 'Lớp chung', count: 79 }] },
    isPending: false,
    isError: false,
  }),
}));

const { PackageListPage } = await import('./PackageListPage');
const show = () =>
  render(
    <MemoryRouter>
      <PackageListPage />
    </MemoryRouter>,
  );

describe('Gói bán: ô đếm khi Group By', () => {
  it('đang nhóm thì không truyền pager (ô đếm theo nhóm, không «1–0 / 79»)', () => {
    seen.group = ['type'];
    show();
    expect(seen.set).toBe(true);
    expect(seen.pager).toBeUndefined();
  });
  it('không nhóm thì vẫn có pager', () => {
    seen.group = [];
    show();
    expect(seen.pager).toMatchObject({ total: 79 });
  });
});
