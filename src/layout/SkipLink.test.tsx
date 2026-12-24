import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { MAIN_ID, SkipLink } from './SkipLink';

describe('SkipLink (Soi UX CSKH 40)', () => {
  it('là liên kết tới vùng nội dung chính', () => {
    render(<SkipLink />);
    const link = screen.getByRole('link', { name: 'Bỏ qua tới nội dung' });
    expect(link.getAttribute('href')).toBe(`#${MAIN_ID}`);
  });
});
