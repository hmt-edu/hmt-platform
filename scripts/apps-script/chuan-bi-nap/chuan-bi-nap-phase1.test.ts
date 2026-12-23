// Kiểm Phase 1 CS4 của Apps Script chuẩn bị nạp (A-1313): gộp MKT + Hẹn test theo SĐT, loại học sinh, TRUY_VET. Dữ liệu giả: tên «Mẫu», SĐT 0900xxxxxx.
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { runInNewContext } from 'node:vm';
import { beforeAll, describe, expect, it } from 'vitest';

type Grid = unknown[][];
type FakeSheet = {
  name: string;
  data: Grid;
  getName: () => string;
  setName: (n: string) => FakeSheet;
  getDataRange: () => { getValues: () => Grid };
  getRange: (
    r: number,
    c: number,
    nr?: number,
    nc?: number,
  ) => {
    setNumberFormat: () => void;
    setValues: (v: Grid) => void;
    getValues: () => Grid;
  };
  clearContents: () => void;
  getLastColumn: () => number;
};

function sheet(name: string, data: Grid = []): FakeSheet {
  const s: FakeSheet = {
    name,
    data,
    getName: () => s.name,
    setName: (n) => ((s.name = n), s),
    getDataRange: () => ({ getValues: () => s.data.map((r) => [...r]) }),
    getRange: (r, c, nr = 1, nc = 1) => ({
      setNumberFormat: () => undefined,
      setValues: (v) => {
        v.forEach((row, i) => {
          const target = (s.data[r - 1 + i] ??= []);
          row.forEach((cell, j) => (target[c - 1 + j] = cell));
        });
      },
      getValues: () =>
        Array.from({ length: nr }, (_x, i) =>
          Array.from({ length: nc }, (_y, j) => s.data[r - 1 + i]?.[c - 1 + j] ?? ''),
        ),
    }),
    clearContents: () => (s.data = []),
    getLastColumn: () => Math.max(0, ...s.data.map((r) => r.length)),
  };
  return s;
}

function book(id: string, sheets: FakeSheet[]) {
  return {
    getId: () => id,
    getSheets: () => sheets,
    getSheetByName: (n: string) => sheets.find((s) => s.name === n) ?? null,
    insertSheet: (n: string) => {
      const s = sheet(n);
      sheets.push(s);
      return s;
    },
    toast: () => undefined,
  };
}

const DIR = 'scripts/apps-script/chuan-bi-nap';
const SRC = readdirSync(DIR)
  .filter((f) => f.endsWith('.gs'))
  .sort()
  .map((f) => readFileSync(join(DIR, f), 'utf8'))
  .join('\n');

function load(files: Record<string, ReturnType<typeof book>>, active: ReturnType<typeof book>) {
  const ctx: Record<string, unknown> = {
    SpreadsheetApp: {
      openById: (id: string) => {
        const f = files[id];
        if (!f) throw new Error('không mở được');
        return f;
      },
      getActiveSpreadsheet: () => active,
      getActive: () => active,
    },
  };
  runInNewContext(SRC, ctx);
  return ctx as Record<string, (...a: unknown[]) => unknown>;
}

