// Bảng chung: cột ghim trái phải đo lại vị trí khi bảng hiện lại sau lúc trống (Ra soát 10:34 24/12, màn Điểm danh:
// gõ tìm không ra dòng rồi xoá chữ thì ba cột ghim cùng nhận left 0, cuộn ngang thì Học sinh đè lên Giờ).
// Gốc: bảng bị gỡ khỏi trang thì ResizeObserver của bảng cũ báo đổi cỡ, lúc đó ô tiêu đề đã gỡ nên đo ra 0; bảng hiện lại không đo lại.
import { act, render, screen } from '@testing-library/react';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { Table, type Column } from './Data';

type Row = { id: string; name: string };
const columns: Column<Row>[] = [
  { key: 'time', header: 'Giờ', pinned: true, cell: () => '18:00–19:30' },
  { key: 'name', header: 'Học sinh', pinned: true, cell: (r) => r.name },
  { key: 'note', header: 'Ghi chú', cell: () => 'Toán' },
];
const WIDTH = 80; // allow-number: bề rộng giả của ô tiêu đề trong jsdom

describe('cột ghim trái đo lại khi bảng hiện lại', () => {
  const original = Object.getOwnPropertyDescriptor(HTMLElement.prototype, 'offsetWidth');
  const callbacks: (() => void)[] = [];
  const originalObserver = globalThis.ResizeObserver;
  beforeAll(() => {
    // ResizeObserver giả: giữ hàm gọi lại để bài kiểm báo «bảng đổi cỡ» đúng lúc bảng bị gỡ.
    globalThis.ResizeObserver = class {
      constructor(cb: () => void) {
        callbacks.push(cb);
      }
      observe() {}
      unobserve() {}
      disconnect() {}
    } as unknown as typeof ResizeObserver;
    Object.defineProperty(HTMLElement.prototype, 'offsetWidth', {
      configurable: true,
      get: () => WIDTH,
    });
  });
  afterAll(() => {
    globalThis.ResizeObserver = originalObserver;
    if (original) Object.defineProperty(HTMLElement.prototype, 'offsetWidth', original);
  });

  it('trống (không giữ đầu cột) rồi có dòng lại: cột ghim thứ hai lệch đúng bề rộng cột đầu', () => {
    const table = (rows: Row[]) => (
      <Table
        caption="Điểm danh thử"
        columns={columns}
        rows={rows}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.name}
        empty="Không có dòng nào khớp"
      />
    );
    const one = [{ id: '1', name: 'Em Toán' }];
    const { rerender } = render(table(one));
    const left = () => screen.getByRole('columnheader', { name: 'Học sinh' }).style.left;
    expect(left()).toBe(`${WIDTH}px`);
    rerender(table([]));
    expect(screen.getByText('Không có dòng nào khớp')).toBeTruthy();
    // Trình duyệt báo bảng cũ đổi cỡ (về 0) sau khi bị gỡ.
    act(() => callbacks.forEach((cb) => cb()));
    rerender(table(one));
    expect(left()).toBe(`${WIDTH}px`);
  });
});
