import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it } from 'vitest';
import { GvBackTitle } from './GvBackTitle';

const show = (crumbs: { label: string; to?: string }[]) =>
  render(
    <MemoryRouter>
      <GvBackTitle crumbs={crumbs} />
    </MemoryRouter>,
  );

describe('GvBackTitle (đầu trang cổng GV một hàng)', () => {
  it('trang cấp 1 chỉ có tên màn, không có «Quay lại»', () => {
    show([{ label: 'Hỗ trợ' }]);
    expect(screen.getByText('Hỗ trợ')).toBeTruthy();
    expect(screen.queryByRole('link', { name: /Quay lại/ })).toBeNull();
  });

  it('trang con: «Quay lại» về mẩu cha, tên màn là mẩu cuối', () => {
    show([{ label: 'Lịch dạy', to: '/gv/lich' }, { label: 'Buổi 21' }]);
    expect(screen.getByRole('link', { name: /Quay lại/ }).getAttribute('href')).toBe('/gv/lich');
    expect(screen.getByText('Buổi 21').getAttribute('aria-current')).toBe('page');
  });

  it('mẩu xa hơn vẫn là liên kết (chỉ cho đọc màn hình), mẩu cha không lặp', () => {
    show([
      { label: 'Lớp học', to: '/gv/lop' },
      { label: 'Lớp 8A', to: '/gv/lop/1' },
      { label: 'Lịch dạy' },
    ]);
    expect(document.querySelectorAll('a[href="/gv/lop"]')).toHaveLength(1);
    expect(document.querySelectorAll('a[href="/gv/lop/1"]')).toHaveLength(1);
  });
});
