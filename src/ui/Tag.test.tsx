import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { Tag } from './Data';

describe('Tag', () => {
  it('mặc định một dòng, cao 22px (các màn khác không đổi)', () => {
    render(<Tag>Thiết bị</Tag>);
    const tag = screen.getByText('Thiết bị');
    expect(tag.className).toContain('whitespace-nowrap');
    expect(tag.classList.contains('h-[22px]')).toBe(true);
    expect(tag.className).not.toContain('max-w-32');
  });

  it('wrap: cho xuống dòng, rộng tối đa 8rem, cao tự giãn', () => {
    render(<Tag wrap>Đề nghị chuyển lớp, chuyển cơ sở</Tag>);
    const tag = screen.getByText('Đề nghị chuyển lớp, chuyển cơ sở');
    expect(tag.className).not.toContain('whitespace-nowrap');
    expect(tag.classList.contains('h-[22px]')).toBe(false);
    expect(tag.className).toContain('max-w-32');
    expect(tag.className).toContain('min-h-[22px]');
    expect(tag.className).toContain('text-left');
  });
});
