import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { SessionStepBar } from './SessionStepBar';

describe('Thanh năm bước của buổi (canvas S03, S05)', () => {
  it('hiện đủ năm bước, đánh dấu bước hiện tại', () => {
    render(<SessionStepBar current={2} />);
    const items = screen.getAllByRole('listitem');
    expect(items).toHaveLength(5);
    expect(items[2]?.getAttribute('aria-current')).toBe('step');
    expect(items[1]?.getAttribute('aria-current')).toBeNull();
    expect(screen.getByText('Chấm BTVN cũ')).toBeTruthy();
  });

  it('bước đã xong có chữ «xong» cho người đọc màn hình', () => {
    render(<SessionStepBar current={2} done={[1]} />);
    expect(screen.getByText('(xong)')).toBeTruthy();
  });
});
