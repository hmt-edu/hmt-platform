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

  it('L8 thiếu ngày chốt thì ghi Lưu ý (file cũ không có cột này); từ L5 nhắc tên và năm sinh học sinh', () => {
    const { can } = run();
    const dong4 = can.filter((c) => c[1] === 'Lead MKT T3-2025' && c[2] === 4);
    expect(dong4.find((c) => c[3] === 'ngay_chot')?.[0]).toBe('Lưu ý');
    expect(dong4.map((c) => c[5])).toEqual(
      expect.arrayContaining([
        'L8 thiếu ngày chốt (file cũ không có cột này)',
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

// ---------- Đổ vào file 2027 (Q-115) ----------
type DoCtx = {
  nhomDongDo_: (
    ket: unknown[][],
    can: unknown[][],
    tuDong: string,
  ) => { theoTab: Record<string, unknown[][]>; dem: { tu_dong: number; thieu_co_so: number } };
  xepChoDo_: (nguon: unknown[], soMoi: number) => { ghi: number[]; xoa: number[] };
};
const doCtx = ctx as unknown as DoCtx;

/** Dòng KET_QUA giả: 26 cột khuôn + Tab cũ, Dòng cũ, Đã có. */
function dongKq(ma: string, ngay: string, coSo: string, tab: string, dongCu: number) {
  const r: unknown[] = Array.from({ length: 26 }, () => '');
  r[0] = ma;
  r[1] = ngay;
  r[2] = coSo;
  return [...r, tab, dongCu, ''];
}

describe('Đổ dòng đã chuyển vào file 2027 theo tab cơ sở', () => {
  it('nhóm theo cột Cơ sở (ONLINE vào tab ONLINE); bỏ cơ sở tự động và dòng thiếu cơ sở; thêm Tháng, Cần xem, Nguồn dòng', () => {
    const ket = [
      dongKq('CU-T01-2026-0003', '2026-01-05', 'CS1', 'Lead MKT T1', 3),
      dongKq('CU-T01-2026-0004', '2026-01-06', 'ONLINE', 'Lead MKT T1', 4),
      dongKq('CU-T01-2026-0005', '2026-01-07', 'CS4', 'Lead MKT T1', 5),
      dongKq('CU-T01-2026-0006', '', '', 'Lead MKT T1', 6),
    ];
    const can = [
      ['Sửa', 'Lead MKT T1', 3, 'tinh_trang', 'x', 'Chưa có quy đổi'],
      ['Lưu ý', 'Lead MKT T1', 3, 'ten_hs', '', 'Từ L5 cần tên học sinh'],
      ['Sửa', 'Lead MKT T1', 9, 'sdt_ph', '', 'khác dòng'],
    ];
    const n = doCtx.nhomDongDo_(ket, can, 'CS4');
    expect(Object.keys(n.theoTab)).toEqual(['CS1', 'ONLINE']);
    expect(n.dem).toEqual({ tu_dong: 1, thieu_co_so: 1 });
    const cs1 = n.theoTab.CS1?.[0] ?? [];
    expect(cs1).toHaveLength(29);
    expect(cs1[0]).toBe('CU-T01-2026-0003');
    expect(cs1.slice(26)).toEqual([
      '2026-01',
      'Sửa: tinh_trang · Chưa có quy đổi · Lưu ý: ten_hs · Từ L5 cần tên học sinh',
      'chuyển đổi',
    ]);
    expect(n.theoTab.ONLINE?.[0]?.slice(26)).toEqual(['2026-01', '', 'chuyển đổi']);
  });

  it('chạy lại: dùng lại đúng chỗ các dòng «chuyển đổi» cũ, không đụng dòng nhân sự nhập (Nguồn dòng trống)', () => {
    // Dòng 0, 1, 3 là chuyển đổi lần trước; dòng 2, 4 nhân sự nhập.
    const nguon = ['chuyển đổi', 'chuyển đổi', '', 'chuyển đổi', ''];
    expect(doCtx.xepChoDo_(nguon, 3)).toEqual({ ghi: [0, 1, 3], xoa: [] });
    // Ít dòng hơn lần trước: xoá chữ chỗ thừa.
    expect(doCtx.xepChoDo_(nguon, 1)).toEqual({ ghi: [0], xoa: [1, 3] });
    // Nhiều hơn: nối sau dòng cuối.
    expect(doCtx.xepChoDo_(nguon, 5)).toEqual({ ghi: [0, 1, 3, 5, 6], xoa: [] });
    // Tab trống.
    expect(doCtx.xepChoDo_([], 2)).toEqual({ ghi: [0, 1], xoa: [] });
  });
});

type GhiCtx = {
  doanCotCd_: (soCot: number, boQua: number) => number[][];
  soDongDuLieuCd_: (bang: unknown[][]) => number;
  ghiTheoCho_: (sh: unknown, cho: number[], dong: unknown[][]) => void;
  xoaDongCd_: (sh: unknown, i: number) => void;
  damBaoCotCd_: (sh: unknown) => void;
};
const ghiCtx = ctx as unknown as GhiCtx;

/** Tab đích giả: ghi lại từng lần ghi; ô có kiểm dữ liệu CHẶN thì setValues ném lỗi như Sheet thật. */
function tabDich(maxCols = 29) {
  const ops: string[] = [];
  const ghi: { c: number; v: unknown[][]; f: string[][] }[] = [];
  let cols = maxCols;
  const sh = {
    getMaxColumns: () => cols,
    insertColumnsAfter: (after: number, n: number) => {
      ops.push(`insert ${after},${n}`);
      cols += n;
    },
    getRange: (r: number, c: number, n: number, m: number) => {
      let kiem = true;
      let f: string[][] = [];
      return {
        clearContent: () => ops.push(`clear ${r},${c},${n},${m}`),
        getDataValidations: () => 'luat-cu',
        clearDataValidations: () => (kiem = false),
        setDataValidations: (v: unknown) => ops.push(`validations ${r},${c} ${String(v)}`),
        setNumberFormats: (x: string[][]) => (f = x),
        setValues: (v: unknown[][]) => {
          if (kiem) throw new Error('vi phạm kiểm dữ liệu');
          if (c + m - 1 > cols) throw new Error('quá số cột của tab');
          ops.push(`set ${r},${c},${n},${m}`);
          ghi.push({ c, v, f });
        },
      };
    },
  };
  return { sh, ops, ghi };
}

describe('Đổ vào file 2027: không vỡ công thức Cảnh báo, không bị kiểm dữ liệu chặn', () => {
  it('đoạn cột bỏ cột Cảnh báo (Z = 26)', () => {
    expect(ghiCtx.doanCotCd_(29, 26)).toEqual([
      [1, 25],
      [27, 3],
    ]);
    expect(ghiCtx.doanCotCd_(29, 1)).toEqual([[2, 28]]);
  });

  it('ghi bỏ cột Z, gỡ kiểm dữ liệu rồi gắn lại; giá trị sai (SĐT 9 số) vẫn ghi được', () => {
    const t = tabDich();
    const r = dongKq('CU-T01-2026-0003', '2026-01-05', 'CS1', 'Lead MKT T1', 3).slice(0, 26);
    r[8] = '090000001';
    r[23] = '2026-01-20';
    r[25] = 'cảnh báo cũ';
    ghiCtx.ghiTheoCho_(
      t.sh,
      [0, 1],
      [
        [...r, '2026-01', 'Sửa: sdt_ph · SĐT không đúng 10 số', 'chuyển đổi'],
        [...r, '2026-01', '', 'chuyển đổi'],
      ],
    );
    expect(t.ops).toEqual([
      'set 3,1,2,25',
      'validations 3,1 luat-cu',
      'set 3,27,2,3',
      'validations 3,27 luat-cu',
    ]);
    const dau = t.ghi[0]!;
    expect(dau.v[0]).toHaveLength(25);
    expect(dau.v[0]).not.toContain('cảnh báo cũ');
    expect(dau.v[0]?.[8]).toBe('090000001');
    expect(t.ghi[1]?.v[0]).toEqual(['2026-01', 'Sửa: sdt_ph · SĐT không đúng 10 số', 'chuyển đổi']);
  });

  it('cột ngày ghi ô ngày thật (lọc, sắp xếp được); cột khác dạng chữ', () => {
    const t = tabDich();
    const r = dongKq('CU-T01-2026-0003', '2026-01-05', 'CS1', 'Lead MKT T1', 3).slice(0, 26);
    r[23] = '2026-01-20';
    ghiCtx.ghiTheoCho_(t.sh, [0], [[...r, '2026-01', '', 'chuyển đổi']]);
    const { v, f } = t.ghi[0]!;
    const ngay = v[0]?.[1] as Date;
    expect(Object.prototype.toString.call(ngay)).toBe('[object Date]');
    expect([ngay.getFullYear(), ngay.getMonth() + 1, ngay.getDate()]).toEqual([2026, 1, 5]);
    expect((v[0]?.[23] as Date).getDate()).toBe(20);
    expect(v[0]?.[21]).toBe('');
    expect(f[0]?.[1]).toBe('dd/mm/yyyy');
    expect(f[0]?.[8]).toBe('@');
    expect(t.ghi[1]?.f[0]).toEqual(['@', '@', '@']);
  });

  it('xoá chữ dòng thừa nhưng giữ cột Cảnh báo', () => {
    const t = tabDich();
    ghiCtx.xoaDongCd_(t.sh, 4);
    expect(t.ops).toEqual(['clear 7,1,1,25', 'clear 7,27,1,3']);
  });

  it('tab đích 26 cột: tự thêm 3 cột; đủ cột thì không thêm', () => {
    const t = tabDich(26);
    ghiCtx.damBaoCotCd_(t.sh);
    expect(t.ops).toEqual(['insert 26,3']);
    const du = tabDich();
    ghiCtx.damBaoCotCd_(du.sh);
    expect(du.ops).toEqual([]);
  });

  it('số dòng dữ liệu không tính phần công thức Cảnh báo tràn xuống', () => {
    const dong = (ma: string, canhBao: string) => {
      const r: unknown[] = Array.from({ length: 29 }, () => '');
      r[0] = ma;
      r[25] = canhBao;
      return r;
    };
    expect(
      ghiCtx.soDongDuLieuCd_([dong('A', 'x'), dong('B', ''), dong('', 'x'), dong('', 'y')]),
    ).toBe(2);
    expect(ghiCtx.soDongDuLieuCd_([dong('', 'x')])).toBe(0);
  });
});

type BoSungCtx = {
  bangTongKet_: (soTab: number, kq: unknown) => { dau: string[]; dong: string[][] };
};
const bsCtx = ctx as unknown as BoSungCtx;
type KqDu = Ket & {
  theoTab: { ten: string; dong_tieu_de: number | ''; doc: number; xuat: number }[];
  theoCoSo: Record<string, number>;
  tabKhongDo: string[];
};
const chay = (tabs: { ten: string; dong: unknown[][] }[], hd = '3') =>
  ctx.chuyenDoi_(tabs, { dong_tieu_de: hd }, COT, QUY, {}) as KqDu;
const HEAD = ['Ngày', 'Cơ sở', 'Nguồn', 'Tên PH', 'SĐT', 'Tình trạng'];
const dongCu = (ngay: string, sdt: string) => [ngay, 'Cơ sở A', 'Face', 'PH Giả', sdt, 'Đang gọi'];

describe('Chuyển đổi file cũ thật (Chat 14:34 22/12): ngày chỉ số, dòng tiêu đề lệch, đối soát', () => {
  it('(đ) ô Ngày chỉ ghi số ngày: ghép tháng, năm theo tên tab Tmm-yyyy', () => {
    const kq = chay(
      [
        {
          ten: 'Lead MKT T02-2026',
          dong: [HEAD, dongCu('1', '0912000011'), dongCu('28', '0912000012')],
        },
      ],
      '1',
    );
    expect(kq.ket.map((r) => r[1])).toEqual(['2026-02-01', '2026-02-28']);
    expect(kq.can.filter((c) => c[3] === 'ngay')).toEqual([]);
  });
  it('(đ) chặn: số ngày lớn hơn số ngày của tháng thì Sửa, giữ chữ gốc (như ngày sai dạng)', () => {
    const kq = chay([{ ten: 'Lead MKT T02-2026', dong: [HEAD, dongCu('30', '0912000013')] }], '1');
    expect(kq.ket[0]?.[1]).toBe('30');
    expect(kq.can).toContainEqual([
      'Sửa',
      'Lead MKT T02-2026',
      2,
      'ngay',
      '30',
      'Ngày 30 không có trong tháng 2/2026 (theo tên tab)',
    ]);
  });
  it('(e) dòng tiêu đề không ở dòng gợi ý: tự dò trong 10 dòng đầu, dòng cũ tính đúng số dòng', () => {
    const kq = chay([
      {
        ten: 'Lead MKT T3-2025',
        dong: [['Bảng lead tháng 3'], [], [], [], HEAD, dongCu('5', '0912000014')],
      },
    ]);
    expect(kq.theoTab[0]?.dong_tieu_de).toBe(5);
    expect(kq.ket).toHaveLength(1);
    expect(kq.ket[0]?.[27]).toBe(6);
    expect(kq.can.filter((c) => String(c[5]).includes('thiếu cột bắt buộc'))).toEqual([]);
  });
  it('(e) chặn: không dò ra dòng tiêu đề thì bỏ tab, ghi tên tab', () => {
    const kq = chay([
      {
        ten: 'Lead MKT T4-2025',
        dong: [
          ['Ngày', 'Tên PH'],
          ['1', 'PH Giả'],
        ],
      },
    ]);
    expect(kq.ket).toHaveLength(0);
    expect(kq.tabKhongDo).toEqual(['Lead MKT T4-2025']);
    expect(kq.dem.tab_khong_do).toBe(1);
  });
  it('(h) TONG_KET: số dòng đọc, xuất theo từng tab và theo từng cơ sở', () => {
    const kq = chay(
      [
        {
          ten: 'Lead MKT T3-2025',
          dong: [HEAD, dongCu('5', '0912000015'), dongCu('6', '0912000016')],
        },
        { ten: 'Lead MKT T4-2025', dong: [['không có tiêu đề']] },
      ],
      '1',
    );
    expect(kq.theoTab).toEqual([
      { ten: 'Lead MKT T3-2025', dong_tieu_de: 1, doc: 2, xuat: 2 },
      { ten: 'Lead MKT T4-2025', dong_tieu_de: '', doc: 0, xuat: 0 },
    ]);
    expect(kq.theoCoSo).toEqual({ CS1: 2 });
    const bang = bsCtx.bangTongKet_(2, kq);
    expect(bang.dau).toHaveLength(4);
    expect(bang.dong).toContainEqual(['Tab không dò ra dòng tiêu đề', 'Lead MKT T4-2025', '', '']);
    expect(bang.dong).toContainEqual(['Lead MKT T3-2025', '1', '2', '2']);
    expect(bang.dong).toContainEqual(['Lead MKT T4-2025', 'không dò ra', '0', '0']);
    expect(bang.dong).toContainEqual(['CS1', '2', '', '']);
    bang.dong.forEach((r) => expect(r).toHaveLength(4));
  });
  // Ô SĐT nhiều số, chỉ chữ, sai chữ số (Chat 15:41 22/12). Số giả 0912000xxx.
  const sdtKq = (o: string[]) =>
    chay(
      [{ ten: 'Lead MKT T05-2026', dong: [HEAD, ...o.map((x, i) => dongCu(String(i + 1), x))] }],
      '1',
    );
  const canSdt = (kq: KqDu) => kq.can.filter((c) => c[3] === 'sdt_ph');
  it('(SĐT 1) ô có 2 số: lấy số đầu không nhãn con/zalo/bố, cả ô vào Ghi chú «SĐT khác», mức Lưu ý', () => {
    const kq = sdtKq([
      '0912000021 - 0912000022',
      'con 0912000023, mẹ 0912 000 024',
      '0912000025 (zalo) / bố 0912000026',
      'zalo 0912000027 con 0912000028',
    ]);
    expect(kq.ket.map((r) => r[8])).toEqual([
      '0912000021',
      '0912000024',
      '0912000026',
      '0912000027',
    ]);
    expect(kq.ket[0]?.[24]).toContain('SĐT khác: 0912000021 - 0912000022');
    expect(canSdt(kq).map((c) => c[0])).toEqual(['Lưu ý', 'Lưu ý', 'Lưu ý', 'Lưu ý']);
  });
  it('(SĐT 1) hai số dính nhau bằng dấu cách, thiếu số 0 đầu khi đúng 9 chữ số: tách được', () => {
    const kq = sdtKq(['0912 000 031 0912 000 032', 'bố 912000033 mẹ 912000034']);
    expect(kq.ket.map((r) => r[8])).toEqual(['0912000031', '0912000034']);
  });
  it('(SĐT 1) một số kèm ghi chú dán nhầm (có giờ): lấy số, ô gốc vào Ghi chú «SĐT cũ», Lưu ý', () => {
    const kq = sdtKq(['0912000041 gọi sau 5h chiều']);
    expect(kq.ket[0]?.[8]).toBe('0912000041');
    expect(kq.ket[0]?.[24]).toContain('SĐT cũ: 0912000041 gọi sau 5h chiều');
    expect(canSdt(kq)[0]?.[0]).toBe('Lưu ý');
  });
  it('(SĐT 2) ô không có số («add zalo»): SĐT trống, chữ vào Ghi chú, Lưu ý', () => {
    const kq = sdtKq(['add zalo']);
    expect(kq.ket[0]?.[8]).toBe('');
    expect(kq.ket[0]?.[24]).toContain('SĐT cũ: add zalo');
    expect(canSdt(kq)[0]?.[0]).toBe('Lưu ý');
  });
  it('(SĐT 3) chặn: thiếu/thừa chữ số thì SĐT trống, chữ vào Ghi chú, giữ mức Sửa, không đoán', () => {
    const kq = sdtKq(['09120000', '091200005111']);
    expect(kq.ket.map((r) => r[8])).toEqual(['', '']);
    expect(kq.ket[1]?.[24]).toContain('SĐT cũ: 091200005111');
    expect(canSdt(kq).map((c) => c[0])).toEqual(['Sửa', 'Sửa']);
  });
  it('(SĐT 5) 9 chữ số: chỉ đầu 3, 5, 7, 8, 9 mới thêm 0; đầu khác là số sai, mức Sửa', () => {
    const kq = sdtKq([
      '912000053',
      '312000054',
      '212000055',
      '112000056',
      '412000057',
      '612000058',
    ]);
    expect(kq.ket.map((r) => r[8])).toEqual(['0912000053', '0312000054', '', '', '', '']);
    expect(kq.ket[2]?.[24]).toContain('212000055');
    expect(canSdt(kq).map((c) => c[0])).toEqual(['Sửa', 'Sửa', 'Sửa', 'Sửa']);
  });
  it('(SĐT 4) trùng SĐT so cả số phụ; ô một số bình thường không đổi', () => {
    const kq = sdtKq(['0912000051', 'mẹ 0912000052 bố 0912000051', '0912000052']);
    expect(kq.ket[0]?.[8]).toBe('0912000051');
    expect(kq.ket[0]?.[24]).toBe('');
    expect(kq.dem.trung_sdt).toBe(2);
    expect(
      canSdt(kq).filter((c) => c[5] === 'Trùng SĐT với Lead MKT T05-2026 dòng 2'),
    ).toHaveLength(1);
    expect(
      canSdt(kq).filter((c) => c[5] === 'Trùng SĐT với Lead MKT T05-2026 dòng 3'),
    ).toHaveLength(1);
    const daCo = ctx.chuyenDoi_(
      [{ ten: 'Lead MKT T05-2026', dong: [HEAD, dongCu('1', 'mẹ 0912000061 bố 0912000062')] }],
      { dong_tieu_de: '1' },
      COT,
      QUY,
      { '0912000062': true },
    );
    expect(daCo.ket[0]?.[28]).toBe('Có');
  });
});

describe('Đổ vào file 2027 đã khoá (khuôn gọn 15 cột, Chat 19:55 28/12)', () => {
  it('bấm menu thì báo rõ, ném lỗi, không mở file 2027, không chuyển đổi', () => {
    const toasts: string[] = [];
    const goi: string[] = [];
    const k: Record<string, unknown> = {
      SpreadsheetApp: {
        getActive: () => ({
          toast: (m: string) => toasts.push(m),
          getSheetByName: () => {
            goi.push('getSheetByName');
            return null;
          },
        }),
        openById: () => {
          goi.push('openById');
          return null;
        },
      },
    };
    runInNewContext(SRC, k);
    expect(() => (k.doVaoFile2027 as () => void)()).toThrow(/Đã khoá «Đổ vào file 2027»/);
    expect(toasts[0]).toContain('khuôn gọn 15 cột');
    expect(goi).toEqual([]);
  });
});
