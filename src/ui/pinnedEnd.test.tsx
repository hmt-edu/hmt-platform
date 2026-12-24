// Bảng chung: cột ghim phải (Soi UX Đào tạo dòng 165, 166): cột nút thao tác dính mép phải khi bảng cuộn ngang ở màn 1280.
import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { Table, type Column } from './Data';

type Row = { id: string; name: string };
const columns: Column<Row>[] = [
  { key: 'name', header: 'Tên', cell: (r) => r.name },
  {
    key: 'actions',
    header: 'Xử lý',
    pinnedEnd: true,
    cell: () => <button type="button">Duyệt</button>,
  },
];

describe('cột ghim phải', () => {
  it('tiêu đề và ô của cột pinnedEnd dính phải, cột khác không', () => {
    render(
      <Table
        caption="Thử"
        columns={columns}
        rows={[{ id: '1', name: 'Em Toán' }]}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.name}
        empty="Trống"
      />,
    );
    const head = screen.getByRole('columnheader', { name: 'Xử lý' });
    expect(head.className).toContain('sticky');
    expect(head.className).toContain('right-0');
    const cell = screen.getByRole('button', { name: 'Duyệt' }).closest('td');
    expect(cell?.className).toContain('right-0');
    expect(screen.getByRole('columnheader', { name: 'Tên' }).className).not.toContain('right-0');
  });
  it('cột pinnedEnd không đứng cuối thì không ghim (Soi UX Đào tạo dòng 171: cột giữa trượt đè tên khi cuộn)', () => {
    const middle: Column<Row>[] = [
      { key: 'name', header: 'Tên', cell: (r) => r.name },
      {
        key: 'ops',
        header: 'Vận hành',
        pinnedEnd: true,
        cell: () => <button type="button">Có</button>,
      },
      { key: 'note', header: 'Ghi chú', cell: () => 'Toán' },
    ];
    render(
      <Table
        caption="Thử giữa"
        columns={middle}
        rows={[{ id: '1', name: 'Em Toán' }]}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.name}
        empty="Trống"
      />,
    );
    expect(screen.getByRole('columnheader', { name: 'Vận hành' }).className).not.toContain(
      'sticky',
    );
    expect(screen.getByRole('button', { name: 'Có' }).closest('td')?.className).not.toContain(
      'right-0',
    );
  });

  it('dòng 171: cột ghim trái nằm trên cột ghim phải (z cao hơn): bảng hẹp mà hai cột ghim chạm nhau thì không che tên', () => {
    const cols: Column<Row>[] = [{ ...columns[0]!, pinned: true }, ...columns.slice(1)];
    render(
      <Table
        caption="Thử"
        columns={cols}
        rows={[{ id: '1', name: 'Em Toán' }]}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.name}
        empty="Trống"
      />,
    );
    expect(screen.getByRole('columnheader', { name: 'Tên' }).className).toContain('z-30');
    expect(screen.getByRole('columnheader', { name: 'Xử lý' }).className).toContain('z-20');
    expect(screen.getByText('Em Toán').closest('td,th')?.className).toContain('z-[2]');
    expect(screen.getByRole('button', { name: 'Duyệt' }).closest('td')?.className).toContain(
      'z-[1]',
    );
  });
});
