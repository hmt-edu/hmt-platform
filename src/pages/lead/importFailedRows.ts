// Soi UX 22/12 (TS-L10 dòng 55): bước Xem trước của Nhập lead chỉ xem trên màn, không tải được các dòng trùng, lỗi để sửa
// rồi nhập lại. File tải về giữ nguyên các cột của file gốc, thêm cột «Dòng» (số dòng trong file gốc) và «Lý do».
import { toCsv } from './csv';
import type { CsvTable } from './importCsv';

type Line = { row: number; status: 'HOP_LE' | 'TRUNG' | 'LOI'; message: string | null };

const STATUS_TEXT = { TRUNG: 'Trùng SĐT', LOI: 'Lỗi' } as const;

/** CSV các dòng trùng SĐT và dòng lỗi (theo thứ tự trong file); không có dòng nào thì null. */
export function failedRowsCsv(table: CsvTable, lines: Line[]): string | null {
  const failed = new Map(lines.filter((l) => l.status !== 'HOP_LE').map((l) => [l.row, l]));
  if (failed.size === 0) return null;
  const columns = [
    { key: '__row', label: 'Dòng' },
    ...table.header.map((label, i) => ({ key: `c${i}`, label })),
    { key: '__reason', label: 'Lý do' },
  ];
  const rows = table.rows.flatMap((cells, i) => {
    const lineNo = table.lineNumbers[i] ?? i + 2; // allow-number: dòng 1 là tên cột
    const line = failed.get(lineNo);
    if (!line || line.status === 'HOP_LE') return [];
    const out: Record<string, string | number | null> = {
      __row: lineNo,
      __reason: [STATUS_TEXT[line.status], line.message].filter(Boolean).join(': '),
    };
    cells.forEach((v, c) => (out[`c${c}`] = v));
    return [out];
  });
  return toCsv(rows, columns);
}
