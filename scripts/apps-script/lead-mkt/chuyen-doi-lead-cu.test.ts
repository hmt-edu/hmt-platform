// Kiểm script «Chuyển đổi Lead MKT cũ» (việc 15.5, Q-94) bằng vm. Dữ liệu giả, không id file, tên hay số điện thoại thật.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { runInNewContext } from 'node:vm';
import { describe, expect, it } from 'vitest';

type Ket = { ket: unknown[][]; can: unknown[][]; dem: Record<string, number> };
type Ctx = Record<string, unknown> & {
  chuyenDoi_: (
    tabs: { ten: string; dong: unknown[][] }[],
    cauHinh: Record<string, string>,
    cot: Record<string, { tieuDe: string[]; gop?: boolean; batBuoc?: boolean }>,
    quyDoi: Record<string, Record<string, { cu: string; moi: string }>>,
    daCo: Record<string, boolean>,
  ) => Ket;
  khongDau_: (x: unknown) => string;
};

const SRC = readFileSync(join(__dirname, 'ChuyenDoiLeadCu.gs'), 'utf8');
const GOC = join(__dirname, '..', 'chuan-bi-nap');

function load(src: string): Ctx {
  const ctx = {} as Ctx;
  runInNewContext(src, ctx);
  return ctx;
}

const ctx = load(SRC);

// Bảng quy đổi giả, khoá bỏ dấu như docQuyDoiCd_.
function quy(rows: [string, string, string][]) {
  const out: Record<string, Record<string, { cu: string; moi: string }>> = {};
  rows.forEach(([muc, cu, moi]) => {
    out[muc] ??= {};
    out[muc][ctx.khongDau_(cu)] = { cu, moi };
  });
  return out;
}

const QUY = quy([
  ['CO_SO', 'Cơ sở A', 'CS1'],
  ['NGUON', 'Face', 'Facebook Ads|Inbox|Page T1'],
  ['TINH_TRANG', 'đang gọi', 'L2 · Đang chăm sóc|Hẹn gọi lại'],
  ['TINH_TRANG', 'đã chốt', 'L8 · Chốt|Đã đóng tiền'],
  ['NHAN_VIEN', 'Chị Gia', 'nv.gia'],
]);

const COT = {
  ngay: { tieuDe: ['Ngày', 'Ngày nhận'] },
  co_so: { tieuDe: ['Cơ sở'] },
  nguon: { tieuDe: ['Nguồn'] },
  ho_ten_ph: { tieuDe: ['Tên PH'] },
  sdt_ph: { tieuDe: ['SĐT', 'SĐT PH'], batBuoc: true },
  lop: { tieuDe: ['Lớp'] },
  nguoi_phu_trach: { tieuDe: ['Sale'] },
  tinh_trang: { tieuDe: ['Tình trạng'] },
  ngay_chot: { tieuDe: ['Ngày chốt'] },
  valid: { tieuDe: ['Valid'] },
  ghi_chu: { tieuDe: ['Ghi chú', 'Note'], gop: true },
};

// Hai tháng cột lệch nhau: tháng 3 có «Ngày», tháng 4 đổi tên «Ngày nhận» và đảo thứ tự cột.
const T3 = {
  ten: 'Lead MKT T3-2025',
  dong: [
    [
      'Ngày',
      'Cơ sở',
      'Nguồn',
      'Tên PH',
      'SĐT',
      'Lớp',
      'Sale',
      'Tình trạng',
      'Ngày chốt',
      'Valid',
      'Ghi chú',
      'Note',
    ],
    [
      '5/3',
      'Cơ sở A',
      'Face',
      'PH Giả Một',
      '912000001',
      'Lớp 6',
      'Chị Gia',
      'Đang gọi',
      '',
      '',
      'gọi tối',
      'đã nhắn',
    ],
    ['', '', '', '', '', '', '', '', '', '', '', ''],
    [
      '6/3',
      'Cơ sở A',
      'Face',
      'PH Giả Hai',
      '0912000002',
      'lớp 9',
      'Chị Gia',
      'Đã chốt',
      '',
      '',
      '',
      '',
    ],
    [
      '7/3',
      'Cơ sở A',
      'Face',
      'PH Giả Ba',
      '0912000003',
      '',
      'Chị Gia',
      'Đang gọi',
      '',
      'FALSE',
      '',
      '',
    ],
  ],
};
const T4 = {
  ten: 'Lead MKT T4-2025',
  dong: [
    ['SĐT PH', 'Ngày nhận', 'Tên PH', 'Cơ sở', 'Nguồn', 'Sale', 'Tình trạng'],
    ['0912000001', '2/4', 'PH Giả Một', 'Cơ sở A', 'Zalo lạ', 'Chị Gia', 'Đang gọi'],
  ],
};

const run = (daCo: Record<string, boolean> = {}) =>
  ctx.chuyenDoi_([T3, T4], { dong_tieu_de: '1' }, COT, QUY, daCo);

