import { fireEvent, render, screen } from '@testing-library/react';
import { useState } from 'react';
import { describe, expect, it } from 'vitest';
import { GvPillTabs } from './GvPillTabs';

function Demo() {
  const [value, setValue] = useState('a');
  return (
    <GvPillTabs
      label="Chi tiết lớp"
      value={value}
      onChange={setValue}
      items={[
        { value: 'a', label: 'Tổng quan', content: <p>Nội dung A</p> },
        { value: 'b', label: 'Học sinh', count: 14, content: <p>Nội dung B</p> },
      ]}
    />
  );
}

describe('tab viên thuốc cổng Giáo viên (artifact)', () => {
  it('bấm đổi tab, hiện nội dung và số đếm', () => {
    render(<Demo />);
    expect(screen.getByText('Nội dung A')).toBeTruthy();
    expect(screen.getByText('14')).toBeTruthy();
    fireEvent.mouseDown(screen.getByRole('tab', { name: /Học sinh/ }), {
      button: 0,
      ctrlKey: false,
    });
    expect(screen.getByRole('tab', { name: /Học sinh/ }).getAttribute('aria-selected')).toBe(
      'true',
    );
    expect(screen.getByText('Nội dung B')).toBeTruthy();
  });
});
