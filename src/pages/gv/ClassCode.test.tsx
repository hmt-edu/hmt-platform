import { render } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { ClassCode } from './ClassCode';

describe('ClassCode (mã lớp trong thẻ buổi: xuống dòng ở «-», không cắt)', () => {
  it('giữ nguyên chữ mã lớp và chèn chỗ ngắt dòng sau mỗi dấu «-»', () => {
    const { container } = render(<ClassCode code="ANH-K07-CB-A-002" />);
    expect(container.textContent).toBe('ANH-K07-CB-A-002');
    expect(container.querySelectorAll('wbr')).toHaveLength(4);
  });

  it('mã không có «-» thì không chèn chỗ ngắt', () => {
    const { container } = render(<ClassCode code="LOP1" />);
    expect(container.textContent).toBe('LOP1');
    expect(container.querySelectorAll('wbr')).toHaveLength(0);
  });
});
