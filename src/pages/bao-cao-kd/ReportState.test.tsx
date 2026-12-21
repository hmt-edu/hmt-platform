import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { PaceLagRow } from './charts/parts';
import { EmptyNote, ErrorCard } from './ReportState';

describe('bộ chữ trạng thái chung của Báo cáo Kinh doanh (14.5)', () => {
  it('rỗng: «Chưa có dữ liệu trong kỳ này.»', () => {
    render(<EmptyNote />);
    expect(screen.getByText('Chưa có dữ liệu trong kỳ này.')).toBeTruthy();
  });

  it('lỗi: «Chưa tải được số liệu.» và nút «Tải lại» gọi lại', () => {
    const retry = vi.fn();
    render(<ErrorCard onRetry={retry} />);
    expect(screen.getByRole('alert').textContent).toContain('Chưa tải được số liệu.');
    fireEvent.click(screen.getByRole('button', { name: 'Tải lại' }));
    expect(retry).toHaveBeenCalledTimes(1);
  });
});

describe('dòng «Chậm nhịp» dưới ô KPI (14.5)', () => {
  const cs = (code: string, ratio: number, status: 'g' | 'w' | 'b' | null) => ({
    code,
    name: `Cơ sở giả ${code}`,
    slot: Number(code.slice(2)),
    ratio,
    status,
  });

  it('liệt kê cơ sở chưa đạt nhịp, chậm nhất trước, kèm % đạt', () => {
    const { container } = render(
      <PaceLagRow items={[cs('CS1', 0.7, 'g'), cs('CS2', 0.55, 'w'), cs('CS4', 0.4, 'b')]} />,
    );
    const row = container.querySelector('.k-cs');
    expect(row?.textContent).toBe('Chậm nhịp:CS4 40%CS2 55%');
    expect(container.querySelector('[data-cs="4"]')?.getAttribute('title')).toBe('Cơ sở giả CS4');
  });

  it('mọi cơ sở đạt nhịp: «Cả n cơ sở đạt nhịp»; cơ sở chưa đủ số không tính', () => {
    const { container } = render(
      <PaceLagRow items={[cs('CS1', 0.9, 'g'), cs('CS2', 0.8, 'g'), cs('CS5', 0, null)]} />,
    );
    expect(container.querySelector('.k-cs')?.textContent).toBe('Cả 2 cơ sở đạt nhịp');
  });

  it('không cơ sở nào đủ số thì không có dòng', () => {
    const { container } = render(<PaceLagRow items={[cs('CS1', 0, null)]} />);
    expect(container.querySelector('.k-cs')).toBeNull();
  });
});