describe('Chuyển đổi Lead MKT cũ sang khuôn 2027', () => {
  it('hàm làm sạch chép giống hệt bản gốc chuan-bi-nap (một bản duy nhất)', () => {
    const goc = load(
      readFileSync(join(GOC, 'LamSach.gs'), 'utf8') +
        '\n' +
        readFileSync(join(GOC, 'DocNguon.gs'), 'utf8'),
    );
    const ten = [
      'ok_',
      'hong_',
      'chu_',
      'khongDau_',
      'pad2_',
      'sdt_',
      'ngay_',
      'quyDoi_',
      'mauTab_',
      'timCot_',
    ];
    ten.forEach((t) => {
      expect(typeof goc[t]).toBe('function');
      expect(String(ctx[t]), t).toBe(String(goc[t]));
    });
  });

  it('đọc đúng cột dù tên và thứ tự cột lệch giữa các tháng; 26 cột khuôn + 3 cột truy vết', () => {
    const { ket } = run();
    expect(ket).toHaveLength(3);
    ket.forEach((r) => expect(r).toHaveLength(29));
    const [mot, , bon] = ket;
    expect(mot?.slice(0, 9)).toEqual([
      'CU-T03-2025-0002',
      '2025-03-05',
      'CS1',
      'Facebook Ads',
      'Inbox',
      'Page T1',
      '',
      'PH Giả Một',
      '0912000001',
    ]);
    expect(mot?.[10]).toBe('6');
    expect(mot?.[15]).toBe('nv.gia');
    expect(mot?.[16]).toBe('L2 · Đang chăm sóc');
    expect(mot?.[17]).toBe('Hẹn gọi lại');
    expect(mot?.[24]).toBe('gọi tối · đã nhắn');
    expect(mot?.slice(26)).toEqual(['Lead MKT T3-2025', 2, '']);
    expect(bon?.[1]).toBe('2025-04-02');
  });

  it('bỏ dòng trống và dòng Valid = FALSE (ghi Lưu ý), không sửa dữ liệu nguồn', () => {
    const truoc = JSON.stringify([T3, T4]);
    const { dem, can } = run();
    expect(dem.dong_nguon).toBe(4);
    expect(dem.bo_valid).toBe(1);
    expect(can).toContainEqual([
      'Lưu ý',
      'Lead MKT T3-2025',
      5,
      'valid',
      'FALSE',
      'Valid = FALSE: không chuyển',
    ]);
    expect(JSON.stringify([T3, T4])).toBe(truoc);
  });

  it('nguồn chưa có quy đổi thì để trống ba tầng và ghi Sửa', () => {
    const { ket, can } = run();
    expect(ket[2]?.slice(3, 6)).toEqual(['', '', '']);
    expect(can).toContainEqual([
      'Sửa',
      'Lead MKT T4-2025',
      2,
      'nguon',
      'Zalo lạ',
      'Chưa có quy đổi mục NGUON cho «Zalo lạ»',
    ]);
  });

  it('L8 thiếu ngày chốt thì ghi Sửa; từ L5 nhắc tên và năm sinh học sinh', () => {
    const { can } = run();
    const dong4 = can.filter((c) => c[1] === 'Lead MKT T3-2025' && c[2] === 4);
    expect(dong4.map((c) => c[5])).toEqual(
      expect.arrayContaining([
        'L8 thiếu ngày chốt',
        'Từ L5 cần tên học sinh',
        'Từ L5 cần năm sinh học sinh (file cũ không có cột này)',
      ]),
    );
  });

  it('trùng SĐT giữa các tháng chỉ đánh dấu, không bỏ; SĐT đã có trên hệ thống ghi «Có»', () => {
    const { ket, dem, can } = run({ '0912000001': true });
    expect(dem.trung_sdt).toBe(1);
    expect(dem.da_co).toBe(2);
    expect(ket[2]?.[28]).toBe('Có');
    expect(can).toContainEqual([
      'Lưu ý',
      'Lead MKT T4-2025',
      2,
      'sdt_ph',
      '0912000001',
      'Trùng SĐT với Lead MKT T3-2025 dòng 2',
    ]);
  });

  it('tab thiếu cột bắt buộc thì ghi Sửa ở dòng tiêu đề', () => {
    const { can } = ctx.chuyenDoi_(
      [
        {
          ten: 'Lead MKT T5-2025',
          dong: [
            ['Ngày', 'Tên PH'],
            ['1/5', 'PH Giả Bốn'],
          ],
        },
      ],
      { dong_tieu_de: '1' },
      COT,
      QUY,
      {},
    );
    expect(can).toContainEqual([
      'Sửa',
      'Lead MKT T5-2025',
      1,
      'sdt_ph',
      '',
      'Tab thiếu cột bắt buộc «sdt_ph»',
    ]);
  });

  it('không có id file, đường dẫn Google hay hộp thoại trình duyệt trong mã', () => {
    expect(SRC).not.toMatch(/docs\.google\.com|[A-Za-z0-9_-]{40,}/);
    expect(SRC).not.toMatch(/\.(alert|confirm|prompt)\(|\b(alert|confirm|prompt)\(/);
  });
});
