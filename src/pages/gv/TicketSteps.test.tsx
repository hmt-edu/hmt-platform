import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { TicketSteps } from './TicketSteps';

const steps = [
  { code: 'MOI', label: 'Mới' },
  { code: 'DA_GIAO', label: 'Đã giao' },
  { code: 'DA_XU_LY', label: 'Đã xử lý' },
];

describe('GV14c: thanh bước yêu cầu', () => {
  it('đủ các bước, bước hiện tại đánh dấu aria-current, chỉ một bước', () => {
    render(<TicketSteps steps={steps} current="DA_GIAO" />);
    expect(screen.getAllByRole('listitem')).toHaveLength(3);
    const now = document.querySelectorAll('[aria-current="step"]');
    expect(now).toHaveLength(1);
    expect(now[0]?.textContent).toContain('Đã giao');
  });
});
