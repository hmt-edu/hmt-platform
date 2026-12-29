// Soi UX Khách hàng vòng hai (dữ liệu thật CS2): nhiều dòng «Ms Hương» giống hệt; cột «Các con» phân biệt (mig 1024).
import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { buildParentConfig } from './custConfig';
import type { ParentRow } from './custTypes';

const row = {
  id: 'p1',
  code: 'PH000001',
  full_name: 'Ms Thử (giả)',
  phone: '0996000814',
  branch_code: 'CS9',
  is_studying: true,
  children_count: 2,
  studying_at: ['CS9'],
  children_names: ['Em Toán 8', 'Em Toán 9'],
} as ParentRow;

const kids = () => {
  const col = buildParentConfig([]).columns.find((c) => c.key === 'kids');
  if (!col) throw new Error('thiếu cột Các con');
  return col;
};

describe('cột «Các con» ở danh sách Phụ huynh', () => {
  it('ẩn sẵn (bố cục bản chính, bật ở «Cột»), ghi tên các con, rê chuột thấy đủ', () => {
    expect(kids().defaultVisible).toBe(false);
    render(<>{kids().render(row)}</>);
    const cell = screen.getByText('Em Toán 8, Em Toán 9');
    expect(cell.getAttribute('title')).toBe('Em Toán 8, Em Toán 9');
  });
  it('chưa có con (hoặc máy chủ cũ chưa trả) thì «—»', () => {
    const noKids: ParentRow = { ...row };
    delete noKids.children_names;
    render(<>{kids().render(noKids)}</>);
    expect(screen.getByText('—')).toBeTruthy();
  });
  it('ô tìm gợi ý tìm được theo tên con', () => {
    expect(buildParentConfig([]).searchPlaceholder).toContain('tên con');
  });
});
