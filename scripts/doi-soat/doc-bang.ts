// Đọc bảng từ .xlsx (không thư viện ngoài) hoặc .csv thành danh sách dòng {tên cột: giá trị chữ}.
// Dùng cho đối soát lớp 3 (staging ↔ gốc). Chỉ đọc; không in dữ liệu ra.
import { readFileSync } from 'node:fs';
import { inflateRawSync } from 'node:zlib';

export type Dong = Record<string, string>;

type ZipEntry = { method: number; compSize: number; offset: number };

function docZip(buf: Buffer): Map<string, Buffer> {
  // Tìm bản ghi cuối thư mục (EOCD) từ cuối file.
  let eocd = -1;
  for (let i = buf.length - 22; i >= Math.max(0, buf.length - 65557); i -= 1) {
    if (buf.readUInt32LE(i) === 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw new Error('Không phải file xlsx (thiếu thư mục zip).');
  const count = buf.readUInt16LE(eocd + 10);
  let p = buf.readUInt32LE(eocd + 16);
  const entries = new Map<string, ZipEntry>();
  for (let i = 0; i < count; i += 1) {
    if (buf.readUInt32LE(p) !== 0x02014b50) throw new Error('Thư mục zip hỏng.');
    const method = buf.readUInt16LE(p + 10);
    const compSize = buf.readUInt32LE(p + 20);
    const nameLen = buf.readUInt16LE(p + 28);
    const extraLen = buf.readUInt16LE(p + 30);
    const commentLen = buf.readUInt16LE(p + 32);
    const offset = buf.readUInt32LE(p + 42);
    entries.set(buf.toString('utf8', p + 46, p + 46 + nameLen), { method, compSize, offset });
    p += 46 + nameLen + extraLen + commentLen;
  }
  const out = new Map<string, Buffer>();
  for (const [name, e] of entries) {
    const nameLen = buf.readUInt16LE(e.offset + 26);
    const extraLen = buf.readUInt16LE(e.offset + 28);
    const start = e.offset + 30 + nameLen + extraLen;
    const raw = buf.subarray(start, start + e.compSize);
    if (e.method === 0) out.set(name, Buffer.from(raw));
    else if (e.method === 8) out.set(name, inflateRawSync(raw));
    else throw new Error(`Kiểu nén zip ${e.method} chưa hỗ trợ.`);
  }
  return out;
}

function giaiMaXml(s: string): string {
  return s
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&#(\d+);/g, (_m, d: string) => String.fromCodePoint(Number(d)))
    .replace(/&#x([0-9a-fA-F]+);/g, (_m, h: string) => String.fromCodePoint(parseInt(h, 16)))
    .replace(/&amp;/g, '&');
}

/** Gom mọi đoạn chữ <t>…</t> trong một khối (chuỗi chia nhiều đoạn, chữ định dạng). */
function chuTrong(xml: string): string {
  let s = '';
  for (const m of xml.matchAll(/<t(?:\s[^>]*)?>([\s\S]*?)<\/t>/g)) s += giaiMaXml(m[1] ?? '');
  return s;
}

function chiSoCot(ref: string): number {
  let n = 0;
  for (const ch of ref.replace(/[^A-Z]/gi, '').toUpperCase()) n = n * 26 + (ch.charCodeAt(0) - 64);
  return n - 1;
}

/** Đọc một tab của xlsx thành lưới chữ. `tab` trống thì lấy tab đầu. */
export function docLuoiXlsx(buf: Buffer, tab?: string): string[][] {
  const files = docZip(buf);
  const get = (n: string): string => files.get(n)?.toString('utf8') ?? '';
  const wb = get('xl/workbook.xml');
  const rels = get('xl/_rels/workbook.xml.rels');
  const sheets = [...wb.matchAll(/<sheet\s[^>]*>/g)].map((m) => {
    const tag = m[0];
    const name = giaiMaXml(/name="([^"]*)"/.exec(tag)?.[1] ?? '');
    const rid = /r:id="([^"]*)"/.exec(tag)?.[1] ?? '';
    const relTag = [...rels.matchAll(/<Relationship\s[^>]*>/g)]
      .map((r) => r[0])
      .find((r) => r.includes(`Id="${rid}"`));
    const target = /Target="([^"]*)"/.exec(relTag ?? '')?.[1] ?? '';
    return { name, path: target.startsWith('/') ? target.slice(1) : `xl/${target}` };
  });
  const chon = tab ? sheets.find((s) => s.name === tab) : sheets[0];
  if (!chon) throw new Error(tab ? `Không có tab «${tab}» trong file.` : 'File không có tab nào.');
  const dungChung = [
    ...get('xl/sharedStrings.xml').matchAll(/<si(?:\s[^>]*)?>([\s\S]*?)<\/si>/g),
  ].map((m) => chuTrong(m[1] ?? ''));
  const xml = get(chon.path);
  const luoi: string[][] = [];
  for (const row of xml.matchAll(/<row(?:\s[^>]*)?>([\s\S]*?)<\/row>/g)) {
    const rowTag = /<row\s[^>]*>/.exec(row[0])?.[0] ?? '';
    const r = Number(/\sr="(\d+)"/.exec(rowTag)?.[1] ?? luoi.length + 1) - 1;
    const dong: string[] = [];
    for (const c of (row[1] ?? '').matchAll(/<c\s([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g)) {
      const attrs = c[1] ?? '';
      const body = c[2] ?? '';
      const col = chiSoCot(/\sr="([A-Z]+\d+)"/.exec(` ${attrs}`)?.[1] ?? '');
      const type = /\st="([^"]*)"/.exec(` ${attrs}`)?.[1] ?? 'n';
      const raw = /<v>([\s\S]*?)<\/v>/.exec(body)?.[1] ?? '';
      dong[col] =
        type === 'inlineStr'
          ? chuTrong(body)
          : type === 's'
            ? (dungChung[Number(raw)] ?? '')
            : giaiMaXml(raw);
    }
    while (luoi.length < r) luoi.push([]);
    luoi[r] = Array.from(dong, (x) => x ?? '');
  }
  return luoi;
}

