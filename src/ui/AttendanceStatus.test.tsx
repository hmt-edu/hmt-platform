import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { AttendanceLegend, AttendanceStatusButtons } from './AttendanceStatus';
import { attendanceShortLabel } from './attendanceStatusLabel';

const statuses = [
  { value: 'CO_MAT', label: 'Có mặt' },
  { value: 'DI_MUON', label: 'Đi muộn' },
  { value: 'VANG_CO_PHEP', label: 'Vắng có phép' },
  { value: 'VANG_KHONG_PHEP', label: 'Vắng không phép' },
];

describe('nút điểm danh dùng chung (khung GV2-01 mục d)', () => {
  it('một từ «Có / Muộn / Phép / Vắng»; mã lạ hiện tên đầy đủ', () => {
    expect(statuses.map((s) => attendanceShortLabel(s.value, s.label))).toEqual([
      'Có',
      'Muộn',
      'Phép',
      'Vắng',
    ]);
    expect(attendanceShortLabel('MOI', 'Trạng thái mới')).toBe('Trạng thái mới');
  });
  it('aria-label và tooltip là tên đầy đủ, nút đang chọn có aria-pressed', () => {
    const onSelect = vi.fn();
    render(
      <AttendanceStatusButtons
        label="Điểm danh Em A"
        statuses={statuses}
        value="DI_MUON"
        onSelect={onSelect}
      />,
    );
    const group = screen.getByRole('group', { name: 'Điểm danh Em A' });
    const late = screen.getByRole('button', { name: 'Đi muộn' });
    expect(group.contains(late)).toBe(true);
    expect(late.getAttribute('aria-pressed')).toBe('true');
    expect(late.getAttribute('title')).toBe('Đi muộn');
    expect(late.textContent).toBe('Muộn');
    fireEvent.click(screen.getByRole('button', { name: 'Vắng có phép' }));
    expect(onSelect).toHaveBeenCalledWith('VANG_CO_PHEP');
  });
  it('chú giải nêu tên đầy đủ', () => {
    render(<AttendanceLegend statuses={statuses} />);
    expect(screen.getByRole('list', { name: 'Chú giải điểm danh' }).textContent).toContain(
      'Phép= Vắng có phép',
    );
  });
  it('điện thoại xếp 2×2, nút cao 44px; từ 640px một hàng (Chat 17:45, Soi UX Đào tạo 61)', () => {
    render(
      <AttendanceStatusButtons
        label="Điểm danh em A"
        statuses={statuses}
        value={null}
        onSelect={() => undefined}
      />,
    );
    const group = screen.getByRole('group', { name: 'Điểm danh em A' });
    expect(group.className).toContain('grid-cols-2');
    expect(group.className).toContain('sm:flex');
    expect(screen.getByRole('button', { name: 'Vắng có phép' }).className).toContain('min-h-11');
  });
});
