import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { HmtError } from '../../lib/db';
import { WeekCalendarPage } from './WeekCalendarPage';

const state = vi.hoisted((): { error: unknown } => ({ error: null }));

vi.mock('./useClassData', () => ({
  useWeekSessions: () => ({ isError: true, error: state.error, refetch: vi.fn() }),
}));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({
    viewableBranches: [],
    selectedBranch: 'all',
    defaultBranchId: 'b1',
    roleNames: ['Giáo viên'],
  }),
}));
vi.mock('../../lib/auth/authContext', () => ({ useAuth: () => ({ claims: null }) }));

const open = () =>
  render(
    <MemoryRouter>
      <WeekCalendarPage />
    </MemoryRouter>,
  );

describe('LOP-08: lỗi khi tải lịch tuần', () => {
  it('thiếu quyền: khung «không có quyền», không có nút Thử lại (khung LOP08_quyen)', () => {
    state.error = new HmtError('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lịch tuần.');
    open();
    expect(screen.getByText('Bạn không có quyền xem lịch tuần cơ sở')).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Thử lại' })).toBeNull();
  });
  it('lỗi khác: giữ khung lỗi có Thử lại', () => {
    state.error = new HmtError('HMT_THAM_SO_SAI', 'Khoảng ngày xem lịch không hợp lệ.');
    open();
    expect(screen.getByText('Không tải được lịch tuần')).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Thử lại' })).toBeTruthy();
  });
});