describe('Phase 1 CS4 (cơ hội từ MKT + Hẹn test, không lớp/học sinh)', () => {
  const mktHead = [
    'Ngày',
    'Họ và tên HS',
    'Lớp',
    'Trường',
    'SĐT HS',
    'Họ và tên PH',
    'SĐT PH',
    'Nhu cầu KH',
    'Nguồn',
    'Cơ sở',
    'Người phụ trách',
    'Tình trạng',
    'Note Marketing',
    'Valid',
  ];
  // Cột A của file MKT là tên người (bỏ qua), tiêu đề ở hàng 3.
  const mktTab = (ten: string, rows: unknown[][]) =>
    sheet(ten, [
      ['LƯU Ý'],
      [''],
      ['', ...mktHead],
      ...rows.map((r) => ['x', ...r, ...(r.length < mktHead.length ? ['TRUE'] : [])]),
    ]);
  const mkt = book('MK', [
    mktTab('Lead MKT T1-2026', [
      [
        5,
        'Học sinh Mẫu 11',
        '6',
        '',
        '',
        'PH Mẫu 11',
        '900000011',
        '',
        'Page T9',
        'HMT4',
        'Tư vấn Mẫu',
        'Tiềm năng LV1',
        '',
      ],
      [
        7,
        'Học sinh Mẫu 12',
        '6',
        '',
        '',
        'PH Mẫu 12',
        '0900000012',
        '',
        'Page T9',
        'ONLINE',
        'Tư vấn Mẫu',
        'Tiềm năng LV1',
        '',
      ],
      [
        9,
        'Học sinh Mẫu 13',
        '7',
        '',
        '',
        'PH Mẫu 13',
        '0900000013',
        '',
        'Page T9',
        'HMT4',
        'Nhân viên nghỉ',
        'Tiềm năng LV1',
        '',
      ],
      [
        11,
        'Học sinh Mẫu 14',
        '7',
        '',
        '',
        'PH Mẫu 14',
        '0900000014',
        '',
        'Page T9',
        'HMT4',
        'Tư vấn Mẫu',
        'Tiềm năng LV1',
        '',
      ],
      [
        12,
        'Học sinh Mẫu 15',
        '7',
        '',
        '',
        'PH Mẫu 15',
        '123',
        '',
        'Page T9',
        'HMT4',
        'Tư vấn Mẫu',
        'Tiềm năng LV1',
        '',
      ],
    ]),
    mktTab('Lead MKT T2-2026', [
      [
        20,
        'Học sinh Mẫu 11',
        '6',
        '',
        '',
        'PH Mẫu 11',
        '0900000011',
        '',
        'Page T9',
        'HMT4',
        '',
        'Chốt',
        '',
      ],
      // SĐT chỉ có ở «3. Đang học» (file Học phí): phải bị loại «đã là học sinh».
      [
        21,
        'Học sinh Mẫu 20',
        '6',
        '',
        '',
        'PH Mẫu 20',
        '900000020',
        '',
        'Page T9',
        'HMT4',
        '',
        'Chốt',
        '',
      ],
    ]),
    mktTab('Lead MKT T4-2026', [
      // Tình trạng gốc TRỐNG: giai đoạn trống thì vẫn phải ghi CAN_NGUOI_XEM (Agent Migrate 14/12).
      [
        3,
        'Học sinh Mẫu 50',
        '6',
        '',
        '',
        'PH Mẫu 50',
        '900000050',
        '',
        'Page T9',
        'HMT4',
        '',
        '',
        '',
      ],
    ]),
    mktTab('Lead MKT T3-2026', [
      [
        '15/12/2025',
        'Học sinh Mẫu 17',
        '8',
        '',
        '',
        'PH Mẫu 17',
        '0900000017',
        '',
        'Page T9',
        'HMT4',
        'Tư vấn Mẫu',
        'Tiềm năng LV1',
        '',
      ],
      // Valid = FALSE: không tạo cơ hội (VALID_FALSE).
      [
        18,
        'Học sinh Mẫu 31',
        '8',
        '',
        '',
        'PH Mẫu 31',
        '0900000031',
        '',
        'Page T9',
        'HMT4',
        'Tư vấn Mẫu',
        'Tiềm năng LV1',
        '',
        'FALSE',
      ],
    ]),
    // Tab 2025 và tab lạ: không lấy.
    mktTab('Lead MKT T12-2025', [
      [3, 'Học sinh Mẫu 18', '8', '', '', 'PH', '0900000018', '', '', 'HMT4', '', 'Chốt', ''],
    ]),
    mktTab('Lead MKT Ebook 2026', [
      [3, 'Học sinh Mẫu 19', '8', '', '', 'PH', '0900000019', '', '', 'HMT4', '', 'Chốt', ''],
    ]),
    // Tab ngoài mẫu «Lead MKT T*-2026» (file thật có Báo cáo, Chi tiết, Lead Workshop, Học miễn phí): không đọc.
    mktTab('Báo cáo Lead MKT T1-2026', [
      [3, 'Học sinh Mẫu 41', '8', '', '', 'PH', '0900000041', '', '', 'HMT4', '', 'Chốt', ''],
    ]),
    mktTab('Chi tiết Lead MKT T1-2026', [
      [3, 'Học sinh Mẫu 42', '8', '', '', 'PH', '0900000042', '', '', 'HMT4', '', 'Chốt', ''],
    ]),
    mktTab('Lead Workshop T3-2026', [
      [3, 'Học sinh Mẫu 43', '8', '', '', 'PH', '0900000043', '', '', 'HMT4', '', 'Chốt', ''],
    ]),
    mktTab('Học miễn phí', [
      [3, 'Học sinh Mẫu 44', '8', '', '', 'PH', '0900000044', '', '', 'HMT4', '', 'Chốt', ''],
    ]),
  ]);
  const cacLop = book('CL4', [
    sheet('1. Thông tin HS', [
      ['Họ tên', 'SDT(1) - Mã', 'SDT(2)'],
      ['Hàm', 'Điền đủ', 'Điền đủ'],
      ['Học sinh Mẫu 14', '0900000014', ''],
    ]),
  ]);
  // «3. Đang học» nằm ở file Học phí (file thật), nhóm SDT_HOC_SINH_DANG_HOC.
  const hocPhi = book('HP4', [
    sheet('3. Đang học', [
      ['Họ tên', 'SĐT(1)', 'SĐT(2)'],
      ['x', 'x', 'x'],
      ['Học sinh Mẫu 20', '900000020', ''],
    ]),
  ]);
  const hdOff = [
    'Thứ',
    'Ngày',
    'Giờ',
    'Họ và tên con',
    'Lớp ',
    'Trường ',
    'Phụ huynh',
    'SĐT ',
    'Nguồn',
    'Điểm test',
    'Người tư vấn',
    'Tình trạng',
    'Note',
    'GV trực chấm test',
    'ID test',
  ];
  const henTest = book('HT4', [
    sheet('2026 - OFF', [
      hdOff,
      [],
      [
        'T4',
        '14/1/26',
        '17h30',
        'Học sinh Mẫu 11',
        '6',
        '',
        'PH Mẫu 11',
        '0900000011',
        'Page T9',
        '8',
        'Tư vấn Mẫu',
        'Đã test',
        '',
        'Giáo viên Mẫu',
        '',
      ],
      [
        'T4',
        '14/1/26',
        '17h30',
        'Học sinh Mẫu 11',
        '6',
        '',
        'PH Mẫu 11',
        '0900000011',
        'Page T9',
        '8',
        'Tư vấn Mẫu',
        'Đã test',
        '',
        'Giáo viên Mẫu',
        '',
      ],
      [
        'T2',
        '15/3/26',
        '18h',
        'Học sinh Mẫu 13',
        '7',
        '',
        'PH Mẫu 13',
        900000013,
        'Page T9',
        '',
        '',
        'Đã test',
        '',
        '',
        '',
      ],
    ]),
    // ONL lệch cột: dữ liệu không có cột «Người tư vấn», nên Tình trạng nằm ở K, Note L, GV M.
    sheet('2026 - ONL', [
      hdOff,
      [],
      [
        'T3',
        '10/2/2026',
        '18h',
        'Học sinh Mẫu 16',
        '7',
        '',
        'PH Mẫu 16',
        '0900000016',
        'Page T9',
        '',
        'Đã test',
        'ghi chú ONL',
        'Giáo viên Mẫu',
      ],
      [
        'T3',
        '11/2/2026',
        '18h',
        'Học sinh Mẫu 14',
        '7',
        '',
        'PH Mẫu 14',
        '0900000014',
        'Page T9',
        '',
        'Đã test',
        '',
        '',
      ],
    ]),
    sheet('Quý 3- 4.2025', [
      ['Thứ', 'Ngày', 'Giờ', 'Họ và tên con', 'SĐT', 'Nguồn', 'Người tư vấn', 'Tình trạng'],
      [],
      ['T4', '15/9', '18h', 'Học sinh Mẫu 21', '0900000021', 'Page T9', 'Tư vấn Mẫu', 'Đã test'],
    ]),
  ]);
  const prep = book('PREP', []);
  let g: Record<string, (...a: unknown[]) => unknown>;
  const tab = (n: string): Record<string, unknown>[] => {
    const s = prep.getSheetByName(n);
    if (!s) return [];
    const [head, ...rows] = s.data as string[][];
    return rows.map((r) => Object.fromEntries((head ?? []).map((h, i) => [h, r[i]])));
  };

  beforeAll(() => {
    g = load({ MK: mkt, CL4: cacLop, HT4: henTest, HP4: hocPhi }, prep);
    g.taoCauHinh?.();
    const row = prep.getSheetByName('CAU_HINH_CO_SO')?.data[4] as unknown[];
    Object.assign(row, [
      'CS4',
      'HMT4-NK; HMT4',
      'Có',
      'CL4',
      'HT4',
      'HP4',
      '',
      '2026-11-17',
      1000,
      'MK',
      1,
      '2026-01-01',
      'qlmau',
    ]);
    const qd = prep.getSheetByName('QUY_DOI');
    qd?.data.push(['NHAN_VIEN', 'Nhân viên nghỉ', '*', '', '']);
    qd?.data.push(['NHAN_VIEN', 'Tư vấn Mẫu', 'tuvanmau', '', '']);
    qd?.data.push(['CO_HOI', 'Chốt', 'L8', '', '']);
    g.gomVaLamSach?.();
  });

  it('cơ hội: một SĐT một cơ hội, 9 số thêm 0, Chốt không là học sinh → L8D kèm ngày chốt, tình trạng từ dòng mới nhất', () => {
    const c = tab('05_COHOI');
    expect(c.map((x) => x.ma_cu)).toEqual(['0900000011', '0900000013', '0900000050', '0900000016']);
    expect(c[0]).toMatchObject({
      ngay_tao: '2026-01-05',
      giai_doan: 'L8',
      nhom_con: 'L8D',
      ngay_chot_don_sheet: '2026-02-20',
      nguoi_phu_trach: 'tuvanmau',
      co_so: 'CS4',
    });
  });

  it('tình trạng gốc TRỐNG → giai đoạn trống nhưng có CAN_NGUOI_XEM (không hỏng âm thầm)', () => {
    const c = tab('05_COHOI').find((x) => x.ma_cu === '0900000050');
    expect(c?.giai_doan).toBe('');
    const x = tab('CAN_NGUOI_XEM').filter(
      (r) => String(r.nguon).includes('Lead MKT T4-2026') && r.cot === 'giai_doan',
    );
    expect(x).toHaveLength(1);
    expect(String(x[0]?.van_de)).toContain('Tình trạng gốc trống');
  });

  it('QUY_DOI mẫu: «Chuyển ngang» → Marketing|Transfer|Sibling Transfer (anh chốt 14/12)', () => {
    const q = tab('QUY_DOI').find((r) => r.muc === 'NGUON' && r.gia_tri_cu === 'Chuyển ngang');
    expect(q?.gia_tri_moi).toBe('Marketing|Transfer|Sibling Transfer');
  });

  it('COT_NGUON mẫu có cột dong_du_lieu: Hẹn test và Thông tin HS từ dòng 3, MKT ngay dưới tiêu đề', () => {
    const cot = tab('COT_NGUON');
    const dl = (nhom: string) => {
      const v: unknown = cot.find((r) => r.nhom === nhom)?.dong_du_lieu;
      return typeof v === 'string' || typeof v === 'number' ? String(v) : '';
    };
    expect(dl('PHIEU_TEST')).toBe('3');
    expect(dl('SDT_HOC_SINH')).toBe('3');
    expect(dl('SDT_HOC_SINH_DANG_HOC')).toBe('3');
    expect(dl('CO_HOI_MKT')).toBe('');
  });

  it('dòng trống và dòng ghi chú (Hàm, Điền đủ, x) dưới tiêu đề không thành dòng dữ liệu', () => {
    const v = tab('TRUY_VET');
    // Hẹn test: dòng 1 tiêu đề, dòng 2 trống → dòng đầu là dòng 3.
    expect(v.filter((r) => r.tab === '2026 - OFF').map((r) => Number(r.so_dong_nguon))).toEqual([
      3, 4, 5,
    ]);
    expect(tab('CAN_NGUOI_XEM').some((r) => String(r.van_de).includes('Điền đủ'))).toBe(false);
  });

  it('SĐT mất số 0 đầu (ô số 900000013) được thêm 0', () => {
    expect(tab('06_PHIEUTEST').map((x) => x.sdt_ph)).toContain('0900000013');
  });

  it('người phụ trách «*» → quản lý cơ sở; người trống lấy từ dòng cũ hơn có tên', () => {
    const c = tab('05_COHOI');
    expect(c[1]?.nguoi_phu_trach).toBe('qlmau');
  });

  it('không lớp, học sinh, ghi danh, số dư; có tab TRUY_VET', () => {
    for (const t of ['01_PHUHUYNH', '02_HOCSINH', '03_LOP', '04_GHIDANH', '09_SODU'])
      expect(tab(t)).toHaveLength(0);
    expect(prep.getSheetByName('TRUY_VET')).not.toBeNull();
  });

  it('TRUY_VET: tổng dòng theo tab khớp dòng nguồn; lý do bỏ ghi rõ', () => {
    const v = tab('TRUY_VET');
    const dem = (t: string) => v.filter((r) => r.tab === t).length;
    expect(dem('Lead MKT T1-2026')).toBe(5);
    expect(dem('Lead MKT T2-2026')).toBe(2);
    expect(
      v.find((r) => r.tab === 'Lead MKT T2-2026' && Number(r.so_dong_nguon) === 5),
    ).toMatchObject({ ket_qua: 'BO_QUA', ly_do: 'đã là học sinh', khoa: '0900000020' });
    expect(dem('Lead MKT T3-2026')).toBe(2);
    expect(dem('2026 - OFF')).toBe(3);
    expect(dem('2026 - ONL')).toBe(2);
    expect(dem('Quý 3- 4.2025')).toBe(1);
    // Tab 2025 và tab lạ của file MKT không đọc.
    expect(dem('Lead MKT T12-2025')).toBe(0);
    expect(dem('Lead MKT Ebook 2026')).toBe(0);
    for (const t of [
      'Báo cáo Lead MKT T1-2026',
      'Chi tiết Lead MKT T1-2026',
      'Lead Workshop T3-2026',
      'Học miễn phí',
    ])
      expect(dem(t)).toBe(0);
    const maCu = tab('05_COHOI').map((c) => String(c.ma_cu));
    for (const sdt of ['0900000041', '0900000042', '0900000043', '0900000044'])
      expect(maCu).not.toContain(sdt);
    const ly = (t: string, dong: number) =>
      v.find((r) => r.tab === t && Number(r.so_dong_nguon) === dong);
    expect(ly('Lead MKT T1-2026', 5)).toMatchObject({ ket_qua: 'BO_QUA', co_so: '' });
    expect(String(ly('Lead MKT T1-2026', 5)?.ly_do)).toContain('không gán tự động');
    expect(ly('Lead MKT T1-2026', 7)?.ket_qua).toBe('BO_QUA');
    expect(String(ly('Lead MKT T1-2026', 7)?.ly_do)).toContain('đã là học sinh');
    expect(ly('Lead MKT T1-2026', 8)?.ly_do).toBe('không có SĐT hợp lệ');
    expect(String(ly('Lead MKT T3-2026', 4)?.ly_do)).toContain('trước tu_ngay');
    expect(ly('Lead MKT T3-2026', 5)).toMatchObject({
      ket_qua: 'BO_QUA',
      ly_do: 'VALID_FALSE',
      khoa: '0900000031',
    });
    expect(ly('2026 - ONL', 4)).toMatchObject({ ket_qua: 'BO_QUA', ly_do: 'đã là học sinh' });
    expect(ly('Quý 3- 4.2025', 3)?.ket_qua).toBe('BO_QUA');
  });

  it('TRUY_VET: dòng XUAT có cột kỳ vọng đúng như dòng xuất; dòng bỏ, gộp để trống', () => {
    const v = tab('TRUY_VET');
    const xuat = v.find((r) => r.tab === 'Lead MKT T2-2026' && r.ket_qua === 'XUAT_CO_HOI');
    expect(xuat).toMatchObject({
      giai_doan: 'L8',
      nhom_con: 'L8D',
      nguoi_phu_trach: 'tuvanmau',
      ngay_chot_l8d: '2026-02-20',
      nguon_source: 'Marketing',
      nguon_channel: 'Facebook Ads',
    });
    const phieu = v.find((r) => r.ket_qua === 'XUAT_PHIEU_TEST' && r.khoa === '0900000016');
    expect(phieu).toMatchObject({ ngay_test: '2026-02-10', trang_thai: 'Chờ GV chấm' });
    // Cơ hội chỉ có dòng Hẹn test: dòng phiếu mang luôn giá trị kỳ vọng của cơ hội (không có XUAT_CO_HOI riêng).
    expect(phieu).toHaveProperty('nguoi_phu_trach', 'qlmau');
    // Chưa có quy đổi CO_HOI cho «Đã test»: giai đoạn để trống (không chép chữ thô).
    expect(tab('05_COHOI').find((c) => c.ma_cu === '0900000016')?.giai_doan).toBe('');
    // Dòng MKT cũ rồi Hẹn test mới nhất cùng SĐT: MKT thành GOP_VAO, dòng Hẹn test (đại diện) mang kỳ vọng cơ hội.
    const mot = v.find(
      (r) => r.tab === '2026 - OFF' && r.ket_qua === 'XUAT_PHIEU_TEST' && r.khoa === '0900000013',
    );
    expect(mot).toMatchObject({ giai_doan: 'L4', nhom_con: 'L4A', nguoi_phu_trach: 'qlmau' });
    const gop = v.find((r) => r.ket_qua === 'GOP_VAO');
    expect(gop?.giai_doan ?? '').toBe('');
    expect(v.find((r) => r.ket_qua === 'BO_QUA')?.giai_doan ?? '').toBe('');
  });

  it('phiếu test: tab ONL lệch cột đọc đúng tình trạng, cùng em cùng ngày gộp', () => {
    const p = tab('06_PHIEUTEST');
    expect(p.map((x) => x.sdt_ph)).toEqual(['0900000011', '0900000013', '0900000016']);
    expect(p[2]).toMatchObject({
      ngay_test: '2026-02-10',
      gio_test: '18:00',
      ghi_chu: 'ghi chú ONL',
      gv_cham: 'Giáo viên Mẫu',
    });
    expect(
      tab('TRUY_VET').filter((r) => r.ket_qua === 'GOP_VAO' && r.tab === '2026 - OFF'),
    ).toHaveLength(1);
  });

  it('DOI_SOAT_PHASE1: L8D, người phụ trách, số SĐT', () => {
    const d = Object.fromEntries(
      tab('DOI_SOAT_PHASE1').map((r): [string, unknown] => [String(r.chi_so), r.gia_tri]),
    );
    expect(d).toMatchObject({
      so_sdt_khac_nhau: 4,
      so_dong_VALID_FALSE: 1,
      so_co_hoi_L8D: 1,
      'so_co_hoi_nguoi:qlmau': 3,
      so_co_hoi_dai_dien_la_dong_hen_test: 2,
      so_dong_nguon_XUAT_CO_HOI: 2,
    });
    const g2 = Object.fromEntries(
      tab('DOI_SOAT').map((r): [string, unknown] => [String(r.chi_so), r.gia_tri]),
    );
    expect(g2).toMatchObject({ so_co_hoi: 4, so_co_hoi_L8: 1, so_phieu_test: 3 });
  });
});

