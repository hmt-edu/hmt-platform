// UX-K02 (Soi UX 22/12): ô «Cơ sở đang xem» ở thanh trên phải là phạm vi của danh sách Lớp, Ghi danh, Buổi học.
// Trước khi sửa: chọn CS9 ở ô trên, danh sách vẫn gửi bộ lọc không có cơ sở (lẫn lớp, ghi danh, buổi của cơ sở khác).
// Kiểm bộ lọc gửi máy chủ của từng màn (danh sách, đếm nhóm); khuôn ListScreen thay bằng bản rút gọn hiện chip cơ sở.
import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';

const seen = vi.hoisted(() => {
  const state: { filters: Record<string, unknown>[]; branch: string | null } = {
    filters: [],
    branch: 'b9',
  };
  return state;
});
const page = (filters: Record<string, unknown>) => {
  seen.filters.push(filters);
  return { data: { rows: [], total: 0 }, isError: false, isPending: false };
};

vi.mock('../../list/ListScreen', () => ({
  ListScreen: ({ belowToolbar }: { belowToolbar?: ReactNode }) => <div>{belowToolbar}</div>,
}));
vi.mock('../../list/Kanban', () => ({ KanbanBoard: () => null }));
vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useDb: () => ({}),
  useIntSetting: () => 50, // allow-number: cỡ trang giả trong bài
}));
vi.mock('../../ui/toastContext', () => ({ useToast: () => () => undefined }));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({
    branchFilter: seen.branch,
    pickableBranches: [{ id: 'b9', code: 'CS9', name: 'Thử nghiệm', is_office: false }],
    allBranches: [{ id: 'b9', code: 'CS9', name: 'Thử nghiệm', is_office: false }],
    can: () => true,
    featureOn: () => true,
  }),
}));
vi.mock('../lead/useLeadData', () => ({
  useLeafRows: (filters: Record<string, unknown>) => {
    seen.filters.push(filters);
    return { leaves: {}, more: () => undefined };
  },
  useLeadCatalogs: () => ({ options: () => [], filterOptions: () => [], data: [] }),
}));
vi.mock('../lead/useCatalogs', () => ({
  useLeadCatalogs: () => ({ options: () => [], filterOptions: () => [], data: [] }),
}));
vi.mock('../ghi-danh/useEnrollmentData', () => ({
  useEnrollmentGroupCounts: page,
  useEnrollmentOffCount: () => ({ data: 0 }),
  useEnrollmentHoursCheckCount: () => ({ data: 0 }),
  useEnrollmentPage: page,
  useRefreshEnrollments: () => () => undefined,
}));
vi.mock('../ghi-danh/AssignClassDialog', () => ({ AssignClassDialog: () => null }));
vi.mock('../ghi-danh/enrollConfig', () => ({ buildEnrollConfig: () => ({}) }));
vi.mock('../buoi/sessionConfig', () => ({ buildSessionConfig: () => ({}) }));
vi.mock('../buoi/useSessionData', () => ({
  useRefreshSessions: () => () => undefined,
  useSessionGroupCounts: page,
  useSessionPage: page,
}));
vi.mock('../buoi/bulkDone', () => ({ useBulkDone: () => ({ listProps: {}, dialog: null }) }));
vi.mock('../buoi/SessionPendingView', () => ({ SessionPendingView: () => null }));
vi.mock('./useClassData', () => ({
  useClassRecord: () => ({ data: undefined }),
  KANBAN_STATUSES: [],
  useClassBoard: () => [],
  useClassOffCount: () => ({ data: 0 }),
  useClassCatalogs: () => ({ options: () => [] }),
  useClassFormOptions: () => ({ data: undefined }),
  useClassGroupCounts: page,
  useClassPage: page,
  useRefreshClasses: () => () => undefined,
}));

const { ClassListPage } = await import('./ClassListPage');
const { EnrollmentListPage } = await import('../ghi-danh/EnrollmentListPage');
const { SessionListPage } = await import('../buoi/SessionListPage');

const show = (node: ReactNode, url = '/') =>
  render(<MemoryRouter initialEntries={[url]}>{node}</MemoryRouter>);
const SCREENS: [string, ReactNode][] = [
  ['Lớp', <ClassListPage key="lop" />],
  ['Ghi danh', <EnrollmentListPage key="gd" />],
  ['Buổi học', <SessionListPage key="buoi" />],
];

describe('UX-K02: ô cơ sở thanh trên lọc danh sách Lớp, Ghi danh, Buổi học', () => {
  beforeEach(() => {
    seen.filters = [];
    window.sessionStorage.clear();
  });

  it.each(SCREENS)(
    '%s: đang xem CS9 thì mọi lần gọi máy chủ mang branch_id của CS9, có chip «Cơ sở: CS9»',
    (_n, node) => {
      seen.branch = 'b9';
      show(node);
      expect(seen.filters.length).toBeGreaterThan(0);
      expect(seen.filters.every((f) => f.branch_id === 'b9')).toBe(true);
      expect(screen.getByText('Cơ sở: CS9')).toBeTruthy();
    },
  );

  it.each(SCREENS)('%s: đang xem «Tất cả cơ sở» thì không thêm cơ sở vào bộ lọc', (_n, node) => {
    seen.branch = null;
    show(node);
    expect(seen.filters.every((f) => !('branch_id' in f))).toBe(true);
  });

  it('Buổi học mở từ một lớp: theo lớp đó, không thu hẹp thêm theo ô trên', () => {
    seen.branch = 'b9';
    show(<SessionListPage />, '/?lop=c1');
    expect(seen.filters.every((f) => f.class_id === 'c1' && !('branch_id' in f))).toBe(true);
  });
});
