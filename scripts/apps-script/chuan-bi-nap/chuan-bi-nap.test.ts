// Kiểm Apps Script chuẩn bị nạp (KHO 3.7) bằng bảng tính giả trong vm. Dữ liệu giả: tên «Mẫu», SĐT 0900xxxxxx.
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

describe('làm sạch từng ô', () => {
  let g: Record<string, (...a: unknown[]) => { v: unknown; loi: string }>;
  beforeAll(() => {
    g = load({}, book('A', [])) as typeof g;
  });
  it('SĐT: mất số 0, +84, sai độ dài', () => {
    expect(g.sdt_?.('900000001')).toEqual({ v: '0900000001', loi: '' });
    expect(g.sdt_?.('+84 900 000 002')).toEqual({ v: '0900000002', loi: '' });
    expect(g.sdt_?.('12345').loi).not.toBe('');
  });
  it('ngày: nhiều dạng về yyyy-mm-dd, ngày không có thật bị báo', () => {
    expect(g.ngay_?.('5/9/2026').v).toBe('2026-09-05');
    expect(g.ngay_?.(new Date(2026, 10, 17)).v).toBe('2026-11-17');
    expect(g.ngay_?.('12/7', 2026).v).toBe('2026-07-12');
    expect(g.ngay_?.('31/02/2026').loi).not.toBe('');
    expect(g.ngay_?.('CN - 12/7').loi).not.toBe('');
  });
  it('tiền: nghìn đồng → đồng, bỏ dấu ngăn nghìn', () => {
    expect(g.tien_?.('1.234', 1000).v).toBe(1234000);
    expect(g.tien_?.(4720, 1000).v).toBe(4720000);
    expect(g.tien_?.('==', 1000).v).toBe(0);
    expect(g.tien_?.('-660', 1000).v).toBe(-660000);
  });
  it('lịch học về dạng hệ thống đọc', () => {
    expect(g.lich_?.('T7 (14h30-17h); thứ 5 (19h-21h00)').v).toBe(
      'Thứ 7 (14h30-17h00); Thứ 5 (19h00-21h00)',
    );
    expect(g.lich_?.('Chủ nhật (8h-10h)').v).toBe('CN (08h00-10h00)');
    expect(g.lich_?.('T7 14:30').loi).not.toBe('');
  });
  it('giờ test, điểm', () => {
    expect(g.gioTest_?.('17h30').v).toBe('17:30');
    expect(g.gioTest_?.('16h -16h30').v).toBe('16:00');
    expect(g.diem_?.('7,5đ').v).toBe(7.5);
    expect(g.diem_?.(new Date(2026, 4, 4)).v).toBe(4.5);
    expect(g.diem_?.('11').loi).not.toBe('');
  });
  it('phường cũ chỉ đổi khi nhập trọn', () => {
    const qd = {
      PHUONG: {
        'phuong a': { cu: 'Phường A', moi: 'Phường Mới', nhapTron: true },
        'phuong b': { cu: 'Phường B', moi: 'X', nhapTron: false },
      },
    };
    expect(g.phuong_?.(qd, '12 Đường Mẫu, Phường A').v).toBe('12 Đường Mẫu, Phường Mới');
    const b = g.phuong_?.(qd, '3 Đường Mẫu, Phường B');
    expect(b?.v).toBe('3 Đường Mẫu, Phường B');
    expect(b?.loi).not.toBe('');
  });
  it('cơ sở theo mã hoặc tên gọi', () => {
    const cs = [{ ma: 'CS5', tenGoi: ['HMT5-MĐ'] }];
    expect(g.coSo_?.('hmt5-mđ', cs).v).toBe('CS5');
    expect(g.coSo_?.('cs5 ', cs).v).toBe('CS5');
    expect(g.coSo_?.('HMT9', cs).loi).not.toBe('');
  });
});

