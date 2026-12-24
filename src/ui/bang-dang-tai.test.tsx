// Bảng đang tải lại khi đã có dòng: giữ dòng (mờ), không thay bằng khung chờ, để menu «⋯» đang mở không bị đóng.
// Tái hiện lỗi e2e goi-ban.spec.ts:72 (23/12): gõ tìm rồi mở menu ngay, kết quả lọc về thì menu biến mất.
import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { Table, type Column } from './Data';
import { IconButton } from './Button';
import { DropdownMenu } from './Overlays';

type Row = { id: string; code: string };
const ROWS: Row[] = [{ id: '1', code: 'LC-ANH-K05K06' }];

const columns: Column<Row>[] = [
  { key: 'code', header: 'Mã gói', cell: (r) => r.code },
  {
    key: 'actions',
    header: 'Thao tác',
    cell: (r) => (
      <DropdownMenu
        trigger={<IconButton icon="more" label={`Thao tác: ${r.code}`} />}
        items={[{ kind: 'action', label: 'Ngừng', onSelect: () => undefined }]}
      />
    ),
  },
];

function table(rows: Row[], loading: boolean, scopeKey?: string) {
  return (
    <Table<Row>
      caption="Gói bán"
      columns={columns}
      rows={rows}
      rowKey={(r) => r.id}
      rowLabel={(r) => r.code}
      loading={loading}
      scopeKey={scopeKey}
      empty="Trống"
    />
  );
}

describe('Bảng đang tải lại', () => {
  it('đã có dòng thì giữ dòng, không hiện khung chờ; nút «⋯» vẫn là phần tử cũ nên menu đang mở không bị đóng', () => {
    const view = render(table(ROWS, false));
    const trigger = screen.getByRole('button', { name: 'Thao tác: LC-ANH-K05K06' });
    view.rerender(table(ROWS, true));
    expect(screen.getByText('LC-ANH-K05K06')).toBeTruthy();
    expect(document.querySelector('.animate-pulse')).toBeNull();
    expect(screen.getByRole('button', { name: 'Thao tác: LC-ANH-K05K06' })).toBe(trigger);
    expect(trigger.isConnected).toBe(true);
    expect(screen.getByRole('table').getAttribute('aria-busy')).toBe('true');
  });

  it('chưa có dòng nào thì vẫn hiện khung chờ', () => {
    render(table([], true));
    expect(document.querySelector('.animate-pulse')).not.toBeNull();
    expect(screen.queryByText('Trống')).toBeNull();
  });

  it('dòng cũ đang mờ thì không bấm được (không chọn, không bấm nhầm sang bộ lọc mới)', () => {
    const view = render(table(ROWS, false));
    view.rerender(table(ROWS, true));
    const body = screen.getByRole('table').querySelector('tbody');
    expect(body?.className).toContain('pointer-events-none');
    view.rerender(table(ROWS, false));
    expect(screen.getByRole('table').querySelector('tbody')?.className).not.toContain(
      'pointer-events-none',
    );
  });

  it('đổi cơ sở mà đang tải thì hiện khung chờ, không giữ dòng của cơ sở cũ', () => {
    const view = render(table(ROWS, false, 'CS1'));
    view.rerender(table(ROWS, true, 'CS2'));
    expect(screen.queryByText('LC-ANH-K05K06')).toBeNull();
    expect(document.querySelector('.animate-pulse')).not.toBeNull();
    view.rerender(table(ROWS, false, 'CS2'));
    expect(screen.getByText('LC-ANH-K05K06')).toBeTruthy();
    view.rerender(table(ROWS, true, 'CS2'));
    expect(screen.getByText('LC-ANH-K05K06')).toBeTruthy();
  });
});
