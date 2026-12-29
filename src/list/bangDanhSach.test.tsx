// Lô TS-L4 Soi UX 22/12 (Lead danh sách dòng 2, 3, 4, 6): bảng danh sách cuộn ngang trong khung, tiêu đề dính,
// phân trang lặp ở chân bảng khi có nhiều trang.
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { Table } from '../ui/Data';
import { ListScreen } from './ListScreen';
import type { ListConfig, ListState } from './types';

vi.mock('./savedFilters', () => ({ useSavedFilters: () => ({ data: [] }) }));
afterEach(cleanup);

type Row = { id: string };
const COLUMNS = Array.from({ length: 14 }, (_, i) => ({
  key: `c${i}`,
  header: `Cột ${i}`,
  cell: (r: Row) => r.id,
}));
const BLANK: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: 'created',
  datePreset: '',
};
const CONFIG: ListConfig<Row> = {
  screenCode: 'TEST',
  title: 'Thử',
  searchPlaceholder: '',
  columns: [],
  quickGroups: [],
  filterFields: [],
  groupFields: [],
  dateFields: [],
  views: ['list'],
};

describe('bảng danh sách vừa màn', () => {
  it('bật 14 cột: bảng có bề rộng tối thiểu theo số cột để cuộn ngang, không ép chữ gãy dòng', () => {
    render(
      <Table<Row>
        caption="Lead"
        columns={COLUMNS}
        rows={[{ id: 'LD000001' }]}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.id}
        empty={null}
        fitViewport
      />,
    );
    const table = screen.getByRole('table');
    expect(table.style.minWidth).toBe(`${14 * 7.5}rem`);
    // Khung bảng tự cuộn hai chiều (nhận bàn phím) nên hàng tiêu đề dính trên khi cuộn dọc.
    const frame = screen.getByRole('region', { name: 'Bảng Lead' });
    expect(frame.className).toContain('overflow-auto');
    expect(frame.querySelector('thead')?.className).toContain('sticky');
    // Chat 09:37 29/12: khung cuộn là khung chứa của <caption sr-only> (relative) và tách lớp (isolate) để tiêu đề dính
    // z-10 không đè thanh trên.
    expect(frame.className).toContain('relative');
    expect(frame.className).toContain('isolate');
  });

  it('dao-tao 131 (khuôn K03): ít dòng thì hộp trắng vẫn cao tới đáy màn, phân trang nằm trong đáy hộp', () => {
    render(
      <main>
        <div>
          <Table<Row>
            caption="Lead"
            columns={COLUMNS}
            rows={[{ id: 'LD000001' }]}
            rowKey={(r) => r.id}
            rowLabel={(r) => r.id}
            empty={null}
            fitViewport
            footer={<span>Chân bảng</span>}
          />
        </div>
      </main>,
    );
    const frame = screen.getByRole('region', { name: 'Bảng Lead' });
    const box = frame.parentElement as HTMLElement;
    // Trước đây chỉ đặt trần (maxHeight) nên hộp hết ngay sau dòng cuối; nay đặt chiều cao bằng phần còn lại của màn.
    expect(box.style.height).toBe(`${window.innerHeight}px`);
    expect(box.style.maxHeight).toBe('');
    expect(box.className).toContain('bg-surface');
    // Chân bảng là con của hộp trắng, đứng sau khung cuộn (không cuộn theo dòng).
    expect(box.lastElementChild?.textContent).toBe('Chân bảng');
    expect(frame.contains(screen.getByText('Chân bảng'))).toBe(false);
  });

  it('dao-tao 131: danh sách trống cũng là hộp trắng cao tới đáy màn', () => {
    render(
      <main>
        <div>
          <Table<Row>
            caption="Lead"
            columns={COLUMNS}
            rows={[]}
            rowKey={(r) => r.id}
            rowLabel={(r) => r.id}
            empty={<p>Chưa có dữ liệu</p>}
            fitViewport
          />
        </div>
      </main>,
    );
    const card = screen.getByText('Chưa có dữ liệu').parentElement as HTMLElement;
    expect(card.style.height).toBe(`${window.innerHeight}px`);
  });

  it('điện thoại (thẻ thay bảng): phân trang ở chân vẫn hiện dưới danh sách thẻ (soát chéo #2014)', () => {
    vi.spyOn(window, 'matchMedia').mockImplementation(
      (query: string) =>
        ({
          matches: query === '(max-width: 639px)',
          media: query,
          addEventListener: () => undefined,
          removeEventListener: () => undefined,
        }) as unknown as MediaQueryList,
    );
    try {
      render(
        <Table<Row>
          caption="Lead"
          columns={COLUMNS}
          rows={[{ id: 'LD000001' }]}
          rowKey={(r) => r.id}
          rowLabel={(r) => r.id}
          empty={null}
          fitViewport
          footer={<span>Chân bảng</span>}
        />,
      );
      expect(screen.getByRole('list', { name: 'Lead' })).toBeTruthy();
      expect(screen.getByText('Chân bảng')).toBeTruthy();
    } finally {
      vi.restoreAllMocks();
    }
  });

  it('bảng thường (không phải màn danh sách) giữ như cũ', () => {
    render(
      <Table<Row>
        caption="Dòng đơn"
        columns={COLUMNS}
        rows={[{ id: 'a' }]}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.id}
        empty={null}
      />,
    );
    expect(screen.getByRole('table').style.minWidth).toBe('');
  });
});

describe('phân trang ở chân bảng', () => {
  const screenWith = (pager: Parameters<typeof ListScreen<Row>>[0]['pager']) => (
    <ListScreen<Row>
      config={CONFIG}
      state={BLANK}
      onStateChange={() => undefined}
      view="list"
      onViewChange={() => undefined}
      rows={[{ id: 'LD000001' }]}
      rowKey={(r) => r.id}
      rowLabel={(r) => r.id}
      pager={pager}
    />
  );

  it('nhiều trang: nút Trang sau có cả ở thanh trên và chân bảng', () => {
    render(screenWith({ from: 1, to: 50, total: 247, onNext: () => undefined }));
    expect(screen.getAllByRole('button', { name: 'Trang sau' })).toHaveLength(2);
  });

  it('một trang: không lặp phân trang ở chân bảng', () => {
    render(screenWith({ from: 1, to: 1, total: 1 }));
    expect(screen.getAllByRole('button', { name: 'Trang sau' })).toHaveLength(1);
  });

  it('Soi UX KH dòng 9: lần tải đầu ô đếm ghi «Đang tải…», không ghi «0–0 / 0»', () => {
    render(
      <ListScreen<Row>
        config={CONFIG}
        state={BLANK}
        onStateChange={() => undefined}
        view="list"
        onViewChange={() => undefined}
        rows={[]}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.id}
        loading
        pager={{ from: 0, to: 0, total: 0 }}
      />,
    );
    expect(screen.queryByText('0–0 / 0')).toBeNull();
    expect(screen.getAllByText('Đang tải…').length).toBeGreaterThan(0);
  });

  it('Soi UX TS dòng 66: tải xong mà không có dòng thì ô đếm ghi «0 dòng», không ghi «0–0 / 0»', () => {
    render(screenWith({ from: 0, to: 0, total: 0 }));
    expect(screen.queryByText('0–0 / 0')).toBeNull();
    expect(screen.getAllByText('0 dòng').length).toBeGreaterThan(0);
  });
});
