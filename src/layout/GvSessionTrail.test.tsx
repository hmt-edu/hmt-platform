import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { GvSessionTrail } from './GvSessionTrail';
import { sessionRouteOf } from './sessionRoute';

vi.mock('../pages/gv/useSessionContent', () => ({
  useSessionOverview: () => ({
    data: {
      class_id: 'lop1',
      class_name: 'Toán 6 cơ bản S',
      class_code: 'CS5-X',
      branch_name: 'Mỹ Đình',
    },
  }),
}));

describe('GvSessionTrail (đường dẫn các màn buổi dạy)', () => {
  it('nhận ra địa chỉ màn buổi và bước', () => {
    expect(sessionRouteOf('/gv/buoi/abc')).toEqual({ sessionId: 'abc', step: null });
    expect(sessionRouteOf('/gv/buoi/abc/noi-dung')).toEqual({ sessionId: 'abc', step: 'noi-dung' });
    expect(sessionRouteOf('/gv/lop/abc')).toBeNull();
    expect(sessionRouteOf('/gv/buoi/abc/x/y')).toBeNull();
  });

  it('«Buổi dạy › Lớp – Cơ sở › Bước», không có «Quay lại»', () => {
    render(
      <MemoryRouter>
        <GvSessionTrail sessionId="abc" step="cham-nhan-xet" />
      </MemoryRouter>,
    );
    expect(screen.getByRole('link', { name: 'Buổi dạy' }).getAttribute('href')).toBe(
      '/gv/buoi/abc',
    );
    expect(
      screen.getByRole('link', { name: 'Toán 6 cơ bản S – Mỹ Đình' }).getAttribute('href'),
    ).toBe('/gv/lop/lop1');
    expect(screen.getByText('Nhận xét & BTVN').closest('li')?.getAttribute('aria-current')).toBe(
      'page',
    );
    expect(screen.queryByText(/Quay lại/)).toBeNull();
  });

  it('màn Buổi dạy: bước cuối cũng là «Buổi dạy»', () => {
    render(
      <MemoryRouter>
        <GvSessionTrail sessionId="abc" step={null} />
      </MemoryRouter>,
    );
    expect(screen.getAllByText('Buổi dạy')).toHaveLength(2);
  });
});
