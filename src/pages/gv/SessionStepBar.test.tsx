import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { SessionStepBar } from './SessionStepBar';
import { doneStepNumbers } from './sessionSteps';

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
    // «Buổi dạy» cũng tính là xong khi đã sang bước sau (RS-511 L12).
    expect(screen.getAllByText('(xong)')).toHaveLength(2);
  });
});

describe('V3: bước xong lấy từ một nguồn', () => {
  it('doneStepNumbers: bước Xong của buổi đã làm đủ đều được tick', () => {
    const steps = [
      { key: 'attendance', title: '', state: 'DONE', detail: '' },
      { key: 'content', title: '', state: 'DONE', detail: '' },
      { key: 'grading', title: '', state: 'DOING', detail: '' },
      { key: 'homework', title: '', state: 'SKIP', detail: '' },
    ] as const;
    expect(doneStepNumbers([...steps])).toEqual([1, 2]);
  });
});
