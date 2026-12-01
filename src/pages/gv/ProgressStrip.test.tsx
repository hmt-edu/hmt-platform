import { render, screen, within } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { ProgressStrip } from './ProgressStrip';

describe('ProgressStrip', () => {
  it('mỗi việc một ô, đủ nhãn, giá trị và dòng phụ', () => {
    render(
      <ProgressStrip
        cards={[
          { key: 'grading', label: 'Nhận xét', value: '6/8', note: 'Còn 2 em', tone: 'warning' },
          {
            key: 'deadline',
            label: 'Hạn hoàn tất',
            value: '05:15',
            note: 'còn 7 giờ 50 phút',
            tone: 'muted',
          },
        ]}
      />,
    );
    const items = within(screen.getByRole('list', { name: 'Tiến độ buổi dạy' })).getAllByRole(
      'listitem',
    );
    expect(items).toHaveLength(2);
    expect(items[0]?.textContent).toBe('Nhận xét6/8Còn 2 em');
    expect(items[1]?.textContent).toBe('Hạn hoàn tất05:15còn 7 giờ 50 phút');
  });

  it('chỉ ô được giao việc mới là nút, bấm thì gọi đúng việc', () => {
    const go = vi.fn();
    render(
      <ProgressStrip
        cards={[
          {
            key: 'homework',
            label: 'BTVN buổi trước',
            value: '0/4',
            note: 'Còn 4 em',
            tone: 'warning',
          },
          { key: 'grading', label: 'Nhận xét', value: '6/8', note: 'Còn 2 em', tone: 'warning' },
        ]}
        onSelect={{ homework: go }}
      />,
    );
    const buttons = screen.getAllByRole('button');
    expect(buttons).toHaveLength(1);
    buttons[0]!.click();
    expect(go).toHaveBeenCalledTimes(1);
  });
});
