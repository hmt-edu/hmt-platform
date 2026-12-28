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

describe('Đổ vào file 2027 đã khoá (khuôn gọn 18 cột, Chat 19:55 28/12)', () => {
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
    expect(toasts[0]).toContain('khuôn gọn 18 cột');
    expect(goi).toEqual([]);
  });
});

// ---------- Thêm lead 2026 mới vào file 2027 (đợt cuối 31/12) ----------
type ThemCtx = {
  dongGonCd_: (r: unknown[], tz: string, src?: Record<string, string>) => unknown[];
  chonDongThem_: (
    moi: unknown[][],
    khoaCo: string[],
    tz: string,
  ) => { them: unknown[][]; daCo: number; nam2027: number };
  themLead2026: () => void;
  themLead2026ChayThu: () => void;
  ghepBaBen_: (
    mot: unknown[][],
    hai: unknown[][],
    tz: string,
  ) => { cap: number[][]; motLe: number[]; haiLe: number[] };
  soBaBen_: (
    g1: unknown[],
    g2: unknown[],
    r3: unknown[],
    tz: string,
  ) => { sua: unknown[][]; vuong: unknown[][] };
  khoaThem_: (sdt: unknown, ph: unknown, ngay: string) => string;
  chayChuyenDoi_: unknown;
  docCauHinhCd_: unknown;
};
const TZ = 'Asia/Ho_Chi_Minh';
const UTIL = {
  parseDate: (s: string) => new Date(s + 'T00:00:00+07:00'),
  formatDate: (d: Date, _tz: string, f: string) => {
    const s = new Date(d.getTime() + 7 * 36e5).toISOString().slice(0, 10);
    return f === 'dd/MM/yyyy' ? s.split('-').reverse().join('/') : s;
  },
};
function themCtx(extra: Record<string, unknown> = {}) {
  const k = { Utilities: UTIL, console: { log: () => undefined }, ...extra } as unknown as ThemCtx;
  runInNewContext(SRC, k);
  return k;
}
/** Dòng 29 cột như nhomDongDo_: 26 cột khuôn + Tháng + Cần xem + Nguồn dòng. */
function dong29(o: Record<number, unknown>) {
  const r: unknown[] = Array.from({ length: 29 }, () => '');
  Object.entries(o).forEach(([c, v]) => (r[+c - 1] = v));
  return r;
}

