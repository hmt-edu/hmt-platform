// BUOI-11 Điểm danh buổi (Soi UX Đào tạo dòng 62, Chat 23:01): nút ghi chữ ngắn «Có / Muộn / Phép / Vắng» như màn Điểm danh; tên đủ ở title và tên đọc.
import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { StatusSegment } from './SessionOpsPage';

const statuses = [
  { code: 'CO_MAT', name: 'Có mặt' },
  { code: 'DI_MUON', name: 'Đi muộn' },
  { code: 'VANG_CO_PHEP', name: 'Vắng có phép' },
  { code: 'VANG_KHONG_PHEP', name: 'Vắng không phép' },
];

describe('nút điểm danh vận hành', () => {
  it('chữ ngắn trên nút, tên đầy đủ ở title và tên đọc', () => {
    render(
      <StatusSegment
        name="Em Toán"
        statuses={statuses as never}
        value="DI_MUON"
        disabled={false}
        narrow={false}
        onSelect={() => {}}
      />,
    );
    const late = screen.getByRole('button', { name: 'Đi muộn' });
    expect(late.textContent).toBe('Muộn');
    expect(late.getAttribute('title')).toBe('Đi muộn');
    expect(late.getAttribute('aria-pressed')).toBe('true');
    expect(screen.getByRole('button', { name: 'Vắng không phép' }).textContent).toBe('Vắng');
  });
});