describe('gom và làm sạch cả bộ (một cơ sở giả)', () => {
  const nguoiDung = book('ND', [
    sheet('CONFIG_USER', [
      [
        'username',
        'ho_ten',
        'ma_nv',
        'ROLE',
        'co_so_truy_cap',
        'trang_thai',
        'email_dang_nhap',
        'quan_ly',
      ],
      ['gvmau', 'Giáo viên Mẫu', '2001-Giáo viên Mẫu', 'Giáo viên', 'CS5', 'Đang làm', '', 'qlmau'],
      ['qlmau', 'Quản lý Mẫu', '9002', 'BRANCH_MANAGER', 'CS5', 'Đang làm', '', ''],
      ['adminmau', 'Admin Mẫu', '9000', 'ADMIN', 'ALL', 'Đang làm', '', ''],
      ['tvmau', 'Tư vấn Mẫu', '9001', 'SALES', 'CS5,CS4', 'Đang làm', '', 'qlmau'],
    ]),
  ]);
  const cacLop = book('CL', [
    sheet('LỊCH LỚP', [
      [
        'Loại',
        'Môn',
        'Lớp',
        'Lịch học',
        'Thời lượng',
        'Giáo viên',
        'Ngày KG',
        'Sĩ số tối đa',
        'Tình Trạng',
        'Phân loại',
        'Trình độ',
        'Số buổi',
        'Năm học',
      ],
      [
        'LỚP CHUNG',
        'TOÁN',
        '4M1',
        'T7 (14h30-17h)',
        2.5,
        '2001-Giáo viên Mẫu',
        new Date(2026, 6, 18),
        12,
        'Mở',
        'Cơ bản',
        'A',
        20,
        '2627',
      ],
      [
        '',
        '',
        '8M1',
        'Thứ 5 (19h-21h)',
        2,
        '2001-Giáo viên Mẫu',
        '06/08/2026',
        12,
        'Mở',
        'CB',
        'B',
        20,
        '2627',
      ],
      ['', '', '', 'Thứ 7 (18h30-20h30)', '', '', '', '', '', '', '', '', ''],
      [
        '',
        '',
        '5M9',
        'Thứ 2 (17h-18h30)',
        1.5,
        '',
        '01/03/2026',
        12,
        'Đóng',
        'CB',
        'A',
        '',
        '2526',
      ],
    ]),
    sheet('1. Thông tin HS', [
      [
        'SDT(1)',
        'SDT(2)',
        'PH (01)',
        'Địa chỉ',
        'Mã HS chốt (02)',
        'Họ và tên HS',
        'Sinh nhật',
        'Giới tính',
        'Khối',
        'Mã lớp',
        'Môn học',
        'Tình trạng',
        'Chi tiết',
        'Thời lượng/buổi (h)',
        'Dự kiến học được (h)',
        'Đã học được (h)',
        'Còn lại',
      ],
      [
        900000001,
        '',
        'Phụ huynh Mẫu 01',
        'Phường A',
        'M-Hoc Sinh Mau 01-0001',
        'Học sinh Mẫu 01',
        '10/05/2016',
        'Nam',
        4,
        '4M1',
        'TOÁN',
        'Đang học',
        '18/07/2026',
        2.5,
        60,
        37.5,
        22.5,
      ],
      [
        '0900000001',
        '',
        'Phụ huynh Mẫu 01',
        '',
        'M-Hoc Sinh Mau 01-0001',
        'Học sinh Mẫu 01',
        '10/05/2016',
        'Nam',
        4,
        '8M1',
        'TOÁN',
        'Đang học',
        '01/09/2026',
        2,
        40,
        10,
        30,
      ],
      [
        '0900000001',
        '',
        'Phụ huynh Mẫu 01',
        '',
        'M-Hoc Sinh Mau 02',
        'Học sinh Mẫu 02',
        '2016',
        'Nữ',
        4,
        '4M1',
        'TOÁN',
        'Chưa học',
        'chờ',
        2.5,
        50,
        30,
        21,
      ],
      [
        '0900000003',
        '',
        '',
        '',
        '',
        'Học sinh Mẫu 04',
        '03/03/2013',
        'Nam',
        8,
        '5M9',
        'TOÁN',
        'Đang học',
        '',
        1.5,
        10,
        4,
        6,
      ],
    ]),
  ]);
  const hocPhi = book('HP', [
    sheet('Thông tin HS', [
      ['SDT', 'Họ và tên HS', 'Còn phải TT', 'Học Phí còn dư'],
      ['0900000001', 'Học sinh Mẫu 01', 1500, 2000],
      ['0900000001', 'Học sinh Mẫu 02', -660, 300],
      ['0900000009', 'Học sinh Lạ', 100, ''],
    ]),
  ]);
  const henTest = book('HT', [
    sheet('Lead MKT T9-2026', [
      ['LEAD'],
      [''],
      [
        'Ngày',
        'Họ và tên PH',
        'SĐT PH',
        'Họ và tên HS',
        'Lớp',
        'Nguồn',
        'Cơ sở',
        'Người phụ trách',
        'Tình trạng',
        'Note TVTS',
        'Ghi chú',
      ],
      [
        12,
        'Phụ huynh Mẫu 05',
        '900000005',
        'Học sinh Mẫu 05',
        '6',
        'Page T9',
        'HMT5-MĐ',
        'Tư vấn Mẫu',
        'Tiềm năng LV1',
        'gọi lại',
        'mẫu',
      ],
      [
        13,
        'Phụ huynh Mẫu 05',
        '0900000005',
        'Học sinh Mẫu 06',
        '6',
        'Page T9',
        'HMT5-MĐ',
        'Tư vấn Mẫu',
        'Tiềm năng LV1',
        '',
        '',
      ],
      [
        14,
        'Phụ huynh Mẫu 01',
        '0900000001',
        'Học sinh Mẫu 01',
        '4',
        'Kênh lạ',
        'HMT5-MĐ',
        'Tư vấn Mẫu',
        'Tiềm năng LV1',
        '',
        '',
      ],
    ]),
    sheet('HMT5 Hẹn test T9-12.26', [
      [
        'Ngày',
        'Giờ',
        'SĐT',
        'Họ và tên con',
        'Lớp',
        'Môn',
        'Điểm test đầu vào',
        'Tình trạng',
        'GV Chấm',
      ],
      [
        '14/09',
        '17h30',
        '0900000001',
        'Học sinh Mẫu 01',
        '4',
        '',
        '7,5đ',
        'Đã test',
        'Giáo viên Mẫu',
      ],
      ['', '', '0900000005', 'Học sinh Mẫu 05', '6', '', '', 'Đã test', ''],
      ['15/09', '18h', '0900000007', 'Học sinh Mẫu 07', '7', '', '', 'Hủy test', ''],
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
    g = load({ ND: nguoiDung, CL: cacLop, HP: hocPhi, HT: henTest }, prep);
    g.taoCauHinh?.();
    // Bộ này dùng file nguồn kiểu cũ (dữ liệu ngay dưới tiêu đề): bỏ cột dong_du_lieu như tab COT_NGUON bản cũ → mặc định dòng ngay dưới tiêu đề.
    (prep.getSheetByName('COT_NGUON')?.data ?? []).forEach((r) => r.splice(10));
    const cs = prep.getSheetByName('CAU_HINH_CO_SO');
    const row = cs?.data[5] as unknown[];
    Object.assign(row, ['CS5', 'HMT5-MĐ; HMT5', 'Có', 'CL', 'HT', 'HP', 'ND', '2026-11-17', 1000]);
    const qd = prep.getSheetByName('QUY_DOI');
    qd?.data.push(['NHAN_VIEN', 'Giáo viên Mẫu', 'gvmau', '', '']);
    g.gomVaLamSach?.();
  });

  it('người dùng: bỏ Admin, vai trò tên → mã, mã nhân viên phần trước gạch', () => {
    const u = tab('00_NGUOIDUNG');
    expect(u.map((x) => x.username)).toEqual(['gvmau', 'qlmau', 'tvmau']);
    expect(u[0]).toMatchObject({ vai_tro: 'TEACHER', ma_nv: '2001' });
  });

  it('lớp: nối lịch hai dòng, phân loại chữ → mã, khối từ mã lớp; «Đóng» (ngừng tuyển, Q-127) xuất Đang chạy', () => {
    const l = tab('03_LOP');
    expect(l.map((x) => x.ma_lop_cu)).toEqual(['4M1', '8M1', '5M9']);
    expect(l[0]).toMatchObject({
      lich_hoc: 'Thứ 7 (14h30-17h00)',
      phan_loai: 'CB',
      khoi: '4',
      mon: 'Toán',
      ngay_khai_giang: '2026-07-18',
      ma_gv: '2001',
    });
    expect(l[1]?.lich_hoc).toBe('Thứ 5 (19h00-21h00); Thứ 7 (18h30-20h30)');
    expect(l[2]?.tinh_trang).toBe('Đang chạy');
  });

  it('phụ huynh gộp theo SĐT, phụ huynh trống tên thành «PH của …»', () => {
    const p = tab('01_PHUHUYNH');
    expect(p.map((x) => x.sdt)).toEqual(['0900000001', '0900000003']);
    expect(p[1]?.ho_ten).toBe('PH của Học sinh Mẫu 04');
  });

  it('học sinh: một em học hai lớp là một hồ sơ; mã thiếu số đuôi → SĐT|tên|ngày sinh', () => {
    const h = tab('02_HOCSINH');
    expect(h).toHaveLength(3);
    expect(h[1]?.ma_cu).toBe('0900000001|hoc sinh mau 02|2016');
  });

  it('ghi danh: quy đổi tình trạng, học phí còn dư gán khi chỉ một ghi danh còn giờ, nhiều thì để trống', () => {
    const gd = tab('04_GHIDANH');
    expect(gd).toHaveLength(4);
    const em01 = gd.filter((x) => x.hoc_sinh_ma_cu === 'M-Hoc Sinh Mau 01-0001');
    expect(em01.map((x) => x.hoc_phi_con_du_dong)).toEqual(['', '']);
    expect(gd[2]).toMatchObject({
      tinh_trang_moi: 'Đã xếp lớp',
      hoc_phi_con_du_dong: 300000,
      ngay_vao_lop: '',
    });
  });

  it('số dư: nghìn đồng → đồng; âm là tiền thu thừa', () => {
    const s = tab('09_SODU');
    expect(s).toEqual([
      expect.objectContaining({
        hoc_sinh_ma_cu: 'M-Hoc Sinh Mau 01-0001',
        cong_no_phai_thu_dong: 1500000,
        tien_thu_thua_dong: 0,
      }),
      expect.objectContaining({ cong_no_phai_thu_dong: 0, tien_thu_thua_dong: 660000 }),
    ]);
  });

  it('cơ hội: một SĐT một cơ hội, gộp em, ngày lấy tháng năm từ tên tab', () => {
    const c = tab('05_COHOI');
    expect(c.map((x) => x.ma_cu)).toEqual(['0900000005', '0900000001']);
    expect(c[0]).toMatchObject({
      danh_sach_em: 'Học sinh Mẫu 05; Học sinh Mẫu 06',
      ngay_tao: '2026-09-13',
      giai_doan: 'L4',
      nhom_con: 'L4A',
      nguon: 'Facebook Ads',
      co_so: 'CS5',
      nguoi_phu_trach: 'tuvanmau',
    });
  });

  it('phiếu test: điền tiếp ngày giờ, Hoàn thành không điểm → Chờ GV chấm, Huỷ có lý do', () => {
    const p = tab('06_PHIEUTEST');
    expect(p[0]).toMatchObject({
      ngay_test: '2026-09-14',
      gio_test: '17:30',
      diem: 7.5,
      trang_thai_phieu: 'Hoàn thành',
      gv_cham: 'gvmau',
    });
    expect(p[1]).toMatchObject({
      ngay_test: '2026-09-14',
      gio_test: '17:30',
      trang_thai_phieu: 'Chờ GV chấm',
    });
    expect(p[2]).toMatchObject({ trang_thai_phieu: 'Huỷ', ly_do_huy: 'L5M', gio_test: '18:00' });
  });

  it('cần người xem: ghi đủ chỗ hệ thống sẽ báo lỗi', () => {
    const x = tab('CAN_NGUOI_XEM');
    const vanDe = x.map((r) => String(r.van_de));
    expect(vanDe.some((v) => v.includes('chia học phí còn dư'))).toBe(true);
    expect(vanDe.some((v) => v.includes('Không thấy học sinh cùng SĐT'))).toBe(true);
    expect(vanDe.some((v) => v.includes('Chưa có quy đổi mục NGUON'))).toBe(true);
    expect(vanDe.some((v) => v.includes('Không nạp Admin'))).toBe(true);
    expect(vanDe.some((v) => v.includes('Đang học cần ngày vào lớp'))).toBe(true);
    expect(vanDe.some((v) => v.includes('Giờ còn lại khác'))).toBe(true);
  });

  it('DOI_SOAT: lớp «Đóng» trên Sheet (ngừng tuyển, Q-127) vẫn tính lớp và ghi danh Đang học', () => {
    const d: Record<string, unknown> = Object.fromEntries(
      tab('DOI_SOAT').map((r): [string, unknown] => [String(r.chi_so), r.gia_tri]),
    );
    expect(d).toMatchObject({
      so_phu_huynh: 2,
      so_hoc_sinh: 3,
      so_lop: 3,
      so_ghi_danh_dang_hoc: 3,
      tong_gio_con_lai: 79.5,
      tong_cong_no_dong: 1500000,
      tong_thu_thua_dong: 660000,
      so_co_hoi: 2,
      so_co_hoi_L4: 2,
      so_phieu_test: 2,
    });
  });
});

// 16.4-B: tab «Bảo lưu», «Dừng học» (cùng khuôn tab 1) điền ngày vào khuôn Ghi danh. Dữ liệu giả.
describe('16.4-B tab Bảo lưu, Dừng học → khuôn Ghi danh', () => {
  type Row = Record<string, unknown>;
  type Kq = { tab: Record<string, Row[]>; xem: unknown[][] };
  let g: Record<string, (...a: unknown[]) => unknown>;
  beforeAll(() => {
    g = load({}, book('A', []));
  });
  const qd = {
    HOC_SINH: {
      'dang hoc': { moi: 'Đang học' },
      'bao luu': { moi: 'Bảo lưu' },
      nghi: { moi: 'Dừng' },
    },
  };
  const hs = (ma: string, lop: string, tt: string, i: number): Row => ({
    _tab: '1. Thông tin HS',
    _dong: i,
    ma_hs: ma,
    ten_hs: 'Mẫu ' + ma,
    sdt1: '090000000' + i,
    ma_lop: lop,
    tinh_trang: tt,
    du_kien: 10,
    da_hoc: 4,
    con_lai: 6,
    thoi_luong: 2,
    ngay_vao_lop: '01/09/2026',
  });
  const phu = (tab: string, ma: string, lop: string, chiTiet: unknown, i: number): Row => ({
    _tab: tab,
    _dong: i,
    ma_hs: ma,
    ma_lop: lop,
    chi_tiet: chiTiet,
  });
  function chay(bl: Row[], dh: Row[]) {
    const nguon = {
      CS9: {
        HOC_SINH: [
          hs('HS1', 'L1', 'Bảo lưu', 1),
          hs('HS2', 'L1', 'Nghỉ', 2),
          hs('HS3', 'L1', 'Bảo lưu', 3),
          hs('HS4', 'L1', 'Nghỉ', 4),
        ],
        BAO_LUU: bl,
        DUNG_HOC: dh,
      },
    };
    const kq = g.gomTatCa_?.([{ ma: 'CS9', phase: 2 }], nguon, qd) as Kq;
    const gd = (ma: string) => kq.tab['04_GHIDANH']?.find((r) => r.ho_ten_hs === 'Mẫu ' + ma);
    const xem = kq.xem.map((r) => r.join('|'));
    return { gd, xem };
  }
  it('Bảo lưu: «Chi tiết» có hai ngày → từ ngày đầu đến ngày cuối; Dừng học: ngày cuối là ngày dừng', () => {
    const { gd } = chay(
      [phu('Bảo lưu', 'HS1', 'L1', 'BL từ 05/10/2026 đến 30/11/2026, PH xin', 1)],
      [phu('Dừng học', 'HS2', 'L1', 'Báo 01/12/2026, nghỉ từ 03/12/2026', 1)],
    );
    expect(gd('HS1')?.bao_luu_tu).toBe('2026-10-05');
    expect(gd('HS1')?.bao_luu_den).toBe('2026-11-30');
    expect(gd('HS2')?.ngay_dung).toBe('2026-12-03');
    expect(gd('HS2')?.ly_do_dung).toBe('');
  });
  it('Bị chặn: một ngày ở Bảo lưu, Dừng không có ngày, dòng không thấy ở tab 1 → để trống, ghi Cần người xem', () => {
    const { gd, xem } = chay(
      [phu('Bảo lưu', 'HS3', 'L1', 'Bảo lưu 05/10/2026', 1), phu('Bảo lưu', 'HS9', 'L1', '', 2)],
      [phu('Dừng học', 'HS4', 'L1', 'chuyển trường', 1)],
    );
    expect(gd('HS3')?.bao_luu_tu).toBe('');
    expect(gd('HS3')?.bao_luu_den).toBe('');
    expect(gd('HS4')?.ngay_dung).toBe('');
    expect(xem.some((x) => x.includes('bao_luu_den') && x.includes('không đủ hai ngày'))).toBe(
      true,
    );
    expect(xem.some((x) => x.includes('ngay_dung') && x.includes('Dừng học cần ngày dừng'))).toBe(
      true,
    );
    expect(xem.some((x) => x.includes('không thấy ở tab 1'))).toBe(true);
  });
  it('ngày trong chữ: bỏ ngày không có thật, nhận ô kiểu ngày', () => {
    expect(g.ngayTrongChu_?.('31/02/2026 rồi 02/03/2026')).toEqual(['2026-03-02']);
    expect(g.ngayTrongChu_?.(new Date(2026, 11, 3))).toEqual(['2026-12-03']);
    expect(g.ngayTrongChu_?.('')).toEqual([]);
  });
});
