// Soi UX CSKH dòng 14: Tạo ticket chọn nhóm con nghiệp vụ Chuyển lớp mà công tắc «Chuyển lớp, chuyển cơ sở» TẮT ở cơ sở thì
// báo ngay trên form, trước khi lưu; bật thì không báo. Staging CS9 đang bật nên không thử được trên web (TIEN-DO cskh 14).
import { fireEvent, render, screen } from '@testing-library/react';
import { RouterProvider, createMemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import type { TicketCategory } from './useTicketData';

const flags = vi.hoisted(() => ({ on: new Set<string>(['AFTERSALE']) }));

const CATEGORIES: TicketCategory[] = [
  {
    code: 'NV',
    name: 'Nghiệp vụ',
    kind: 'GROUP',
    parent_code: null,
    ticket_type: 'DN',
    default_priority: null,
    requires_student: false,
  },
  {
    code: 'NV_CL',
    name: 'Chuyển lớp',
    kind: 'SUBGROUP',
    parent_code: 'NV',
    ticket_type: 'DN',
    default_priority: null,
    requires_student: true,
    business_type: 'CHUYEN_LOP',
  },
  {
    code: 'NV_KHAC',
    name: 'Đề nghị khác',
    kind: 'SUBGROUP',
    parent_code: 'NV',
    ticket_type: 'DN',
    default_priority: null,
    requires_student: false,
    business_type: null,
  },
];

vi.mock('./useTicketData', () => ({
  createTicket: vi.fn(),
  useTicketCategories: () => ({ isPending: false, data: CATEGORIES }),
}));
vi.mock('./ticketPeople', () => ({
  toEnrollmentOption: (x: unknown) => x,
  toPersonOption: (x: unknown) => x,
  toSenderOption: (x: unknown) => x,
  useSenderOptions: () => ({ data: undefined }),
  useParentChildren: () => ({ data: undefined }),
  usePeople: () => ({ data: undefined }),
  useStudentEnrollments: () => ({ data: undefined }),
}));
vi.mock('../lead/useCatalogs', () => ({
  useLeadCatalogs: () => ({
    optionsFor: () => [],
    options: () => [],
    filterOptions: () => [],
    name: () => '',
    data: [],
  }),
}));
vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useDb: () => ({}),
}));
vi.mock('../../layout/CrumbTail', () => ({ useCrumbTail: () => undefined }));
vi.mock('../../layout/crumbTrail', () => ({ useNavigateFrom: () => () => undefined }));
vi.mock('../../lib/auth/authContext', () => ({
  useAuth: () => ({ claims: { branchCode: 'CS9' } }),
}));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({
    can: () => true,
    featureOn: (f: string) => flags.on.has(f),
    featureOnAt: (f: string) => flags.on.has(f),
    branchName: () => 'CS9 Thử nghiệm',
  }),
}));
// Ô chọn của khuôn chung đổi thành select thường để bài kiểm chọn được nhóm, nhóm con.
vi.mock('../../ui/OptionalSelect', () => ({
  OptionalSelect: ({
    label,
    value,
    onChange,
    options,
  }: {
    label: string;
    value: string;
    onChange: (v: string) => void;
    options: { value: string; label: string }[];
  }) => (
    <select aria-label={label} value={value} onChange={(e) => onChange(e.target.value)}>
      <option value="">—</option>
      {options.map((o) => (
        <option key={o.value} value={o.value}>
          {o.label}
        </option>
      ))}
    </select>
  ),
}));

const { TicketCreatePage } = await import('./TicketCreatePage');

function pick(subgroup: string) {
  // Trang dùng useBlocker (hỏi Rời trang) nên cần data router.
  const router = createMemoryRouter([{ path: '/crm/ticket/moi', element: <TicketCreatePage /> }], {
    initialEntries: ['/crm/ticket/moi'],
  });
  render(<RouterProvider router={router} />);
  fireEvent.change(screen.getByRole('combobox', { name: 'Nhóm' }), { target: { value: 'NV' } });
  fireEvent.change(screen.getByRole('combobox', { name: 'Nhóm con' }), {
    target: { value: subgroup },
  });
}

describe('Tạo ticket: công tắc Chuyển lớp tắt thì báo trước khi lưu (CSKH 14)', () => {
  it('nhóm con Chuyển lớp, công tắc tắt: hiện dải báo ngay khi chọn', () => {
    flags.on = new Set(['AFTERSALE']);
    pick('NV_CL');
    expect(screen.getByText(/Tính năng Chuyển lớp chưa bật ở cơ sở này\./)).toBeTruthy();
    expect(screen.getByText(/nghiệp vụ sẽ phải đóng làm tay/)).toBeTruthy();
  });
  it('công tắc bật: không báo', () => {
    flags.on = new Set(['AFTERSALE', 'CHUYEN_LOP']);
    pick('NV_CL');
    expect(screen.queryByText(/chưa bật ở cơ sở này/)).toBeNull();
  });
  it('nhóm con không có nghiệp vụ: không báo dù công tắc tắt', () => {
    flags.on = new Set(['AFTERSALE']);
    pick('NV_KHAC');
    expect(screen.queryByText(/chưa bật ở cơ sở này/)).toBeNull();
  });
});
