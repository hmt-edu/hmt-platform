// Soi UX TS dòng 37 (kiểm staging 23/12): biểu tượng (i) dưới thanh trạng thái bấm không ra gì, chỉ có chữ rê chuột.
import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { InfoTip } from './Detail';

describe('biểu tượng (i)', () => {
  it('bấm thì mở ô chú thích đọc được, không chỉ rê chuột', () => {
    render(<InfoTip text="Stage chỉ đọc, đổi bằng nút bên dưới." />);
    expect(screen.queryByRole('dialog')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Stage chỉ đọc, đổi bằng nút bên dưới.' }));
    expect(screen.getByRole('dialog').textContent).toBe('Stage chỉ đọc, đổi bằng nút bên dưới.');
  });
});
