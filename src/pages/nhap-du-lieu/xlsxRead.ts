// Đọc file xlsx của «Nạp cả bộ» (QT-18) ngay trong trình duyệt, không thêm thư viện: xlsx là file zip chứa XML.
// Giải nén bằng DecompressionStream có sẵn của trình duyệt, đọc XML bằng DOMParser. Chỉ lấy chữ của ô (không chạy công thức,
// không đọc macro, không gửi file đi đâu). Ô ngày kiểu số của Excel đổi thành yyyy-mm-dd như file CSV xuất từ Apps Script.
import type { CsvTable } from '../lead/importCsv';

export type XlsxSheet = { name: string; table: CsvTable };

const SIG_END = 0x06054b50; // allow-number: chữ ký cố định của định dạng zip
const SIG_CENTRAL = 0x02014b50; // allow-number: chữ ký cố định của định dạng zip
const SIG_LOCAL = 0x04034b50; // allow-number: chữ ký cố định của định dạng zip

/** Đọc danh mục file trong zip: tên → (cách nén, vị trí, cỡ nén). */
function zipEntries(
  bytes: Uint8Array,
): Map<string, { method: number; offset: number; size: number }> {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  let end = -1;
  for (let i = bytes.length - 22; i >= 0; i -= 1) {
    if (view.getUint32(i, true) === SIG_END) {
      end = i;
      break;
    }
  }
  if (end < 0) throw new Error('KHONG_PHAI_ZIP');
  const count = view.getUint16(end + 10, true);
  let p = view.getUint32(end + 16, true);
  const names = new TextDecoder();
  const out = new Map<string, { method: number; offset: number; size: number }>();
  for (let n = 0; n < count; n += 1) {
    if (view.getUint32(p, true) !== SIG_CENTRAL) throw new Error('KHONG_PHAI_ZIP');
    const method = view.getUint16(p + 10, true);
    const size = view.getUint32(p + 20, true);
    const nameLen = view.getUint16(p + 28, true);
    const extraLen = view.getUint16(p + 30, true);
    const commentLen = view.getUint16(p + 32, true);
    const local = view.getUint32(p + 42, true);
    const name = names.decode(bytes.subarray(p + 46, p + 46 + nameLen));
    if (view.getUint32(local, true) !== SIG_LOCAL) throw new Error('KHONG_PHAI_ZIP');
    const offset = local + 30 + view.getUint16(local + 26, true) + view.getUint16(local + 28, true);
    out.set(name, { method, offset, size });
    p += 46 + nameLen + extraLen + commentLen;
  }
  return out;
}

async function inflate(data: Uint8Array): Promise<Uint8Array> {
  // Chép sang bộ đệm riêng (Response cần ArrayBuffer thường, không nhận một khúc của bộ đệm lớn).
  const stream = new Response(new Uint8Array(data).buffer).body;
  if (!stream) return new Uint8Array();
  const plain = stream.pipeThrough(new DecompressionStream('deflate-raw'));
  return new Uint8Array(await new Response(plain).arrayBuffer());
}

async function readEntry(
  bytes: Uint8Array,
  entries: ReturnType<typeof zipEntries>,
  name: string,
): Promise<Document | null> {
  const entry = entries.get(name);
  if (!entry) return null;
  const raw = bytes.subarray(entry.offset, entry.offset + entry.size);
  // 0 là không nén, 8 là deflate; cách khác thì file không phải xlsx thường.
  const data = entry.method === 0 ? raw : entry.method === 8 ? await inflate(raw) : null;
  if (!data) throw new Error('KHONG_PHAI_ZIP');
  return new DOMParser().parseFromString(new TextDecoder().decode(data), 'application/xml');
}

const all = (node: Document | Element, tag: string): Element[] =>
  Array.from(node.getElementsByTagNameNS('*', tag));

/** Chữ của một chuỗi dùng chung / chuỗi trong ô: nối mọi <t>, bỏ phần phiên âm <rPh>. */
function textOf(node: Element): string {
  return all(node, 't')
    .filter((t) => t.parentElement?.localName !== 'rPh')
    .map((t) => t.textContent ?? '')
    .join('');
}

/** Mã định dạng số dựng sẵn của Excel là ngày hoặc giờ. */
const BUILTIN_DATE = new Set([14, 15, 16, 17, 22, 27, 30, 36, 50, 57]);
const BUILTIN_TIME = new Set([18, 19, 20, 21, 45, 46, 47]);

type CellFormat = 'NUMBER' | 'DATE' | 'TIME' | 'DATETIME';

function formatOfCode(code: string): CellFormat {
  const bare = code.replace(/"[^"]*"/g, '').replace(/\[[^\]]*\]/g, '');
  if (/general/i.test(bare)) return 'NUMBER';
  const date = /[dy]/i.test(bare) || /m{3,}/i.test(bare);
  const time = /[hs]/i.test(bare);
  if (date && time) return 'DATETIME';
  if (date) return 'DATE';
  if (time) return 'TIME';
  return 'NUMBER';
}

function cellFormats(styles: Document | null): CellFormat[] {
  if (!styles) return [];
  const custom = new Map<number, string>();
  for (const f of all(styles, 'numFmt'))
    custom.set(Number(f.getAttribute('numFmtId')), f.getAttribute('formatCode') ?? '');
  const xfs = all(styles, 'cellXfs')[0];
  if (!xfs) return [];
  return Array.from(xfs.children)
    .filter((x) => x.localName === 'xf')
    .map((x) => {
      const id = Number(x.getAttribute('numFmtId') ?? '0');
      if (BUILTIN_DATE.has(id)) return 'DATE';
      if (BUILTIN_TIME.has(id)) return 'TIME';
      const code = custom.get(id);
      return code === undefined ? 'NUMBER' : formatOfCode(code);
    });
}

