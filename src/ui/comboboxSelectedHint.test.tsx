// Soi UX CSKH dòng 47: ô Người gửi chọn xong chỉ còn tên; hai phụ huynh trùng tên thì không kiểm lại được đã chọn đúng người.
import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { Combobox } from './Inputs';

const options = [
  { value: 'p1', label: 'Chị Toán (giả)', hint: 'PH000001 · CS9 · con: Em An' },
  { value: 'p2', label: 'Chị Toán (giả)', hint: 'PH000002 · CS9 · con: Em Bình' },
];

describe('Combobox showSelectedHint', () => {
  it('chọn một: ô hiện tên kèm dòng phụ (mã, cơ sở, con)', () => {
    render(
      <Combobox
        label="Phụ huynh"
        options={options}
        value={['p2']}
        onChange={() => undefined}
        showSelectedHint
      />,
    );
    expect(screen.getByRole('combobox').textContent).toBe(
      'Chị Toán (giả) · PH000002 · CS9 · con: Em Bình',
    );
  });
  it('không bật thì giữ như cũ: chỉ tên', () => {
    render(
      <Combobox label="Phụ huynh" options={options} value={['p2']} onChange={() => undefined} />,
    );
    expect(screen.getByRole('combobox').textContent).toBe('Chị Toán (giả)');
  });
});