/** Đọc CSV (có ngoặc kép, dấu phẩy hoặc chấm phẩy, dòng mới CRLF/LF, BOM). */
export function docLuoiCsv(text: string): string[][] {
  const s = text.charCodeAt(0) === 0xfeff ? text.slice(1) : text;
  const dau =
    (s.split('\n', 1)[0] ?? '').split(';').length > (s.split('\n', 1)[0] ?? '').split(',').length
      ? ';'
      : ',';
  const luoi: string[][] = [];
  let dong: string[] = [];
  let o = '';
  let trongNgoac = false;
  for (let i = 0; i < s.length; i += 1) {
    const ch = s[i] as string;
    if (trongNgoac) {
      if (ch === '"') {
        if (s[i + 1] === '"') {
          o += '"';
          i += 1;
        } else trongNgoac = false;
      } else o += ch;
    } else if (ch === '"') trongNgoac = true;
    else if (ch === dau) {
      dong.push(o);
      o = '';
    } else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && s[i + 1] === '\n') i += 1;
      dong.push(o);
      o = '';
      luoi.push(dong);
      dong = [];
    } else o += ch;
  }
  if (o !== '' || dong.length > 0) {
    dong.push(o);
    luoi.push(dong);
  }
  return luoi;
}

/** Lưới → danh sách dòng theo tên cột (dòng đầu là tiêu đề; bỏ dòng trống hẳn). Thêm `_dong` = số dòng trong file. */
export function luoiThanhDong(luoi: string[][]): Dong[] {
  const head = (luoi[0] ?? []).map((h) => h.trim());
  const out: Dong[] = [];
  luoi.slice(1).forEach((r, i) => {
    if (r.every((c) => (c ?? '').trim() === '')) return;
    const d: Dong = { _dong: String(i + 2) };
    head.forEach((h, j) => {
      if (h) d[h] = (r[j] ?? '').trim();
    });
    out.push(d);
  });
  return out;
}

export function docBangFile(path: string, tab?: string): Dong[] {
  const buf = readFileSync(path);
  const laXlsx = buf.length > 4 && buf.readUInt32LE(0) === 0x04034b50;
  return luoiThanhDong(laXlsx ? docLuoiXlsx(buf, tab) : docLuoiCsv(buf.toString('utf8')));
}
