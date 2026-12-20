// S07: chấm từ nút «Nhận xét» của nhóm chưa chấm. Lỗi đã gặp: chọn mức đầu tiên thì hộp tự đóng.
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { useState } from 'react';
import { afterEach, expect, it } from 'vitest';
import type { ReviewDraft, ReviewSheet } from './review';
import { ReviewGrid } from './ReviewGrid';

afterEach(cleanup);

const sheet = {
  session: {},
  criteria: ['Tập trung', 'Chủ động'].map((name, i) => ({
    criterion_id: `c${String(i)}`,
    group_code: 'THAI_DO',
    enabled: true,
    name,
  })),
  students: [{ student_id: 's', full_name: 'Em giả A', attendance_code: 'CO_MAT', scores: {} }],
} as unknown as ReviewSheet;

function Harness() {
  const [draft, setDraft] = useState<ReviewDraft>({ cells: {}, notes: {}, enabled: {} });
  return (
    <ReviewGrid
      sheet={sheet}
      draft={draft}
      editable
      onChange={(next) => setDraft(next)}
      onTextBlur={() => undefined}
    />
  );
}

it('chọn mức đầu tiên xong hộp vẫn mở để chấm tiếp', () => {
  render(<Harness />);
  fireEvent.click(screen.getByRole('button', { name: 'Nhận xét Thái độ của Em giả A' }));
  const levels = () => screen.getByRole('group', { name: 'Tập trung của Em giả A' });
  fireEvent.click(levels().querySelectorAll('button')[0]!);
  expect(levels()).toBeTruthy();
  expect(screen.getByRole('group', { name: 'Chủ động của Em giả A' })).toBeTruthy();
});

it('hộp chấm có nút Đóng; mức đang chọn tô màu của mức, chưa chấm gì thì không có chân trống (artifact S07)', () => {
  render(<Harness />);
  fireEvent.click(screen.getByRole('button', { name: 'Nhận xét Thái độ của Em giả A' }));
  expect(screen.queryByText(/Điền mức/)).toBeNull();
  expect(screen.getAllByText('Chưa chọn')).toHaveLength(2);
  const four = () => screen.getAllByRole('button', { name: 'Mức 4' })[0]!;
  fireEvent.click(four());
  expect(four().getAttribute('aria-pressed')).toBe('true');
  expect(four().className).toContain('bg-info-subtle');
  expect(screen.getByRole('button', { name: 'Điền mức 4 cho cả 2' })).toBeTruthy();
  fireEvent.click(screen.getByRole('button', { name: 'Đóng' }));
  expect(screen.queryByRole('group', { name: 'Tập trung của Em giả A' })).toBeNull();
});

it('«Xoá điểm» đưa tiêu chí về «Chưa chọn»; xoá điểm cuối cùng của nhóm thì hộp vẫn mở (thẻ 9.11)', () => {
  render(<Harness />);
  fireEvent.click(screen.getByRole('button', { name: 'Nhận xét Thái độ của Em giả A' }));
  expect(screen.queryByText('Xoá điểm')).toBeNull();
  fireEvent.click(screen.getAllByRole('button', { name: 'Mức 4' })[0]!);
  fireEvent.click(screen.getByRole('button', { name: 'Đóng' }));
  // Mở lại từ ô điểm rồi xoá điểm duy nhất của nhóm.
  fireEvent.click(screen.getByRole('button', { name: '4, Tập trung của Em giả A' }));
  fireEvent.click(screen.getByRole('button', { name: 'Xoá điểm Tập trung của Em giả A' }));
  expect(screen.getAllByText('Chưa chọn')).toHaveLength(2);
  expect(screen.queryByText('Xoá điểm')).toBeNull();
  expect(screen.queryByText(/Điền mức/)).toBeNull();
  fireEvent.click(screen.getByRole('button', { name: 'Đóng' }));
  expect(screen.getByRole('button', { name: 'Nhận xét Thái độ của Em giả A' })).toBeTruthy();
});
