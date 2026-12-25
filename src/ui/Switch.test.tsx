// Công tắc dùng chung (Q-197): đọc được trạng thái, chỉ xem thì không đổi, có nhãn thì bấm đổi.
import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { Switch, SwitchControl } from './Switch';

describe('công tắc', () => {
  it('có nhãn: tên đọc là nhãn, bấm thì báo giá trị mới', () => {
    const onChange = vi.fn();
    render(<Switch label="Kêu" checked={false} onChange={onChange} />);
    const sw = screen.getByRole('switch', { name: 'Kêu' });
    expect(sw.getAttribute('aria-checked')).toBe('false');
    fireEvent.click(sw);
    expect(onChange).toHaveBeenCalledWith(true);
  });
  it('trong bảng chỉ để xem: bấm không đổi, không mờ', () => {
    const onChange = vi.fn();
    render(<SwitchControl readOnly checked label="Đang bật: Cơ hội mới" onChange={onChange} />);
    const sw = screen.getByRole('switch', { name: 'Đang bật: Cơ hội mới' });
    fireEvent.click(sw);
    expect(onChange).not.toHaveBeenCalled();
    expect(sw.getAttribute('aria-readonly')).toBe('true');
    expect((sw as HTMLButtonElement).disabled).toBe(false);
  });
});
