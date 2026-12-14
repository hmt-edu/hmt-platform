import { render } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { GvAvatar } from './GvAvatar';
import { initialsOf } from './gvInitials';

describe('ô chữ tắt cổng Giáo viên (artifact)', () => {
  it('lấy chữ đầu của hai từ cuối, bỏ phần trong ngoặc, tên rỗng thì «?»', () => {
    expect(initialsOf('Phạm Ngọc Nam')).toBe('NN');
    expect(initialsOf('Trần Minh (lớp 8A)')).toBe('TM');
    expect(initialsOf('An')).toBe('A');
    expect(initialsOf('  ')).toBe('?');
  });
  it('chữ vẽ bằng CSS, không nằm trong DOM; chữ cho sẵn thắng tên', () => {
    const { container } = render(<GvAvatar name="Phạm Ngọc Nam" text="8A" />);
    const el = container.firstElementChild as HTMLElement;
    expect(el.dataset.initials).toBe('8A');
    expect(el.textContent).toBe('');
    expect(el.getAttribute('aria-hidden')).toBe('true');
  });
});
