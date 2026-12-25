// Đường dẫn trên thanh trên (Soi UX Đào tạo dòng 28): thiếu chỗ thì mục cha ngay trước (mã lớp dài) co trước, mục cuối luôn thấy chữ.
import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it } from 'vitest';
import { Breadcrumbs } from './Breadcrumbs';

describe('Breadcrumbs', () => {
  it('mục cha ngay trước co được, mục cuối co rất ít, các mục đầu giữ nguyên', () => {
    render(
      <MemoryRouter>
        <Breadcrumbs
          crumbs={[
            { label: 'Đào tạo', to: '/crm/dao-tao' },
            { label: 'Lớp học', to: '/crm/lop' },
            { label: 'CS9-2627-TOAN-K09-CB-A-002', to: '/crm/lop/x' },
            { label: 'Học sinh' },
          ]}
        />
      </MemoryRouter>,
    );
    const items = screen.getAllByRole('listitem');
    expect(items[0]?.className).toContain('shrink-0');
    // Dòng 172: dưới 1400px (ô đường dẫn khoảng 200px ở 1280) các mục đầu ẩn, chỉ còn mục cha và trang hiện tại.
    expect(items[0]?.className).toContain('hidden min-[1400px]:flex');
    expect(items[1]?.className).toContain('hidden min-[1400px]:flex');
    expect(items[2]?.className).not.toContain('hidden');
    expect(items[3]?.className).not.toContain('hidden');
    // Tester 17:31 (390px): mục cha đứng đầu thì không có dấu «›» trước nó; mục cuối co hết cỡ để cắt «…».
    expect(items[2]?.querySelector('svg')?.getAttribute('class')).toContain(
      'hidden min-[1400px]:block',
    );
    // Soát 390 (Chat 21:00): điện thoại mục cha là nút «‹» (tên đọc vẫn đủ), mục cuối không có mũi tên trước.
    expect(items[3]?.querySelector('svg')?.getAttribute('class')).toContain('max-sm:hidden');
    const parent = screen.getByRole('link', { name: 'CS9-2627-TOAN-K09-CB-A-002' });
    expect(parent.className).toContain('max-sm:size-11');
    expect(parent.querySelector('span')?.className).toContain('max-sm:sr-only');
    expect(items[3]?.className).toContain('min-w-0 shrink');
    // Dòng 164: mục cha có bề rộng tối thiểu, không co về 0 thành mục trống.
    expect(items[2]?.className).toContain('min-w-12');
    expect(items[2]?.className).not.toContain('shrink-0');
    // Dòng 172 (Code F 20:39 25/12): mã ticket ở mục cuối bị cắt khi mục cha chưa co hết: mục cha co mạnh, mục cuối
    // không dùng hệ số co dưới 1 (flexbox chỉ chia một phần chỗ thiếu, phần còn lại tràn), có title.
    expect(items[2]?.className).toContain('shrink-[1000]');
    expect(items[3]?.className).not.toMatch(/shrink-\[0\./);
    expect(screen.getByText('Học sinh').getAttribute('aria-current')).toBe('page');
    expect(screen.getByText('Học sinh').getAttribute('title')).toBe('Học sinh');
  });

  it('mục cha là nhóm menu không bấm được (trang danh sách): điện thoại ẩn nhóm và dấu «›», tên trang đọc trọn (Chat 22:12)', () => {
    render(
      <MemoryRouter>
        <Breadcrumbs crumbs={[{ label: 'Tổng quan' }, { label: 'Việc của tôi' }]} />
      </MemoryRouter>,
    );
    const items = screen.getAllByRole('listitem');
    expect(items[0]?.className).toContain('max-sm:hidden');
    expect(items[1]?.querySelector('svg')?.getAttribute('class')).toContain('max-sm:hidden');
    expect(items[1]?.className).not.toContain('hidden');
  });
});
