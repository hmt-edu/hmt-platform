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
      exportCell={() => null}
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