describe('Phase 1 CS4: tra chéo tên con giữa Hẹn test và MKT (A-1314 việc 5)', () => {
  const mktHead = [
    'Ngày',
    'Họ và tên HS',
    'Lớp',
    'Trường',
    'SĐT HS',
    'Họ và tên PH',
    'SĐT PH',
    'Nhu cầu KH',
    'Nguồn',
    'Cơ sở',
    'Người phụ trách',
    'Tình trạng',
    'Note Marketing',
    'Valid',
  ];
  const mktRow = (ngay: number, ten: string, sdt: string) => [
    'x',
    ngay,
    ten,
    '6',
    '',
    '',
    'PH',
    sdt,
    '',
    'Page T9',
    'HMT4',
    '',
    'Tiềm năng LV1',
    '',
    'TRUE',
  ];
  const mkt = book('MK', [
    sheet('Lead MKT T1-2026', [
      ['LƯU Ý'],
      [''],
      ['', ...mktHead],
      mktRow(5, 'Em Mẫu A', '900000060'), // A: MKT có tên, Hẹn test thiếu → cứu
      mktRow(6, 'Em Mẫu B cũ', '900000061'), // B: MKT hai tên khác nhau
      mktRow(9, 'Em Mẫu B mới', '900000061'),
      mktRow(7, '', '900000063'), // D: MKT thiếu tên, Hẹn test có tên
    ]),
  ]);
  const hdHen = [
    'Thứ',
    'Ngày',
    'Giờ',
    'Họ và tên con',
    'Lớp ',
    'Trường ',
    'Phụ huynh',
    'SĐT ',
    'Nguồn',
    'Điểm test',
    'Người tư vấn',
    'Tình trạng',
    'Note',
  ];
  const henRow = (
    ten: string,
    sdt: string,
    ngay = '20/1/26',
    lop = '6',
    diem = '',
    tinhTrang = 'Đã test',
  ) => ['T4', ngay, '17h', ten, lop, '', 'PH', sdt, 'Page T9', diem, '', tinhTrang, ''];
  const henTest = book('HT4', [
    sheet('2026 - OFF', [
      hdHen,
      [],
      henRow('', '0900000060'), // A
      henRow('', '0900000061'), // B
      henRow('', '0900000062'), // C: cả hai file đều thiếu tên
      henRow('Em Mẫu D', '0900000063'), // D
      henRow('Em Mẫu E', '0900000064', '20/1/26', ''), // E: phiếu thiếu khối
      henRow('Em Mẫu F', '0900000065', '20/1/26', '6', '8', ''), // F: tình trạng trống, có điểm
      henRow('Em Mẫu G', '0900000066', '20/1/26', '6', '', ''), // G: tình trạng trống, không điểm
    ]),
  ]);
  const prep = book('PREP', []);
  let g: Record<string, (...a: unknown[]) => unknown>;
  const tab = (n: string): Record<string, unknown>[] => {
    const s = prep.getSheetByName(n);
    if (!s) return [];
    const [head, ...rows] = s.data as string[][];
    return rows.map((r) => Object.fromEntries((head ?? []).map((h, i) => [h, r[i]])));
  };
  beforeAll(() => {
    g = load({ MK: mkt, HT4: henTest }, prep);
    g.taoCauHinh?.();
    Object.assign(prep.getSheetByName('CAU_HINH_CO_SO')?.data[4] as unknown[], [
      'CS4',
      'HMT4',
      'Có',
      '',
      'HT4',
      '',
      '',
      '2026-11-17',
      1000,
      'MK',
      1,
      '2026-01-01',
      'qlmau',
    ]);
    const qd = prep.getSheetByName('QUY_DOI');
    qd?.data.push(['NHAN_VIEN', 'x', '*', '', '']);
    qd?.data.push(['CO_HOI', 'Tiềm năng LV1', 'L4|L4A', '', '']);
    g.gomVaLamSach?.();
  });

  it('cứu được tên: Hẹn test thiếu tên lấy tên MKT cùng SĐT', () => {
    const p = tab('06_PHIEUTEST').find((x) => x.sdt_ph === '0900000060');
    expect(p?.ho_ten_hs).toBe('Em Mẫu A');
  });

  it('MKT có nhiều tên khác nhau: lấy dòng mới nhất và ghi CAN_NGUOI_XEM mức Lưu ý', () => {
    const p = tab('06_PHIEUTEST').find((x) => x.sdt_ph === '0900000061');
    expect(p?.ho_ten_hs).toBe('Em Mẫu B mới');
    const x = tab('CAN_NGUOI_XEM').filter(
      (r) => r.cot === 'ho_ten_hs' && String(r.van_de).includes('2 tên khác nhau'),
    );
    expect(x).toHaveLength(1);
    expect(x[0]?.muc).toBe('Lưu ý');
  });

  it('cả hai file đều thiếu tên: không xuất phiếu, TRUY_VET ghi lý do; cơ hội vẫn xuất kèm Lưu ý', () => {
    expect(tab('06_PHIEUTEST').some((x) => x.sdt_ph === '0900000062')).toBe(false);
    const v = tab('TRUY_VET').find((r) => r.khoa === '0900000062');
    expect(String(v?.ly_do)).toContain('thiếu tên con ở Hẹn test và MKT');
    expect(['BO_QUA', 'GOP_VAO']).toContain(v?.ket_qua);
    expect(tab('05_COHOI').some((c) => c.ma_cu === '0900000062')).toBe(true);
    expect(
      tab('CAN_NGUOI_XEM').some((r) => String(r.van_de).includes('Không có tên học sinh')),
    ).toBe(true);
  });

  it('phiếu thiếu khối: vẫn xuất phiếu và ghi CAN_NGUOI_XEM mức Sửa (nạp sẽ lỗi HMT_NAP_KHOI_SAI)', () => {
    const p = tab('06_PHIEUTEST').find((x) => x.sdt_ph === '0900000064');
    expect(p?.khoi).toBe('');
    const x = tab('CAN_NGUOI_XEM').filter(
      (r) => r.cot === 'khoi' && String(r.van_de).includes('HMT_NAP_KHOI_SAI'),
    );
    expect(x).toHaveLength(1);
    expect(x[0]?.muc).toBe('Sửa');
    // Phiếu có khối (lớp «6») không bị báo.
    expect(tab('06_PHIEUTEST').find((y) => y.sdt_ph === '0900000063')?.khoi).toBe('6');
  });

  it('R6: tình trạng phiếu trống → có điểm «Hoàn thành», không điểm «Nháp», cả hai ghi CAN_NGUOI_XEM mức Sửa', () => {
    const p = tab('06_PHIEUTEST');
    expect(p.find((x) => x.sdt_ph === '0900000065')?.trang_thai_phieu).toBe('Hoàn thành');
    expect(p.find((x) => x.sdt_ph === '0900000066')?.trang_thai_phieu).toBe('Nháp');
    const x = tab('CAN_NGUOI_XEM').filter(
      (r) => r.cot === 'trang_thai_phieu' && String(r.van_de).includes('trống'),
    );
    expect(x).toHaveLength(2);
    expect(x.every((r) => r.muc === 'Sửa')).toBe(true);
    // Phiếu có tình trạng («Đã test») không bị báo.
    expect(p.find((y) => y.sdt_ph === '0900000063')?.trang_thai_phieu).not.toBe('');
  });

  it('chiều ngược: MKT thiếu tên, Hẹn test có tên → cơ hội có tên em', () => {
    const c = tab('05_COHOI').find((x) => x.ma_cu === '0900000063');
    expect(String(c?.danh_sach_em)).toContain('Em Mẫu D');
  });
});