describe('Thêm lead 2026 mới vào tab «<cơ sở> 2026» khuôn gọn 18 cột (v12)', () => {
  const k = themCtx();
  it('dòng 29 cột → 18 cột: đúng cột, Source theo Channel ở DANH_MUC, SĐT 10 số, Tháng Năm là số, cột bỏ và Cần xem nối vào Ghi chú', () => {
    const o = k.dongGonCd_(
      dong29({
        1: 'CU-T12-2026-0007',
        2: '2026-12-29',
        3: 'CS1',
        4: 'Source cũ',
        5: 'Zalo',
        8: 'PH A',
        9: '912345678',
        10: 'HS A',
        11: '6',
        12: '2015',
        13: 'THCS Mẫu',
        17: 'L4 · Tiềm năng',
        25: 'gọi lại',
        28: 'Sửa: sdt_ph',
      }),
      TZ,
      { Zalo: 'Online' },
    );
    expect(o).toHaveLength(18);
    expect((o[1] as Date).toISOString()).toBe('2026-12-28T17:00:00.000Z');
    expect([o[2], o[3], o[4], o[5], o[7], o[8], o[9], o[10], o[13], o[16]]).toEqual([
      12,
      2026,
      'Online',
      'Zalo',
      'PH A',
      '0912345678',
      'HS A',
      '6',
      'L4 · Tiềm năng',
      'CU-T12-2026-0007',
    ]);
    expect(o[15]).toBe('gọi lại · Trường: THCS Mẫu · NS: 2015 · Cần xem: Sửa: sdt_ph');
  });
  it('thiếu ngày nhận: Tháng, Năm lấy theo mã chuyển đổi', () => {
    const o = k.dongGonCd_(dong29({ 1: 'CU-T11-2026-0003', 8: 'PH B', 9: '0911111111' }), TZ);
    expect([o[1], o[2], o[3]]).toEqual(['', 11, 2026]);
  });
  it('đối theo SĐT + ngày, đếm số lần (hai em cùng PH cùng ngày); bỏ dòng ngày 2027; chạy lại không thêm', () => {
    const a = dong29({ 2: '2026-12-29', 8: 'PH A', 9: '0912345678', 10: 'Em 1' });
    const b = dong29({ 2: '2026-12-29', 8: 'PH A', 9: '0912345678', 10: 'Em 2' });
    const c = dong29({ 2: '2026-12-30', 8: 'PH C', 9: '' });
    const d = dong29({ 2: '2027-01-02', 8: 'PH D', 9: '0933333333' });
    const kq = k.chonDongThem_([a, b, c, d], ['0912345678|2026-12-29'], TZ);
    expect(kq.daCo).toBe(1);
    expect(kq.nam2027).toBe(1);
    expect(kq.them.map((r) => r[9])).toEqual(['Em 2', '']);
    const lai = k.chonDongThem_(
      [a, b, c, d],
      ['0912345678|2026-12-29', '0912345678|2026-12-29', k.khoaThem_('', 'PH C', '2026-12-30')],
      TZ,
    );
    expect(lai.them).toHaveLength(0);
  });

  it('ghép ba lượt: cùng mã + khoá; cùng khoá khi số dòng lệch; cùng mã + cùng tên khi SĐT đã sửa; khác người thì không ghép', () => {
    const mot = [
      dong29({ 1: 'CU-T12-2026-0005', 2: '2026-12-01', 8: 'PH A', 9: '0911111111' }),
      dong29({ 1: 'CU-T12-2026-0006', 2: '2026-12-02', 8: 'PH B', 9: '0922222222' }),
      dong29({ 1: 'CU-T12-2026-0007', 2: '2026-12-03', 8: 'PH C', 9: '0933333333' }),
      dong29({ 1: 'CU-T12-2026-0008', 2: '2026-12-04', 8: 'PH D', 9: '0944444444' }),
    ];
    const hai = [
      dong29({ 1: 'CU-T12-2026-0005', 2: '2026-12-01', 8: 'PH A', 9: '0911111111' }),
      // dòng chèn ở trên: B lùi xuống 0007, mã 0006 nay là người khác
      dong29({ 1: 'CU-T12-2026-0006', 2: '2026-12-02', 8: 'PH Mới', 9: '0955555555' }),
      dong29({ 1: 'CU-T12-2026-0007', 2: '2026-12-02', 8: 'PH B', 9: '0922222222' }),
      // C sửa SĐT, mã lùi theo nên không ghép được bằng mã; D sửa SĐT, mã giữ nguyên
      dong29({ 1: 'CU-T12-2026-0008', 2: '2026-12-04', 8: 'PH D', 9: '0949999999' }),
    ];
    const g = k.ghepBaBen_(mot, hai, TZ);
    expect(g.cap).toEqual([
      [0, 0],
      [1, 2],
      [3, 3],
    ]);
    expect(g.motLe).toEqual([2]);
    expect(g.haiLe).toEqual([1]);
  });

  it('so ba bên: file cũ sửa, tab 2026 chưa sửa thì cập nhật; tab 2026 đã sửa khác thì vướng; đã giống thì thôi; ô ngày và chữ ngày coi như nhau', () => {
    const g1: unknown[] = Array.from({ length: 18 }, () => '');
    g1[1] = new Date('2026-11-30T17:00:00.000Z');
    g1[13] = 'L3';
    g1[15] = 'gọi lại';
    g1[10] = '6';
    const g2 = [...g1];
    g2[1] = '2026-12-01';
    g2[13] = 'L5';
    g2[15] = 'gọi lại · hẹn thứ 7';
    g2[10] = '7';
    const r3 = [...g1];
    r3[1] = '2026-12-01';
    r3[15] = 'gọi lại · 28/12 đã gọi';
    r3[10] = 6;
    const s = k.soBaBen_(g1, g2, r3, TZ);
    expect(s.sua).toEqual([
      ['KHOI', '7'],
      ['GIAI_DOAN', 'L5'],
    ]);
    expect(s.vuong).toEqual([
      ['GHI_CHU', 'gọi lại', 'gọi lại · hẹn thứ 7', 'gọi lại · 28/12 đã gọi'],
    ]);
  });

  /** Tab giả theo ô; ghi lại mọi lần ghi. */
  function tabGia(ten: string, o: Map<string, unknown>, ghi: string[]) {
    const vung = (r: number, c: number, n = 1, m = 1) => {
      const v: Record<string, unknown> = {
        getValues: () =>
          Array.from({ length: n }, (_, i) =>
            Array.from({ length: m }, (_, j) => o.get(`${r + i}:${c + j}`) ?? ''),
          ),
        getDataValidations: () => [],
        clearDataValidations: () => v,
        setDataValidations: (x: unknown[][]) => {
          x.forEach((y, i) => o.set(`luat ${r + i}:${c}`, y[0]));
          return v;
        },
        setNumberFormat: () => v,
        setNumberFormats: () => v,
        setFontWeight: () => v,
        setValue: (x: unknown) => {
          ghi.push(`${ten} ${r}:${c}`);
          o.set(`${r}:${c}`, x);
          return v;
        },
        setValues: (x: unknown[][]) => {
          ghi.push(`${ten} ${r}:${c} ${n}x${m}`);
          x.forEach((y, i) => y.forEach((z, j) => o.set(`${r + i}:${c + j}`, z)));
          return v;
        },
      };
      return v;
    };
    return {
      getName: () => ten,
      getLastRow: () =>
        Math.max(
          0,
          ...[...o.keys()]
            .filter((x) => !x.startsWith('luat'))
            .map((x) => Number(x.split(':')[0] ?? 0)),
        ),
      getMaxRows: () => 1000,
      insertRowsAfter: () => undefined,
      clearContents: () => o.clear(),
      setFrozenRows: () => undefined,
      getRange: vung,
    };
  }
  function datDong(o: Map<string, unknown>, r: number, v: Record<number, unknown>) {
    Object.entries(v).forEach(([c, x]) => o.set(`${r}:${c}`, x));
  }

  it('chạy menu: cập nhật theo ba bên, gắn lại Lý do, thêm dòng mới, SĐT sửa không thành dòng mới, dòng mất chỉ liệt kê; chạy thử không ghi; chạy lại không làm gì thêm', () => {
    const ghi: string[] = [];
    // (1) bản lúc chuyển «CS1 (khuôn cũ)»: 29 cột từ dòng 3
    const o1 = new Map<string, unknown>();
    const A = {
      1: 'CU-T12-2026-0005',
      2: '2026-12-01',
      3: 'CS1',
      5: 'Zalo',
      8: 'PH A',
      9: '0911111111',
      17: 'L3',
      18: 'Chưa nghe máy',
      25: 'gọi lại',
    };
    const B = {
      1: 'CU-T12-2026-0006',
      2: '2026-12-02',
      3: 'CS1',
      5: 'Zalo',
      8: 'PH B',
      9: '0922222222',
      17: 'L3',
      25: 'b',
    };
    const Cc = {
      1: 'CU-T12-2026-0007',
      2: '2026-12-03',
      3: 'CS1',
      5: 'Zalo',
      8: 'PH C',
      9: '0933333333',
      17: 'L3',
    };
    const D = {
      1: 'CU-T12-2026-0008',
      2: '2026-12-04',
      3: 'CS1',
      5: 'Zalo',
      8: 'PH D',
      9: '0944444444',
      17: 'L3',
    };
    [A, B, Cc, D].forEach((x, i) => datDong(o1, 3 + i, x));
    // (3) tab «CS1 2026» bây giờ: 18 cột từ dòng 2 (B đã sửa Ghi chú ở file 2027)
    const o3 = new Map<string, unknown>();
    const gon = (x: Record<number, unknown>, ghiChu: unknown) => ({
      2: new Date(`${String(x[2])}T00:00:00+07:00`),
      6: 'Zalo',
      8: x[8],
      9: x[9],
      14: x[17],
      15: x[18] ?? '',
      16: ghiChu,
      17: x[1],
    });
    datDong(o3, 2, gon(A, 'gọi lại'));
    datDong(o3, 3, gon(B, 'b · 27/12 sale sửa'));
    datDong(o3, 4, gon(Cc, ''));
    datDong(o3, 5, gon(D, ''));
    // DANH_MUC file 2027
    const odm = new Map<string, unknown>();
    datDong(odm, 2, { 1: 'CHANNEL', 2: 'Zalo', 3: 'Online', 5: 'Có' });
    datDong(odm, 3, { 1: 'NHOM_CON', 2: 'Đã hẹn', 3: 'L5', 5: 'Có' });
    datDong(odm, 4, { 1: 'NHOM_CON', 2: 'Hẹn lại', 3: 'L5', 5: 'Có' });
    const sh1 = tabGia('CS1 (khuôn cũ)', o1, ghi);
    const sh3 = tabGia('CS1 2026', o3, ghi);
    const dm = tabGia('DANH_MUC', odm, ghi);
    const oXem = new Map<string, unknown>();
    const xem = tabGia('XEM_2026', oXem, []);
    // (2) file cũ bây giờ: A lên L5 · Đã hẹn; B sửa Ghi chú (vướng); C sửa SĐT; D không còn; E mới
    const ket = [
      { ...A, 17: 'L5', 18: 'Đã hẹn' },
      { ...B, 25: 'b · sửa ở file cũ' },
      { ...Cc, 9: '0939999999' },
      {
        1: 'CU-T12-2026-0009',
        2: '2026-12-30',
        3: 'CS1',
        5: 'Zalo',
        8: 'PH E',
        9: '0955555555',
        17: 'L1',
      },
    ].map((x) => [...dong29(x).slice(0, 26), 'T12', 1, '']);
    const toasts: string[] = [];
    const t = themCtx({
      SpreadsheetApp: {
        getActive: () => ({
          toast: (m: string) => toasts.push(m),
          getSheetByName: () => xem,
          insertSheet: () => xem,
        }),
        openById: () => ({
          getSpreadsheetTimeZone: () => TZ,
          getSheets: () => [sh3, sh1, dm],
          getSheetByName: (n: string) => ({ 'CS1 2026': sh3, DANH_MUC: dm })[n] ?? null,
        }),
        newDataValidation: () => {
          const b = {
            ds: [] as unknown,
            requireValueInList: (d: unknown) => ((b.ds = d), b),
            setAllowInvalid: () => b,
            build: () => ({ ds: b.ds }),
          };
          return b;
        },
      },
    });
    t.docCauHinhCd_ = () => ({ file_2027: 'file-gia' });
    t.chayChuyenDoi_ = () => ({ kq: { ket, can: [] } });

    t.themLead2026ChayThu();
    expect(ghi).toEqual([]);
    expect(toasts[0]).toContain('CHẠY THỬ');
    expect(toasts[0]).toContain('thêm 1 dòng');
    expect(toasts[0]).toContain('cập nhật 2 dòng (3 ô); vướng 1 ô');
    const viec = [...oXem.entries()].filter(([k2]) => k2.endsWith(':1')).map(([, v]) => v);
    expect(viec).toContain('Không còn ở file cũ (không xoá)');
    expect(viec).toContain('Vướng: tab 2026 cũng đã sửa (không ghi)');

    t.themLead2026();
    expect(o3.get('2:14')).toBe('L5');
    expect(o3.get('2:15')).toBe('Đã hẹn');
    expect(o3.get('luat 2:15')).toEqual({ ds: ['Đã hẹn', 'Hẹn lại'] });
    expect(o3.get('3:16')).toBe('b · 27/12 sale sửa');
    expect(o3.get('4:9')).toBe('0939999999');
    expect(o3.get('5:8')).toBe('PH D');
    expect(o3.get('6:8')).toBe('PH E');
    expect(o3.get('6:5')).toBe('Online');
    expect(o3.get('7:8') ?? '').toBe('');
    expect(ghi.every((x) => x.startsWith('CS1 2026'))).toBe(true);

    const truoc = ghi.length;
    t.themLead2026();
    expect(ghi).toHaveLength(truoc);
    expect(toasts[2]).toContain('thêm 0 dòng');
    expect(toasts[2]).toContain('cập nhật 0 dòng');
  });

  it('không có tab «(khuôn cũ)»: chỉ thêm dòng (đối với cả tab 2026), báo trong toast, không cập nhật', () => {
    const ghi: string[] = [];
    const o3 = new Map<string, unknown>();
    datDong(o3, 2, {
      2: new Date('2026-12-01T00:00:00+07:00'),
      8: 'PH A',
      9: '0911111111',
      14: 'L3',
      17: 'CU-T12-2026-0005',
    });
    const sh3 = tabGia('CS1 2026', o3, ghi);
    const xem = tabGia('XEM_2026', new Map(), []);
    const ket = [
      { 1: 'CU-T12-2026-0005', 2: '2026-12-01', 3: 'CS1', 8: 'PH A', 9: '0911111111', 17: 'L5' },
      { 1: 'CU-T12-2026-0009', 2: '2026-12-30', 3: 'CS1', 8: 'PH E', 9: '0955555555' },
    ].map((x) => [...dong29(x).slice(0, 26), 'T12', 1, '']);
    const toasts: string[] = [];
    const t = themCtx({
      SpreadsheetApp: {
        getActive: () => ({ toast: (m: string) => toasts.push(m), getSheetByName: () => xem }),
        openById: () => ({
          getSpreadsheetTimeZone: () => TZ,
          getSheets: () => [sh3],
          getSheetByName: (n: string) => (n === 'CS1 2026' ? sh3 : null),
        }),
        newDataValidation: () => ({
          requireValueInList: () => ({ setAllowInvalid: () => ({ build: () => 'luat' }) }),
        }),
      },
    });
    t.docCauHinhCd_ = () => ({ file_2027: 'file-gia' });
    t.chayChuyenDoi_ = () => ({ kq: { ket, can: [] } });
    t.themLead2026();
    expect(o3.get('2:14')).toBe('L3');
    expect(o3.get('3:8')).toBe('PH E');
    expect(toasts[0]).toContain('Không có tab khuôn cũ của CS1: chỉ thêm dòng.');
    expect(toasts[0]).toContain('thêm 1 dòng (đã có 1), cập nhật 0 dòng');
  });

  it('lượt 3 chỉ ghép khi đổi đúng một nửa khoá và cùng tên PH (ra soát 23:14)', () => {
    const mot = [
      dong29({ 1: 'CU-T12-2026-0005', 2: '2026-12-01', 8: 'Mẹ', 9: '0911111111', 10: 'An' }),
      dong29({
        1: 'CU-T12-2026-0006',
        2: '2026-12-02',
        8: 'Chị Hương',
        9: '0922222222',
        10: 'Bình',
      }),
    ];
    const hai = [
      // cùng mã, cùng tên PH nhưng đổi cả SĐT lẫn ngày: người khác ở cùng vị trí
      dong29({ 1: 'CU-T12-2026-0005', 2: '2026-12-09', 8: 'Mẹ', 9: '0988888888', 10: 'Cường' }),
      // cùng mã, đổi SĐT, cùng tên HS nhưng khác tên PH
      dong29({
        1: 'CU-T12-2026-0006',
        2: '2026-12-02',
        8: 'Anh Tuấn',
        9: '0977777777',
        10: 'Bình',
      }),
    ];
    const g = k.ghepBaBen_(mot, hai, TZ);
    expect(g.cap).toEqual([]);
    expect(g.motLe).toEqual([0, 1]);
    expect(g.haiLe).toEqual([0, 1]);
  });

  it('xoá một dòng giữa tab tháng rồi thêm khách ở cuối: chạy hai lần chỉ thêm 1 dòng, mã không trùng (ra soát 23:14)', () => {
    const ghi: string[] = [];
    const A = { 1: 'CU-T12-2026-0005', 2: '2026-12-01', 3: 'CS1', 8: 'PH A', 9: '0911111111' };
    const B = { 1: 'CU-T12-2026-0006', 2: '2026-12-02', 3: 'CS1', 8: 'PH B', 9: '0922222222' };
    const Cc = { 1: 'CU-T12-2026-0007', 2: '2026-12-03', 3: 'CS1', 8: 'PH C', 9: '0933333333' };
    const o1 = new Map<string, unknown>();
    [A, B, Cc].forEach((x, i) => datDong(o1, 3 + i, x));
    const o3 = new Map<string, unknown>();
    [A, B, Cc].forEach((x, i) =>
      datDong(o3, 2 + i, { 2: new Date(`${x[2]}T00:00:00+07:00`), 8: x[8], 9: x[9], 17: x[1] }),
    );
    const sh1 = tabGia('CS1 (khuôn cũ)', o1, ghi);
    const sh3 = tabGia('CS1 2026', o3, ghi);
    const oXem = new Map<string, unknown>();
    const xem = tabGia('XEM_2026', oXem, []);
    // B bị xoá: C dời lên 0006; khách mới E ở cuối mang mã 0007 (trùng mã C ở tab 2026)
    const ket = [
      A,
      { ...Cc, 1: 'CU-T12-2026-0006' },
      { 1: 'CU-T12-2026-0007', 2: '2026-12-30', 3: 'CS1', 8: 'PH E', 9: '0955555555' },
    ].map((x) => [...dong29(x).slice(0, 26), 'T12', 1, '']);
    const toasts: string[] = [];
    const t = themCtx({
      SpreadsheetApp: {
        getActive: () => ({ toast: (m: string) => toasts.push(m), getSheetByName: () => xem }),
        openById: () => ({
          getSpreadsheetTimeZone: () => TZ,
          getSheets: () => [sh3, sh1],
          getSheetByName: (n: string) => (n === 'CS1 2026' ? sh3 : null),
        }),
        newDataValidation: () => ({
          requireValueInList: () => ({ setAllowInvalid: () => ({ build: () => 'luat' }) }),
        }),
      },
    });
    t.docCauHinhCd_ = () => ({ file_2027: 'file-gia' });
    t.chayChuyenDoi_ = () => ({ kq: { ket, can: [] } });
    t.themLead2026();
    expect([...oXem.values()]).toContain('Không còn ở file cũ (không xoá)');
    expect(
      [...oXem.values()].some((v) => String(v).includes('Cần xem: mã cũ CU-T12-2026-0007')),
    ).toBe(true);
    t.themLead2026();
    expect(o3.get('5:8')).toBe('PH E');
    expect(o3.get('5:17')).toBe('CU-T12-2026-0007-2');
    expect(o3.get('6:8') ?? '').toBe('');
    const ma = [2, 3, 4, 5].map((r) => o3.get(`${r}:17`));
    expect(new Set(ma).size).toBe(4);
    expect(toasts[0]).toContain('thêm 1 dòng');
    expect(toasts[1]).toContain('thêm 0 dòng');
  });
});
