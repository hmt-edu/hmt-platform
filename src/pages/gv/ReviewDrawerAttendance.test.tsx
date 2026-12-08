// B-30-30 (khung GV2-01_ngan_keo): điểm danh sửa được ngay trong ngăn kéo chấm nhận xét, dùng chung bản nháp của màn buổi.
// Còn điểm danh chưa lưu thì không cho lưu nhận xét (lưu nhận xét có thể làm buổi Done). Dữ liệu giả, không phải dữ liệu thật.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { act, fireEvent, render, screen } from '@testing-library/react';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { ToastContext } from '../../ui/toastContext';
import type { ReviewSheet } from './review';
import { ReviewDrawer, type DrawerAttendance } from './ReviewDrawer';

const rpc = vi.fn();
vi.mock('../../lib/db', () => ({
  rpc: (...args: unknown[]) => rpc(...args) as unknown,
  useDb: () => ({}),
  errorOf: (e: unknown) => ({ message: e instanceof Error ? e.message : 'Lỗi' }),
}));

const STATUSES = [
  { code: 'CO_MAT', name: 'Có mặt' },
  { code: 'DI_MUON', name: 'Đi muộn' },
  { code: 'VANG_CO_PHEP', name: 'Vắng có phép' },
  { code: 'VANG_KHONG_PHEP', name: 'Vắng không phép' },
];

function sheetWith(attendanceCode: string | null): ReviewSheet {
  return {
    session: {
      session_id: 's1',
      status_code: 'DA_CHOT',
      type_code: 'THUONG',
      review_form: 'NHAN_XET',
      session_no: 2,
      session_date: '2026-11-30',
      start_time: '18:00:00',
      end_time: '19:30:00',
      class_code: 'LOP-TOAN-GIA-01',
      subject_name: 'Toán 8',
    },
    criteria: [],
    students: [
      {
        student_id: 'hs1',
        full_name: 'Học sinh Giả Một',
        attendance_code: attendanceCode,
        attendance_name: attendanceCode ? 'Có mặt' : null,
        scores: {},
        comment: null,
        improvement: null,
        average: null,
      },
    ],
  };
}

function attendanceProp(patch: Partial<DrawerAttendance> = {}): DrawerAttendance {
  return {
    statuses: STATUSES,
    value: null,
    changed: false,
    disabled: false,
    saving: false,
    onChoose: vi.fn(),
    ...patch,
  };
}

function setup(sheet: ReviewSheet, attendance: DrawerAttendance | null) {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const wrap = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>
      <ToastContext.Provider value={() => undefined}>{children}</ToastContext.Provider>
    </QueryClientProvider>
  );
  render(
    <ReviewDrawer
      sheet={sheet}
      studentId="hs1"
      onSelect={() => undefined}
      onClose={() => undefined}
      attendance={attendance}
    />,
    { wrapper: wrap },
  );
}

describe('Ngăn kéo chấm nhận xét: điểm danh sửa được (B-30-30)', () => {
  beforeEach(() => rpc.mockReset());

  it('không truyền điểm danh: giữ chữ cũ, không có dải chọn', () => {
    setup(sheetWith(null), null);
    expect(screen.queryByRole('radiogroup')).toBeNull();
    expect(screen.getByText(/Lưu điểm danh ở bảng trước/)).toBeTruthy();
  });

  it('em chưa điểm danh: chọn ngay trong ngăn kéo, báo lên màn buổi', () => {
    const attendance = attendanceProp();
    setup(sheetWith(null), attendance);
    expect(
      screen.getByRole('radiogroup', { name: 'Trạng thái của Học sinh Giả Một' }),
    ).toBeTruthy();
    expect(screen.getByText(/Chọn điểm danh ở trên \(tự lưu\) rồi chấm/)).toBeTruthy();
    fireEvent.click(screen.getByRole('radio', { name: 'Có mặt' }));
    expect(attendance.onChoose).toHaveBeenCalledWith('CO_MAT');
    expect(screen.queryByRole('button', { name: 'Lưu điểm danh' })).toBeNull();
  });

  it('tự lưu (Chat 08/12 23:51): điểm danh trên màn buổi chưa lưu xong thì chờ, chưa gửi nhận xét; không còn nút Lưu', async () => {
    vi.useFakeTimers();
    const attendance = attendanceProp({ value: 'DI_MUON', changed: true });
    setup(sheetWith('CO_MAT'), attendance);
    expect(screen.getByText('Đang lưu điểm danh…')).toBeTruthy();
    expect(screen.queryByRole('button', { name: /^Lưu/ })).toBeNull();
    fireEvent.change(screen.getByLabelText(/Lời nhắn cho phụ huynh/), {
      target: { value: 'Em làm tốt bài phân tích đa thức.' },
    });
    await act(async () => {
      await vi.advanceTimersByTimeAsync(5000);
    });
    expect(rpc).not.toHaveBeenCalled();
    vi.useRealTimers();
  });
});
