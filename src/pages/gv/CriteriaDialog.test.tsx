// Hộp «Mô tả tiêu chí nhận xét» (artifact S07): nội dung lấy từ khung rubric của buổi, mỗi nhóm một tab.
import { cleanup, render, screen, within } from '@testing-library/react';
import { afterEach, expect, it } from 'vitest';
import { CriteriaDialog } from './CriteriaDialog';
import type { ReviewCriterion } from './review';

afterEach(cleanup);

const crit = (id: string, group: string, levels: string[] | null): ReviewCriterion => ({
  criterion_id: id,
  name: `Tiêu chí ${id}`,
  group_code: group,
  enabled: true,
  hint: null,
  levels,
});

it('hiện mô tả mức của nhóm đang chọn, bỏ nhóm không có mô tả', () => {
  render(
    <CriteriaDialog
      open
      onOpenChange={() => undefined}
      criteria={[
        crit('a', 'THAI_DO', ['a1', 'a2', 'a3', 'a4', 'a5']),
        crit('b', 'TIEP_THU', ['b1', 'b2', 'b3', 'b4', 'b5']),
        crit('c', 'VAN_DUNG', null),
      ]}
    />,
  );
  const dialog = screen.getByRole('dialog', { name: 'Mô tả tiêu chí nhận xét' });
  const tabs = within(dialog).getAllByRole('tab');
  expect(tabs.map((t) => t.textContent)).toEqual(['Thái độ', 'Kiến thức']);
  expect(within(dialog).getByText('a5')).toBeTruthy();
  expect(within(dialog).getAllByRole('button', { name: 'Đóng' })).toHaveLength(2); // × ở đầu và nút «Đóng» ở chân (artifact)
});

it('khung chưa có mô tả mức thì báo, không hiện bảng rỗng', () => {
  render(
    <CriteriaDialog open onOpenChange={() => undefined} criteria={[crit('a', 'THAI_DO', null)]} />,
  );
  expect(screen.getByText('Khung nhận xét của buổi này chưa có mô tả mức.')).toBeTruthy();
});
