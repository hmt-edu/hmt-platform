import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { AttendanceSegment } from './AttendanceSegment';

const statuses = [
  { code: 'CO_MAT', name: 'Có mặt' },
  { code: 'DI_MUON', name: 'Đi muộn' },
  { code: 'VANG_CO_PHEP', name: 'Vắng có phép' },
  { code: 'VANG_KHONG_PHEP', name: 'Vắng không phép' },
];

describe('AttendanceSegment', () => {
  it('tên đầy đủ cho trình đọc màn hình, chữ ngắn trên nút, chỉ một nút được chọn', () => {
    render(
      <AttendanceSegment
        studentName="Em A"
        statuses={statuses}
        value="DI_MUON"
        onChange={vi.fn()}
      />,
    );
    const radios = screen.getAllByRole('radio');
    expect(radios.map((r) => r.getAttribute('aria-label'))).toEqual(statuses.map((s) => s.name));
    expect(radios.map((r) => r.textContent)).toEqual(['Có', 'Muộn', 'PPhép', 'Vắng']);
    expect(radios.map((r) => r.getAttribute('aria-checked'))).toEqual([
      'false',
      'true',
      'false',
      'false',
    ]);
  });

  it('bấm nút khác thì báo mã mới, bấm lại nút đang chọn thì bỏ chọn', () => {
    const onChange = vi.fn();
    render(
      <AttendanceSegment
        studentName="Em A"
        statuses={statuses}
        value="CO_MAT"
        onChange={onChange}
      />,
    );
    fireEvent.click(screen.getByRole('radio', { name: 'Vắng có phép' }));
    fireEvent.click(screen.getByRole('radio', { name: 'Có mặt' }));
    expect(onChange.mock.calls).toEqual([['VANG_CO_PHEP'], [null]]);
  });

  it('chỉ xem thì khoá cả bốn nút', () => {
    render(
      <AttendanceSegment
        studentName="Em A"
        statuses={statuses}
        value={null}
        disabled
        onChange={vi.fn()}
      />,
    );
    expect(screen.getAllByRole<HTMLButtonElement>('radio').every((r) => r.disabled)).toBe(true);
  });
});
