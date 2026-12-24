// Bảng chung: cột ghim phải 'always' (Điểm danh, Tester 11:52, Chat 11:54 24/12): cột Vận hành đứng giữa bảng vẫn luôn thấy ở 1280.
// Dính phải khi chưa cuộn tới; cuộn qua thì dính ngay sau các cột ghim trái (left = tổng bề rộng cột ghim trái), nằm dưới cột ghim trái.
import { render, screen } from '@testing-library/react';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { Table, type Column } from './Data';

type Row = { id: string; name: string };
const WIDTH = 60; // allow-number: bề rộng giả của ô tiêu đề trong jsdom
const columns: Column<Row>[] = [
  { key: 'time', header: 'Giờ', pinned: true, cell: () => '18:00–19:30' },
  { key: 'name', header: 'Học sinh', pinned: true, cell: (r) => r.name },
  {
    key: 'ops',
    header: 'Vận hành',
    pinnedEnd: 'always',
    cell: () => <button type="button">Vắng</button>,
  },
  { key: 'note', header: 'Ghi chú', cell: () => 'Toán' },
];

describe("cột ghim phải 'always' đứng giữa bảng", () => {
  const original = Object.getOwnPropertyDescriptor(HTMLElement.prototype, 'offsetWidth');
  beforeAll(() => {
    Object.defineProperty(HTMLElement.prototype, 'offsetWidth', {
      configurable: true,
      get: () => WIDTH,
    });
  });
  afterAll(() => {
    if (original) Object.defineProperty(HTMLElement.prototype, 'offsetWidth', original);
  });

  it('tiêu đề và ô dính phải, dính trái sau hai cột ghim trái; cột thường không dính', () => {
    render(
      <Table
        caption="Điểm danh thử"
        columns={columns}
        rows={[{ id: '1', name: 'Em Toán' }]}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.name}
        empty="Trống"
      />,
    );
    const head = screen.getByRole('columnheader', { name: 'Vận hành' });
    expect(head.className).toContain('sticky');
    expect(head.className).toContain('right-0');
    expect(head.style.left).toBe(`${2 * WIDTH}px`);
    const cell = screen.getByRole('button', { name: 'Vắng' }).closest('td');
    expect(cell?.className).toContain('right-0');
    expect(cell?.style.left).toBe(`${2 * WIDTH}px`);
    // Cột ghim trái nằm trên (z cao hơn) để cột Vận hành trượt dưới, không che tên em.
    expect(screen.getByRole('columnheader', { name: 'Học sinh' }).className).toContain('z-30');
    expect(head.className).toContain('z-20');
    expect(screen.getByRole('columnheader', { name: 'Ghi chú' }).className).not.toContain('sticky');
  });
});
