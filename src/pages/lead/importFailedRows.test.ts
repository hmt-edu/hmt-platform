// Soi UX 22/12 (TS-L10 dòng 55): tải được file các dòng trùng, lỗi kèm lý do để sửa rồi nhập lại.
import { describe, expect, it } from 'vitest';
import { failedRowsCsv } from './importFailedRows';

const table = {
  header: ['Phụ huynh', 'SĐT'],
  rows: [
    ['Chị Giả A', '0900000001'],
    ['Chị Giả B', '0900000002'],
    ['Chị Giả C', ''],
  ],
  lineNumbers: [2, 3, 4],
  delimiter: ',' as const,
};

describe('file dòng lỗi khi nhập lead', () => {
  it('chỉ có dòng trùng và dòng lỗi, giữ cột gốc, thêm Dòng và Lý do', () => {
    const csv = failedRowsCsv(table, [
      { row: 2, status: 'HOP_LE', message: null },
      { row: 3, status: 'TRUNG', message: 'Trùng với LD000001' },
      { row: 4, status: 'LOI', message: 'Thiếu SĐT' },
    ]);
    const lines = (csv ?? '')
      .replace(/^\uFEFF/, '')
      .trim()
      .split('\r\n');
    expect(lines[0]).toBe('Dòng,Phụ huynh,SĐT,Lý do');
    expect(lines).toHaveLength(3);
    expect(lines[1]).toContain('Chị Giả B');
    expect(lines[1]).toContain('Trùng SĐT: Trùng với LD000001');
    expect(lines[2]).toMatch(/^4,Chị Giả C,,Lỗi: Thiếu SĐT$/);
  });
  it('không có dòng trùng, lỗi thì không có file', () => {
    expect(failedRowsCsv(table, [{ row: 2, status: 'HOP_LE', message: null }])).toBeNull();
  });
});
