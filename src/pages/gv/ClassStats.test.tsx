import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { ClassStats } from './ClassStats';

describe('GV10: ba thẻ số của Lớp của tôi (số do máy chủ tính)', () => {
  it('hiện số máy chủ trả: lớp, chuyên cần Tháng này, học sinh', () => {
    render(<ClassStats stats={{ classes: 5, active: 4, students: 62, attendance_rate: 93.6 }} />);
    expect(screen.getByRole('group', { name: 'Lớp đang dạy' }).textContent).toContain(
      '4 lớp đang học',
    );
    const attendance = screen.getByRole('group', { name: 'Chuyên cần trung bình' });
    expect(attendance.textContent).toContain('94%');
    expect(attendance.textContent).toContain('Tháng này');
    expect(screen.getByRole('group', { name: 'Học sinh phụ trách' }).textContent).toContain(
      '62 em',
    );
  });

  it('chưa có buổi điểm danh tháng này thì «—», không phải 0%', () => {
    render(<ClassStats stats={{ classes: 1, active: 1, students: 10, attendance_rate: null }} />);
    expect(screen.getByRole('group', { name: 'Chuyên cần trung bình' }).textContent).toContain('—');
  });
});
