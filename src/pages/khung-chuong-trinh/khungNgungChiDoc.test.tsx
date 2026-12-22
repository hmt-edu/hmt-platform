// Soi UX Đào tạo (dòng 87): khung Ngừng chỉ xem và có nút Dùng lại; «Nhập từ file» bấm được, nói lý do (HMT-13).
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import type { FrameDetail } from './lessonLogic';
import { LessonListPage } from './LessonListPage';

let status: FrameDetail['frame']['status_code'] = 'DANG_DUNG';
const setActive = vi.fn(() => Promise.resolve());
vi.mock('../../nav/AccessContext', () => ({ useAccess: () => ({ can: () => true }) }));
vi.mock('../../lib/db', () => ({ useDb: () => ({}), errorOf: (e: unknown) => e }));
vi.mock('../../ui/toastContext', () => ({ useToast: () => () => undefined }));
vi.mock('../../layout/CrumbTail', () => ({ useCrumbTail: () => undefined }));
vi.mock('./useFrameData', () => ({
  useFrameDetail: () => ({
    isError: false,
    isPending: false,
    data: {
      frame: {
        id: 'k1',
        code: 'TOAN-K09-NC-2728',
        status_code: status,
        version: 1,
        year_code: '2728',
        subject_name: 'Toán',
        grade_name: 'Khối 9',
        level_name: 'Nâng cao',
      },
      lessons: [{ id: 'b1', position: 1, code: 'B01', title: 'Bài một', hint: null }],
    } satisfies FrameDetail,
  }),
  useRefreshFrame: () => () => Promise.resolve(),
  useRefreshFrames: () => () => Promise.resolve(),
  setFrameActive: (...args: unknown[]) => setActive(...(args as [])),
  saveLesson: vi.fn(),
  reorderLessons: vi.fn(),
}));

const show = () =>
  render(
    <MemoryRouter initialEntries={['/k/k1']}>
      <Routes>
        <Route path="/k/:id" element={<LessonListPage />} />
      </Routes>
    </MemoryRouter>,
  );

describe('Khung chương trình: danh sách bài', () => {
  it('khung Đang dùng: sửa được; «Nhập từ file» bấm được và nói lý do', () => {
    status = 'DANG_DUNG';
    show();
    expect(screen.getByRole('button', { name: 'Thêm bài' })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Sửa' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Dùng lại' })).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Nhập từ file' }));
    expect(screen.getByText(/Nhập bài từ file chưa dùng được/)).toBeTruthy();
  });

  it('chặn: khung Ngừng chỉ xem (không Thêm bài, Sửa, Lên, Xuống); Dùng lại gọi máy chủ', async () => {
    status = 'NGUNG';
    show();
    for (const name of ['Thêm bài', 'Sửa', 'Nhập từ file']) {
      expect(screen.queryByRole('button', { name })).toBeNull();
    }
    expect(screen.queryByRole('button', { name: 'Đưa B01 lên' })).toBeNull();
    expect(screen.getByText(/Khung đang Ngừng nên chỉ xem/)).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Dùng lại' }));
    await waitFor(() => expect(setActive).toHaveBeenCalledWith({}, 'k1', true));
  });
});
