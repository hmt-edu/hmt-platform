import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { ReviewTrendChart } from './ReviewTrendChart';

// Dữ liệu giả lớp Toán.
const rows = [1, 2, 3, 4, 5, 6, 7].map((n) => ({
  session_id: `s${n}`,
  session_no: n + 10,
  session_date: `2026-11-0${n}`,
  THAI_DO: 4,
  TIEP_THU: 3.9,
  VAN_DUNG: 3.8,
}));

describe('ReviewTrendChart', () => {
  it('không phóng to quá kích thước khung vẽ, để chữ và chấm giữ nguyên cỡ (A-30-102)', () => {
    render(<ReviewTrendChart rows={rows} />);
    const chart = screen.getByRole('img');
    const width = Number(chart.getAttribute('viewBox')?.split(' ')[2]);
    expect(chart.style.maxWidth).toBe(`${width}px`);
  });
});
