// UX-K02 (Soi UX 22/12, GD-07): ô «Cơ sở đang xem» ở thanh trên phải là phạm vi của danh sách Sắp hết giờ (mig 940 nhận branch_id).
// Trước khi sửa: chọn CS9 ở ô trên, danh sách vẫn gửi bộ lọc không có cơ sở (859 dòng lẫn CS1, CS2, CS4).
import { act, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';

const seen = vi.hoisted(() => {
  const state: {
    filters: Record<string, unknown>[];
    branch: string | null;
    columns: { key: string; sortable?: boolean; render: (row: unknown) => unknown }[];
    onSortChange: ((next: { key: string; direction: 'asc' | 'desc' } | null) => void) | null;
  } = {
    onSortChange: null,
    filters: [],
    branch: 'b9',
    columns: [],
  };
  return state;
});
const capture = (filters: Record<string, unknown>) => {
  seen.filters.push(filters);
  return { data: { rows: [], total: 0 }, isError: false, isPending: false };
};

vi.mock('../../list/ListScreen', () => ({
  ListScreen: ({
    belowToolbar,
    config,
    onSortChange,
  }: {
    belowToolbar?: ReactNode;
    config: { columns: typeof seen.columns };
    onSortChange?: typeof seen.onSortChange;
  }) => {
    seen.columns = config.columns;
    seen.onSortChange = onSortChange ?? null;
    return <div>{belowToolbar}</div>;
  },
}));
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
  }),
}));
vi.mock('../lead/useLeadData', () => ({
  useLeafRows: (filters: Record<string, unknown>) => {
    seen.filters.push(filters);
    return { leaves: {}, more: () => undefined };
  },
}));
vi.mock('./useExpiringData', () => ({ useExpiringPage: capture, useExpiringGroupCounts: capture }));
// Mig 1059: danh mục Môn và danh sách CSKH cho lọc nâng cao.
vi.mock('../lop/useClassData', () => ({
  useClassCatalogs: () => ({ options: () => [] }),
  useClassFormOptions: () => ({ data: undefined }),
}));

const { ExpiringListPage } = await import('./ExpiringListPage');

const show = () =>
  render(
    <MemoryRouter>
      <ExpiringListPage />
    </MemoryRouter>,
  );

describe('UX-K02: ô cơ sở thanh trên lọc danh sách Sắp hết giờ', () => {
  beforeEach(() => {
    seen.filters = [];
    window.sessionStorage.clear();
  });

  it('đang xem CS9: mọi lần gọi máy chủ mang branch_id của CS9, có chip «Cơ sở: CS9»', () => {
    seen.branch = 'b9';
    show();
    expect(seen.filters.length).toBeGreaterThan(0);
    expect(seen.filters.every((f) => f.branch_id === 'b9')).toBe(true);
    expect(screen.getByText('Cơ sở: CS9')).toBeTruthy();
  });

  it('Soi UX dòng 75: câu giải thích không chèn trên bảng, thu vào nút (i) «Cách tính»', () => {
    seen.branch = 'b9';
    show();
    const tip = screen.getByRole('button', { name: 'Cách tính' });
    expect(tip.getAttribute('title')).toMatch(/Mỗi dòng là một học sinh trong một lớp/);
    expect(screen.queryByText(/Mỗi dòng là một học sinh trong một lớp/)).toBeNull();
  });

  it('đang xem «Tất cả cơ sở»: không thêm cơ sở vào bộ lọc', () => {
    seen.branch = null;
    show();
    expect(seen.filters.every((f) => !('branch_id' in f))).toBe(true);
  });

  it('Soi UX Đào tạo dòng 162: mở màn có sẵn lọc Tình trạng «Hết giờ», «Sắp hết giờ», không tải cả em còn nhiều giờ', () => {
    seen.branch = 'b9';
    show();
    expect(seen.filters.length).toBeGreaterThan(0);
    expect(
      seen.filters.every((f) => JSON.stringify(f.status) === '["HET_GIO","SAP_HET_GIO"]'),
    ).toBe(true);
  });
});

describe('Soi UX Đào tạo dòng 72, 73 (mig 1068)', () => {
  it('Hết giờ dự kiến, Hạn gói sắp được; mã ghi danh là liên kết mở trang ghi danh', () => {
    show();
    const col = (key: string) => seen.columns.find((c) => c.key === key);
    expect(col('end')?.sortable).toBe(true);
    expect(col('validity')?.sortable).toBe(true);
    render(
      <MemoryRouter>
        {
          col('enrollments')?.render({
            enrollment_codes: ['GD000001'],
            enrollments: [{ id: 'e1', code: 'GD000001' }],
          }) as ReactNode
        }
      </MemoryRouter>,
    );
    expect(screen.getByRole('link', { name: 'GD000001' }).getAttribute('href')).toBe(
      '/crm/ghi-danh/e1',
    );
  });

  it('Tester 24/12 dòng 72: bấm tiêu đề «Hết giờ dự kiến», «Hạn gói» thì máy chủ nhận đúng kiểu sắp', () => {
    show();
    const sorts = () => seen.filters.map((f) => f.sort);
    act(() => seen.onSortChange?.({ key: 'end', direction: 'desc' }));
    expect(sorts()).toContain('end_desc');
    act(() => seen.onSortChange?.({ key: 'validity', direction: 'asc' }));
    expect(sorts()).toContain('validity_asc');
    act(() => seen.onSortChange?.({ key: 'student', direction: 'asc' }));
    expect(sorts().at(-1)).toBe('hours_asc');
  });
});
