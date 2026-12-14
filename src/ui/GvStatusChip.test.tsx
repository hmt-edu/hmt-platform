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
