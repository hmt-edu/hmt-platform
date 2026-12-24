import { fireEvent, render, screen, within } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { HmtError } from '../../lib/db';
import { vnDayBounds } from '../../lib/vnDay';
import type { WeekSession } from './classTypes';
import { WeekCalendarPage } from './WeekCalendarPage';
import { weekDays, weekStart } from './weekLogic';

const state = vi.hoisted((): { error: unknown; data: WeekSession[] | null } => ({
  error: null,
  data: null,
}));

vi.mock('./useClassData', () => ({
  useWeekSessions: () =>
    state.data
      ? { data: state.data, isPending: false, isError: false }
      : { isError: true, error: state.error, refetch: vi.fn() },
}));
vi.mock('../../nav/AccessContext', () => ({
  useAccess: () => ({
    viewableBranches: [],
    selectedBranch: 'all',
    defaultBranchId: 'b1',
    roleNames: ['Giáo viên'],
    setSelectedBranch: () => undefined,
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

// Soi UX Đào tạo dòng 146 (khung SOI2_BUOI04_*); bài do Code D viết sẵn (21:50), gộp vào tệp này.
const monday = weekStart(vnDayBounds().dateKey);
const day = weekDays(monday)[0] ?? monday;
const mk = (i: number, room: string | null): WeekSession =>
  ({
    session_id: `s${i}`,
    class_code: `CS9-2627-TOAN-K09-CB-A-00${i}`,
    session_date: day,
    start_time: `1${i}:00:00`,
    end_time: `1${i}:30:00`,
    room_name: room,
    teacher_name: null,
    group_id: null,
    room_clash: false,
    teacher_clash: false,
  }) as WeekSession;

describe('Lịch tuần: hàng «Chưa có phòng» (dòng 146)', () => {
  it('câu báo, hàng thu gọn thành số buổi, bấm mở thì hiện 4 buổi và «+2 buổi nữa»', () => {
    state.data = [mk(1, 'P101'), ...[2, 3, 4, 5, 6, 7].map((i) => mk(i, null))];
    try {
      open();
      expect(screen.getByText('6/7 buổi chưa có phòng')).toBeTruthy();
      const head = screen.getByRole('button', { name: /Chưa có phòng/ });
      expect(head.getAttribute('aria-expanded')).toBe('false');
      expect(screen.queryByRole('link', { name: /A-002/ })).toBeNull();
      const rows = screen.getAllByRole('row');
      expect(within(rows[rows.length - 1] as HTMLElement).getAllByText('6 buổi').length).toBe(2);

      fireEvent.click(head);
      expect(
        screen.getByRole('button', { name: /Chưa có phòng/ }).getAttribute('aria-expanded'),
      ).toBe('true');
      expect(screen.getByRole('link', { name: /A-002/ })).toBeTruthy();
      expect(screen.queryByRole('link', { name: /A-006/ })).toBeNull();
      fireEvent.click(screen.getByRole('button', { name: '+2 buổi nữa' }));
      expect(screen.getByRole('link', { name: /A-007/ })).toBeTruthy();
    } finally {
      state.data = null;
    }
  });
});

// Mig 1082 (Q-176): xếp phòng sai luật bị CHẶN khi lưu buổi; lịch tuần không được ghi «không chặn» nữa.
describe('Lịch tuần: câu trùng phòng theo luật phòng mới (mig 1082)', () => {
  it('khung vàng nói lưu buổi sai luật phòng học bị chặn, không còn «không chặn»', () => {
    state.data = [
      { ...mk(1, 'P101'), room_clash: true },
      { ...mk(2, 'P101'), room_clash: true },
    ];
    try {
      open();
      expect(
        screen.getByText(/sai luật phòng học hay trùng giờ\s+giáo viên thì bị chặn/),
      ).toBeTruthy();
      expect(screen.queryByText(/không chặn/)).toBeNull();
    } finally {
      state.data = null;
    }
  });
});