const pad = (n: number): string => String(n).padStart(2, '0');

/** Số ngày kiểu Excel (gốc 30/12/1899; file hệ 1904 cộng thêm) thành chữ ngày, giờ. */
export function excelSerialText(serial: number, format: CellFormat, date1904 = false): string {
  const days = serial + (date1904 ? 1462 : 0); // allow-number: chênh lệch hai hệ ngày của Excel (1900 và 1904)
  const ms = Math.round(days * 86400000); // allow-number: số mili giây trong một ngày
  const d = new Date(Date.UTC(1899, 11, 30) + ms); // allow-number: ngày gốc của hệ ngày Excel 1900
  const day = `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}`;
  const seconds = d.getUTCSeconds();
  const time = `${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}${seconds ? `:${pad(seconds)}` : ''}`;
  if (format === 'DATE') return day;
  if (format === 'TIME') return time;
  return `${day} ${time}`;
}

/** Cột của ô theo địa chỉ (A1 → 0, AB7 → 27). */
function columnOf(ref: string): number {
  let n = 0;
  for (const ch of ref.replace(/\d+$/, '')) n = n * 26 + (ch.charCodeAt(0) - 64); // allow-number: 26 chữ cái, mã chữ A là 65
  return n - 1;
}

function sheetTable(
  doc: Document,
  shared: string[],
  formats: CellFormat[],
  date1904: boolean,
): CsvTable {
  const lines: { line: number; cells: string[] }[] = [];
  for (const row of all(doc, 'row')) {
    const line = Number(row.getAttribute('r') ?? lines.length + 1);
    const cells: string[] = [];
    let next = 0;
    for (const c of Array.from(row.children).filter((x) => x.localName === 'c')) {
      const ref = c.getAttribute('r');
      const col = ref ? columnOf(ref) : next;
      next = col + 1;
      const type = c.getAttribute('t') ?? 'n';
      const v = all(c, 'v')[0]?.textContent ?? '';
      let text: string;
      if (type === 's') text = shared[Number(v)] ?? '';
      else if (type === 'inlineStr') text = textOf(all(c, 'is')[0] ?? c);
      else if (type === 'b') text = v === '1' ? 'TRUE' : 'FALSE';
      else if (type === 'str' || type === 'e' || v === '') text = v;
      else {
        const format = formats[Number(c.getAttribute('s') ?? '0')] ?? 'NUMBER';
        text =
          format === 'NUMBER' ? String(Number(v)) : excelSerialText(Number(v), format, date1904);
      }
      cells[col] = text;
    }
    lines.push({ line, cells: Array.from(cells, (x) => x ?? '') });
  }
  const head = lines.shift();
  const header = (head?.cells ?? []).map((h) => h.trim());
  while (header.length > 0 && header[header.length - 1] === '') header.pop();
  const rows: string[][] = [];
  const lineNumbers: number[] = [];
  for (const l of lines) {
    const cells = Array.from({ length: header.length }, (_x, i) => l.cells[i] ?? '');
    if (cells.every((x) => x.trim() === '')) continue;
    rows.push(cells);
    lineNumbers.push(l.line);
  }
  return { header, rows, lineNumbers, delimiter: ',' };
}

/** Đọc mọi tab của file xlsx, đúng thứ tự tab trong file. Lỗi «KHONG_PHAI_ZIP» khi file không phải xlsx. */
export async function readXlsx(buffer: ArrayBuffer): Promise<XlsxSheet[]> {
  const bytes = new Uint8Array(buffer);
  const entries = zipEntries(bytes);
  const workbook = await readEntry(bytes, entries, 'xl/workbook.xml');
  if (!workbook) throw new Error('KHONG_PHAI_ZIP');
  const rels = await readEntry(bytes, entries, 'xl/_rels/workbook.xml.rels');
  const targets = new Map<string, string>();
  for (const r of rels ? all(rels, 'Relationship') : []) {
    const target = r.getAttribute('Target') ?? '';
    targets.set(
      r.getAttribute('Id') ?? '',
      target.startsWith('/') ? target.slice(1) : `xl/${target}`,
    );
  }
  const sharedDoc = await readEntry(bytes, entries, 'xl/sharedStrings.xml');
  const shared = sharedDoc ? all(sharedDoc, 'si').map(textOf) : [];
  const formats = cellFormats(await readEntry(bytes, entries, 'xl/styles.xml'));
  const date1904 = ['1', 'true'].includes(
    all(workbook, 'workbookPr')[0]?.getAttribute('date1904') ?? '',
  );
  const out: XlsxSheet[] = [];
  for (const s of all(workbook, 'sheet')) {
    const id =
      s.getAttributeNS(
        'http://schemas.openxmlformats.org/officeDocument/2006/relationships',
        'id',
      ) ??
      s.getAttribute('r:id') ??
      '';
    const doc = await readEntry(bytes, entries, targets.get(id) ?? '');
    if (!doc) continue;
    out.push({
      name: s.getAttribute('name') ?? '',
      table: sheetTable(doc, shared, formats, date1904),
    });
  }
  return out;
}
