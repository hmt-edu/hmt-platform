// Ô điểm S09 theo artifact (Ra soát 03:48 15/12): ô nhỏ căn giữa, số tô màu theo tình trạng; tình trạng không cần điểm thì ô «–» nét đứt.
import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { ScoreBoxLocked, ScorePicker } from './ScorePicker';

vi.mock('./useHomeworkScale', () => ({ useHomeworkScale: () => ({ max: 10, step: 0.5 }) }));

describe('ScorePicker kiểu ô (artifact S09)', () => {
  it('ô nhỏ 64×36, chữ đậm, màu theo tình trạng; vẫn là danh sách chọn đúng thang', () => {
    render(
      <ScorePicker label="Điểm của A" value={9} onChange={() => undefined} box tone="success" />,
    );
    const box = screen.getByRole('combobox', { name: 'Điểm của A' });
    expect(box.className).toContain('w-16');
    expect(box.className).toContain('h-9');
    expect(box.className).toContain('font-bold');
    // Laptop cổng GV: text-h3 bị thang chữ #1393 nâng 20px, nên cỡ 16px lấy từ lg:text-body (Ra soát 04:49 15/12).
    expect(box.className).toContain('lg:text-body');
    expect(box.className).toContain('text-success');
    expect(box).toHaveProperty('value', '9');
  });
  it('Làm chưa xong tô cam; chưa chọn thì chữ nhạt «—»', () => {
    const { rerender } = render(
      <ScorePicker label="Điểm" value={6} onChange={() => undefined} box tone="warning" />,
    );
    expect(screen.getByRole('combobox').className).toContain('text-warning');
    rerender(
      <ScorePicker label="Điểm" value={null} onChange={() => undefined} box tone="warning" />,
    );
    expect(screen.getByRole('combobox').className).toContain('text-fg-muted');
    expect(screen.getByRole('option', { name: '—' })).toBeTruthy();
  });
  it('kiểu cũ (không box) giữ «Chọn điểm»', () => {
    render(<ScorePicker label="Điểm" value={null} onChange={() => undefined} />);
    expect(screen.getByRole('option', { name: 'Chọn điểm' })).toBeTruthy();
  });
  it('ô khoá «–» có lý do khi rê chuột và cho người đọc màn hình', () => {
    render(<ScoreBoxLocked reason="Chỉ nhập điểm khi Đã chấm hoặc Làm chưa xong" />);
    expect(screen.getByTitle('Chỉ nhập điểm khi Đã chấm hoặc Làm chưa xong')).toBeTruthy();
    expect(screen.getByText('Chỉ nhập điểm khi Đã chấm hoặc Làm chưa xong').className).toBe(
      'sr-only',
    );
  });
});
