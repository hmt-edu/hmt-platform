import { fireEvent, render, screen, within } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { ChoiceButton } from './ChoiceButton';
import { CriterionRow } from './CriterionRow';
import { saveHint } from './reviewLayout';
import type { Cell, ReviewCriterion } from './review';

const criterion: ReviewCriterion = {
  criterion_id: 'c1',
  name: 'Tập trung',
  group_code: 'THAI_DO',
  enabled: true,
  hint: null,
  levels: [
    'Mất tập trung',
    'Hay lơ đãng',
    'Tập trung khi được nhắc',
    'Tập trung suốt buổi',
    'Rất tập trung',
  ],
};

function row(cell: Cell, editable = true, onChange = vi.fn()) {
  render(
    <CriterionRow
      criterion={criterion}
      enabled
      cell={cell}
      editable={editable}
      onChange={onChange}
      studentName="An"
    />,
  );
  return { group: screen.getByRole('group', { name: 'Tập trung của An' }), onChange };
}

describe('CriterionRow một hàng như canvas GV2-01_ngan_keo (B-30-81, NX-1)', () => {
  it('ô chưa chọn không in câu «Chưa đánh giá» lặp lại, không có nút Bỏ chọn', () => {
    row({ state: 'CHUA_DANH_GIA', score: null });
    expect(screen.queryByText(/Chưa đánh giá/)).toBeNull();
    expect(screen.queryByRole('button', { name: 'Bỏ chọn' })).toBeNull();
  });

  it('đã chọn mức thì in «Mức N: mô tả» và có «Bỏ chọn» về Chưa đánh giá', () => {
    const { group, onChange } = row({ state: 'DA_DANH_GIA', score: 4 });
    expect(screen.getByText('Mức 4: Tập trung suốt buổi')).toBeTruthy();
    expect(within(group).getByRole('button', { name: 'Mức 4' }).getAttribute('aria-pressed')).toBe(
      'true',
    );
    fireEvent.click(screen.getByRole('button', { name: 'Bỏ chọn' }));
    expect(onChange).toHaveBeenCalledWith({ state: 'CHUA_DANH_GIA', score: null });
  });

  it('chỉ xem: nút khoá nhưng mức đã chấm vẫn mang dấu đang chọn (RO-1), không có Bỏ chọn', () => {
    const { group } = row({ state: 'DA_DANH_GIA', score: 3 }, false);
    const chosen = within(group).getByRole<HTMLButtonElement>('button', { name: 'Mức 3' });
    const other = within(group).getByRole<HTMLButtonElement>('button', { name: 'Mức 2' });
    expect(chosen.disabled).toBe(true);
    expect(chosen.getAttribute('aria-pressed')).toBe('true');
    expect(chosen.className).toContain('aria-pressed:bg-action');
    expect(other.getAttribute('aria-pressed')).toBe('false');
    expect(screen.queryByRole('button', { name: 'Bỏ chọn' })).toBeNull();
  });

  it('anh Trường 08/12 23:44: không còn «Chưa đủ căn cứ», không chữ «Chưa chấm»; ô cũ «Chưa đủ căn cứ» hiện như chưa chọn', () => {
    const { group } = row({ state: 'CHUA_DU_CAN_CU', score: null });
    expect(within(group).queryByRole('button', { name: 'Chưa đủ căn cứ' })).toBeNull();
    expect(screen.queryByText(/Chưa chấm|Chưa đủ căn cứ/)).toBeNull();
    expect(within(group).queryByRole('button', { pressed: true })).toBeNull();
  });

  it('rê chuột vào một mức hiện lời văn của mức đó', () => {
    const { group } = row({ state: 'CHUA_DANH_GIA', score: null });
    expect(within(group).getByRole('button', { name: 'Mức 2' }).getAttribute('title')).toBe(
      'Hay lơ đãng',
    );
  });
});

describe('ChoiceButton (NX-7, RO-1)', () => {
  it('đang chọn không tô nền cam của nút hành động, kể cả khi khoá', () => {
    render(
      <ChoiceButton selected disabled>
        Đã chấm
      </ChoiceButton>,
    );
    const button = screen.getByRole('button', { name: 'Đã chấm' });
    expect(button.getAttribute('aria-pressed')).toBe('true');
    expect(button.className).toContain('aria-pressed:bg-selected');
    expect(button.className).not.toContain('bg-action');
  });
});

describe('saveHint: nút Lưu khoá thì nói lý do (NX-4)', () => {
  it('ba trường hợp', () => {
    expect(saveHint({ editable: true, dirty: true })).toBe('Chưa lưu');
    expect(saveHint({ editable: true, dirty: false })).toBe('Chưa có thay đổi để lưu');
    expect(saveHint({ editable: false, dirty: false })).toMatch(/^Chỉ xem/);
  });
});