describe('Phase 1 CS4: chế độ nạp bổ sung (11.5) và nguồn trống mặc định «*»', () => {
  const head = [
    'Ngày',
    'Họ và tên HS',
    'Lớp',
    'Trường',
    'SĐT HS',
    'Họ và tên PH',
    'SĐT PH',
    'Nhu cầu KH',
    'Nguồn',
    'Cơ sở',
    'Người phụ trách',
    'Tình trạng',
    'Note Marketing',
    'Valid',
  ];
  // Bốn khách: Chốt (nguồn có), thường (nguồn có), thường thiếu nguồn, Chốt thiếu nguồn.
  const dong = (ngay: number, ten: string, sdt: string, nguon: string, tt: string) => [
    'x',
    ngay,
    ten,
    '7',
    '',
    '',
    'PH ' + ten,
    sdt,
    '',
    nguon,
    'HMT4',
    'Tư vấn Mẫu',
    tt,
    '',
    'TRUE',
  ];
  const mk = () =>
    book('MK', [
      sheet('Lead MKT T1-2026', [
        ['LƯU Ý'],
        [''],
        ['', ...head],
        dong(5, 'Học sinh Mẫu 71', '0900000071', 'Page T9', 'Chốt'),
        dong(6, 'Học sinh Mẫu 72', '0900000072', 'Page T9', 'Tiềm năng LV1'),
        dong(7, 'Học sinh Mẫu 73', '0900000073', '', 'Tiềm năng LV1'),
        dong(8, 'Học sinh Mẫu 74', '0900000074', '', 'Chốt'),
      ]),
    ]);
  const trong = () => ({
    cl: book('CL4', [
      sheet('1. Thông tin HS', [
        ['Họ tên', 'SDT(1) - Mã', 'SDT(2)'],
        ['Hàm', 'Điền đủ', 'Điền đủ'],
      ]),
    ]),
    hp: book('HP4', [
      sheet('3. Đang học', [
        ['Họ tên', 'SĐT(1)', 'SĐT(2)'],
        ['x', 'x', 'x'],
      ]),
    ]),
    ht: book('HT4', [
      sheet('2026 - OFF', [
        [
          'Thứ',
          'Ngày',
          'Giờ',
          'Họ và tên con',
          'Lớp ',
          'Trường ',
          'Phụ huynh',
          'SĐT ',
          'Nguồn',
          'Điểm test',
          'Người tư vấn',
          'Tình trạng',
          'Note',
          'GV trực chấm test',
          'ID test',
        ],
        [],
        [
          'T2',
          '09/01/2026',
          '18h',
          'Học sinh Mẫu 71',
          '7',
          '',
          'PH',
          '0900000071',
          'Page T9',
          '5',
          'Tư vấn Mẫu',
          'Đã test',
          '',
          '',
          '',
        ],
      ]),
    ]),
  });
  function chay(boSung: string, macDinh: boolean) {
    const f = trong();
    const prep = book('PREP', []);
    const g = load({ MK: mk(), CL4: f.cl, HT4: f.ht, HP4: f.hp }, prep);
    g.taoCauHinh?.();
    const row = prep.getSheetByName('CAU_HINH_CO_SO')?.data[4] as unknown[];
    Object.assign(row, [
      'CS4',
      'HMT4-NK; HMT4',
      'Có',
      'CL4',
      'HT4',
      'HP4',
      '',
      '2026-11-17',
      1000,
      'MK',
      1,
      '2026-01-01',
      'qlmau',
      boSung,
    ]);
    const qd = prep.getSheetByName('QUY_DOI');
    qd?.data.push(['NHAN_VIEN', 'Tư vấn Mẫu', 'tuvanmau', '', '']);
    qd?.data.push(['CO_HOI', 'Chốt', 'L8', '', '']);
    qd?.data.push(['CO_HOI', 'Tiềm năng LV1', 'L2', '', '']);
    if (macDinh) qd?.data.push(['NGUON', '*', 'Telemarketing|Cold Call|Buy', '', '']);
    g.gomVaLamSach?.();
    return (n: string): Record<string, unknown>[] => {
      const s = prep.getSheetByName(n);
      if (!s) return [];
      const [h, ...rows] = s.data as string[][];
      return rows.map((r) => Object.fromEntries((h ?? []).map((x, i) => [x, r[i]])));
    };
  }

  it('bổ sung = Có: chỉ xuất khách chốt và khách thiếu nguồn; Chốt vẫn L8D kèm ngày chốt', () => {
    const tab = chay('Có', true);
    const c = tab('05_COHOI');
    expect(c.map((x) => x.ma_cu)).toEqual(['0900000071', '0900000073', '0900000074']);
    expect(c[0]).toMatchObject({
      giai_doan: 'L8',
      nhom_con: 'L8D',
      ngay_chot_don_sheet: '2026-01-05',
    });
  });

  it('bổ sung: khách thường đã có nguồn bị bỏ, TRUY_VET ghi lý do; tổng dòng nguồn vẫn khớp', () => {
    const v = chay('Có', true)('TRUY_VET');
    expect(v.find((r) => r.khoa === '0900000072' && r.tab === 'Lead MKT T1-2026')).toMatchObject({
      ket_qua: 'BO_QUA',
    });
    expect(
      String(v.find((r) => r.khoa === '0900000072' && r.tab === 'Lead MKT T1-2026')?.ly_do),
    ).toContain('ngoài nạp bổ sung');
    expect(v.filter((r) => r.tab === 'Lead MKT T1-2026')).toHaveLength(4);
  });

  it('bổ sung: không xuất phiếu test, dòng Hẹn test ghi TRUY_VET «không nạp phiếu test»', () => {
    const tab = chay('Có', true);
    expect(tab('06_PHIEUTEST')).toHaveLength(0);
    const ht = tab('TRUY_VET').filter((r) => r.tab === '2026 - OFF');
    expect(ht).toHaveLength(1);
    expect(ht[0]).toMatchObject({ ket_qua: 'BO_QUA' });
    expect(String(ht[0]?.ly_do)).toContain('không nạp phiếu test');
  });

  it('khoá «*» ở NGUON: nguồn trống lấy giá trị mặc định (chỉ 5 dòng thiếu nguồn trong chế độ bổ sung)', () => {
    const c = chay('Có', true)('05_COHOI');
    const thieu = c.find((x) => x.ma_cu === '0900000073');
    expect(thieu).toMatchObject({ nguon_goc: 'Telemarketing', nguon: 'Cold Call', medium: 'Buy' });
    expect(c.find((x) => x.ma_cu === '0900000071')).toMatchObject({ nguon_goc: 'Marketing' });
  });

  it('không có khoá «*»: nguồn trống giữ trống như cũ (nạp sẽ báo thiếu nguồn)', () => {
    const c = chay('Có', false)('05_COHOI');
    expect(c.find((x) => x.ma_cu === '0900000073')).toMatchObject({
      nguon_goc: '',
      nguon: '',
      medium: '',
    });
  });

  it('bổ sung trống (mặc định): Phase 1 như cũ, xuất cả bốn khách và phiếu test', () => {
    const tab = chay('', false);
    expect(tab('05_COHOI').map((x) => x.ma_cu)).toEqual([
      '0900000071',
      '0900000072',
      '0900000073',
      '0900000074',
    ]);
    expect(tab('06_PHIEUTEST')).toHaveLength(1);
  });
});
