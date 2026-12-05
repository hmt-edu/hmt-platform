import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it } from 'vitest';
import { ChildCards } from './ChildCards';
import { studentStatusTone } from './custTypes';

const rows = [
  { id: 'h1', code: 'HS000001', full_name: 'Em Một', grade: 8, status: 'DANG_HOC' as const },
  { id: 'h2', code: 'HS000002', full_name: 'Em Hai', grade: null, status: 'BAO_LUU' as const },
];

describe('KH-02: tab Các con là thẻ từng con', () => {
  it('mỗi con một thẻ bấm được tới hồ sơ học sinh, có tên, mã, khối và tình trạng', () => {
    render(
      <MemoryRouter>
        <ChildCards rows={rows} />
      </MemoryRouter>,
    );
    const links = screen.getAllByRole('link');
    expect(links.map((l) => l.getAttribute('href'))).toEqual([
      '/crm/hoc-sinh/h1',
      '/crm/hoc-sinh/h2',
    ]);
    for (const text of ['Em Một', 'HS000001', 'Lớp 8', 'Đang học'])
      expect(links[0]?.textContent).toContain(text);
    expect(links[1]?.textContent).toContain('Bảo lưu');
    expect(links[1]?.textContent).not.toContain('Lớp');
  });
  it('chưa có con thì báo chưa có học sinh', () => {
    render(
      <MemoryRouter>
        <ChildCards rows={[]} />
      </MemoryRouter>,
    );
    expect(screen.getByText('Chưa có học sinh.')).toBeTruthy();
  });
  it('màu tình trạng: đang học xanh, bảo lưu vàng, tiềm năng xanh dương, dừng học xám', () => {
    expect(studentStatusTone('DANG_HOC')).toBe('success');
    expect(studentStatusTone('BAO_LUU')).toBe('warning');
    expect(studentStatusTone('TIEM_NANG')).toBe('info');
    expect(studentStatusTone('DUNG')).toBe('neutral');
  });
});
