import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { ClassRequestsTab } from './ClassRequestsTab';

const ticket = (id: string, title: string, can_open: boolean) => ({
  id,
  code: `HT-${id}`,
  title,
  status_code: 'DANG_XU_LY',
  created_at: '2026-11-29T03:00:00Z',
  can_open,
});

vi.mock('./useClassTickets', () => ({
  useClassTickets: () => ({
    isError: false,
    isPending: false,
    data: { total: 2, rows: [ticket('1', 'Mở được', true), ticket('2', 'Của người khác', false)] },
  }),
}));

describe('GV2-05 tab Yêu cầu', () => {
  it('chỉ yêu cầu mở được mới là liên kết; nút Tạo yêu cầu điền sẵn lớp', () => {
    render(
      <MemoryRouter>
        <ClassRequestsTab classId="lop-1" />
      </MemoryRouter>,
    );
    expect(screen.getByRole('link', { name: 'Mở được' }).getAttribute('href')).toBe('/gv/ho-tro/1');
    expect(screen.queryByRole('link', { name: 'Của người khác' })).toBeNull();
    expect(screen.getByRole('link', { name: 'Tạo yêu cầu' }).getAttribute('href')).toBe(
      '/gv/ho-tro/tao?class_id=lop-1&tu=lop',
    );
  });
});
