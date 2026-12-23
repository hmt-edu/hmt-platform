import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { GvStatusChip } from './GvStatusChip';
import { ticketStatusTone } from './gvStatusTone';

describe('chip trạng thái ticket cổng Giáo viên có màu (artifact GV14a)', () => {
  it('đang xử lý cam, chờ thông tin xanh dương, đã xử lý xanh lá, đã đóng và mã lạ xám', () => {
    expect(ticketStatusTone('MOI')).toBe('brand');
    expect(ticketStatusTone('DANG_XU_LY')).toBe('brand');
    expect(ticketStatusTone('CHO_THONG_TIN')).toBe('info');
    expect(ticketStatusTone('DA_XU_LY')).toBe('success');
    expect(ticketStatusTone('DA_DONG')).toBe('neutral');
    expect(ticketStatusTone('MA_LA')).toBe('neutral');
  });
  it('hiện chữ trạng thái (không chỉ dùng màu)', () => {
    render(<GvStatusChip tone="info">Chờ thông tin</GvStatusChip>);
    expect(screen.getByText('Chờ thông tin')).toBeTruthy();
  });
});

it('chip viên thuốc trung tính của cổng GV dùng xám LẠNH của canvas (S03, Chat 10:50 17/12)', () => {
  render(
    <GvStatusChip tone="neutral" pill>
      Chưa điểm danh
    </GvStatusChip>,
  );
  const chip = screen.getByText('Chưa điểm danh').parentElement;
  expect(chip?.className).toContain('var(--gv-cool-100)');
  expect(chip?.className).not.toContain('bg-surface-subtle');
});
