import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it } from 'vitest';
import { GvStatCard } from './GvStatCard';

describe('thẻ số cổng Giáo viên (artifact)', () => {
  it('có nhãn, số, dòng phụ và link «Xem …» trỏ đúng địa chỉ', () => {
    render(
      <MemoryRouter>
        <GvStatCard
          label="Số học sinh"
          value="14"
          note="cả lớp"
          icon="user"
          tone="info"
          link={{ to: '/gv/lop', text: 'Xem danh sách →' }}
        />
      </MemoryRouter>,
    );
    expect(screen.getByRole('group', { name: 'Số học sinh' })).toBeTruthy();
    expect(screen.getByText('14')).toBeTruthy();
    expect(screen.getByText('cả lớp')).toBeTruthy();
    expect(screen.getByRole('link', { name: 'Xem danh sách →' }).getAttribute('href')).toBe(
      '/gv/lop',
    );
  });
  it('không link thì không có đường dẫn', () => {
    render(
      <MemoryRouter>
        <GvStatCard label="Chuyên cần" value="92%" icon="check" tone="success" />
      </MemoryRouter>,
    );
    expect(screen.queryByRole('link')).toBeNull();
  });
  it('iconSide=left đặt ô biểu tượng trước chữ (Lớp của tôi, Lớp chi tiết)', () => {
    render(
      <GvStatCard label="Chuyên cần" value="92%" icon="check" tone="success" iconSide="left" />,
    );
    const row = screen.getByRole('group', { name: 'Chuyên cần' }).firstElementChild!;
    expect(row.firstElementChild?.getAttribute('aria-hidden')).toBe('true');
  });
});
