// Kiểm bảng «Hẹn test» (HenTest.gs, Q-213 anh chốt 28/12/2026) không cần trình duyệt: hàm thuần và các hàm bảng gọi (htHen, htKetQua)
// chạy với SpreadsheetApp giả trong vm, cùng LeadMkt.gs. Phần giao diện (bấm nút trong bảng) Chat thử bằng Playwright ngoài repo.
// Dữ liệu giả, không id file hay khoá.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { runInNewContext } from 'node:vm';
import { beforeEach, describe, expect, it } from 'vitest';

type Row = Record<string, unknown>;
type Tai = { lead: Row | null; loi: string; ds: Row[]; homNay: string };
type HenInput = Record<string, string | number>;
type Ctx = {
  HT: { COT: string[]; NAP: Record<string, string> };
  htNamSinh_: (khoi: unknown, ngay: string) => number | '';
  htMaTiep_: (thang: string, daCo: unknown[]) => string;
  htDiem_: (v: unknown) => number | '';
  htKiemNgayGio_: (ngay: string, gio: string) => void;
  htTrangThaiPhieu_: (tt: string, diem?: unknown) => string;
  htSdt_: (v: unknown) => string;
  htBac_: (g: unknown) => number;
  htMa_: (t: unknown) => string;
  htHen: (d: HenInput) => Tai;
  htKetQua: (ma: string, loai: string, gt: unknown) => Tai;
  htTai: () => Tai;
};

const SRC =
  readFileSync(join(__dirname, 'LeadMkt.gs'), 'utf8') +
  '\n' +
  readFileSync(join(__dirname, 'HenTest.gs'), 'utf8');

/** Sheet giả: ô theo «dòng:cột». Chỉ đủ hàm HenTest.gs, LeadMkt.gs dùng. */
class FakeSheet {
  c = new Map<string, unknown>();
  active = 0;
  readonly name: string;
  readonly parent: FakeSpreadsheet;
  rows: number;
  cols: number;
  constructor(name: string, parent: FakeSpreadsheet, rows = 60, cols = 29) {
    this.name = name;
    this.parent = parent;
    this.rows = rows;
    this.cols = cols;
  }
  getName = () => this.name;
  getParent = () => this.parent;
  getMaxRows = () => this.rows;
  getMaxColumns = () => this.cols;
  setFrozenRows = () => undefined;
  setColumnWidth = () => undefined;
  setConditionalFormatRules = () => undefined;
  insertColumnsAfter = (_a: number, n: number) => void (this.cols += n);
  deleteColumns = (_a: number, n: number) => void (this.cols -= n);
  insertRowsAfter = (_a: number, n: number) => void (this.rows += n);
  protect = () => {
    const p = { setDescription: () => p, setWarningOnly: () => p };
    return p;
  };
  getLastRow = () => {
    let m = 0;
    this.c.forEach((v, k) => {
      if (v !== '' && v !== null && v !== undefined) m = Math.max(m, Number(k.split(':')[0]));
    });
    return m;
  };
  getActiveRange = () => (this.active ? this.getRange(this.active, 1) : null);
  setActiveRange = (r: { getRow: () => number }) => void (this.active = r.getRow());
  get = (r: number, k: number): unknown => this.c.get(`${r}:${k}`) ?? '';
  set = (r: number, k: number, v: unknown) => void this.c.set(`${r}:${k}`, v);
  getRange = (r: number, k: number, nr = 1, nk = 1) => {
    const o = {
      getRow: () => r,
      getColumn: () => k,
      getValue: () => this.get(r, k),
      getValues: () =>
        Array.from({ length: nr }, (_, i) =>
          Array.from({ length: nk }, (_, j) => this.get(r + i, k + j)),
        ),
      setValue: (v: unknown) => (this.set(r, k, v), o),
      setValues: (a: unknown[][]) => (
        a.forEach((x, i) => x.forEach((v, j) => this.set(r + i, k + j, v))),
        o
      ),
      clearContent: () => {
        for (let i = 0; i < nr; i++)
          for (let j = 0; j < nk; j++) this.c.delete(`${r + i}:${k + j}`);
        return o;
      },
      setNumberFormat: () => o,
      setVerticalAlignment: () => o,
      setHorizontalAlignment: () => o,
      copyTo: () => o,
      setDataValidation: () => o,
      clearDataValidations: () => o,
      createTextFinder: (t: string) => {
        const f = {
          matchEntireCell: () => f,
          findNext: () => {
            for (let i = 0; i < nr; i++)
              if (String(this.get(r + i, k)) === t) return this.getRange(r + i, k);
            return null;
          },
        };
        return f;
      },
    };
    return o;
  };
}

class FakeSpreadsheet {
  S = new Map<string, FakeSheet>();
  act = '';
  getSheetByName = (n: string) => this.S.get(n) ?? null;
  getSheets = () => [...this.S.values()];
  getNumSheets = () => this.S.size;
  insertSheet = (n: string) => this.add(n, 60, 26);
  getActiveSheet = () => this.S.get(this.act) ?? null;
  setActiveSheet = (s: FakeSheet) => void (this.act = s.getName());
  getSpreadsheetTimeZone = () => 'Asia/Ho_Chi_Minh';
  toast = () => undefined;
  add(n: string, rows = 60, cols = 29) {
    const s = new FakeSheet(n, this, rows, cols);
    this.S.set(n, s);
    return s;
  }
  tab(n: string) {
    const s = this.S.get(n);
    if (!s) throw new Error('không có tab ' + n);
    return s;
  }
}

const p2 = (n: number) => ('0' + n).slice(-2);
// Giờ Việt Nam cố định UTC+7 (không có giờ mùa hè).
const Utilities = {
  formatDate: (d: Date, _tz: string, f: string) => {
    const x = new Date(d.getTime() + 7 * 36e5);
    return f
      .replace('yyyy', String(x.getUTCFullYear()))
      .replace('MM', p2(x.getUTCMonth() + 1))
      .replace('dd', p2(x.getUTCDate()))
      .replace('HH', p2(x.getUTCHours()))
      .replace('mm', p2(x.getUTCMinutes()));
  },
  parseDate: (s: string) => new Date(s + 'T00:00:00+07:00'),
};

const L4 = 'L4 · Khách hàng tiềm năng';
const L5 = 'L5 · Đồng ý tham gia test';
const L6 = 'L6 · Đã tham gia test';
const LEAD = {
  MA: 1,
  CO_SO: 3,
  PH: 8,
  SDT: 9,
  HS: 10,
  KHOI: 11,
  NAM: 12,
  NGUOI: 16,
  GD: 17,
  NHOM: 18,
  HEN: 22,
  TEST: 23,
};

let ss: FakeSpreadsheet;
let ctx: Ctx;

function moi() {
  ss = new FakeSpreadsheet();
  const rule = {
    whenTextEqualTo: () => rule,
    setBackground: () => rule,
    setRanges: () => rule,
    build: () => ({}),
    requireValueInList: () => rule,
    setAllowInvalid: () => rule,
  };
  const c: Record<string, unknown> = {
    SpreadsheetApp: {
      getActive: () => ss,
      flush: () => undefined,
      CopyPasteType: {},
      newConditionalFormatRule: () => rule,
      newDataValidation: () => rule,
    },
    Utilities,
    LockService: { getDocumentLock: () => ({ tryLock: () => true, releaseLock: () => undefined }) },
  };
  runInNewContext(SRC, c);
  ctx = c as unknown as Ctx;
  const dm = ss.add('DANH_MUC', 300, 16);
  let i = 2;
  const add = (a: string, b: string, cha = '', ma = '') =>
    dm.getRange(i++, 1, 1, 5).setValues([[a, b, cha, ma, 'Có']]);
  add('NHOM_CON', 'L4A · Tiềm năng, cần gửi thêm thông tin', L4, 'L4A');
  add('NHOM_CON', 'L5A · Đồng ý tham gia test', L5, 'L5A');
  add('NHOM_CON', 'L5H · Huỷ test, con ốm', L5, 'L5H');
  add('NHOM_CON', 'L5M · Huỷ test, lý do khác', L5, 'L5M');
  add('NHOM_CON', 'L6A · Đã tham gia test, chưa có kết quả test', L6, 'L6A');
  add('NHOM_CON', 'L6B · Đã tham gia test, có kết quả test, cần phân loại', L6, 'L6B');
  ['CS1', 'CS2', 'CS4', 'CS5', 'ONLINE'].forEach((cs, k) => {
    add('CO_SO', cs);
    dm.set(2 + k, 13, cs);
  });
  ['CS1', 'CS2', 'CS5', 'ONLINE'].forEach((n) => ss.add(n));
  ss.add('CS4 (tự động)');
  lead('CS1', 3, {
    1: 'MKT2612-0001',
    3: 'CS1',
    8: 'Phụ huynh A',
    9: '0900000001',
    10: 'Học sinh A',
    11: 8,
    12: 2013,
  });
  lead('CS1', 3, { 16: 'Tư vấn Một', 17: L4, 18: 'L4A · Tiềm năng, cần gửi thêm thông tin' });
  lead('CS1', 4, { 1: 'MKT2612-0002', 3: 'CS1', 8: 'Phụ huynh B', 9: '0900000002', 11: 6, 17: L4 });
  lead('CS1', 5, {
    2: new Date('2026-12-20T03:00:00Z'),
    3: 'CS1',
    8: 'Phụ huynh C',
    9: '0900000003',
    10: 'Học sinh C',
  });
  lead('CS1', 6, {
    1: 'MKT2612-0004',
    3: 'CS1',
    9: '0900000004',
    10: 'Học sinh D',
    11: 7,
    17: 'L8 · Đăng ký học',
    18: 'L8D · x',
  });
  lead('ONLINE', 3, {
    1: 'MKT2612-0005',
    3: 'ONLINE',
    9: '0900000005',
    10: 'Học sinh E',
    11: 9,
    12: 2012,
  });
  ss.act = 'CS1';
  ss.tab('CS1').active = 3;
}
function lead(t: string, r: number, o: Record<number, unknown>) {
  Object.entries(o).forEach(([k, v]) => ss.tab(t).set(r, Number(k), v));
}
const o = (t: string, r: number, k: number) => ss.tab(t).get(r, k);
/** Một dòng tab «Hẹn test» theo tên cột. */
function hen(r: number) {
  const x: Row = {};
  ctx.HT.COT.forEach((c, i) => (x[c] = ss.tab('Hẹn test').get(r, i + 1)));
  return x;
}
const base = (x: HenInput = {}): HenInput => ({
  tab: 'CS1',
  dong: 3,
  ma: 'MKT2612-0001',
  sdt: '0900000001',
  ngay: '2027-01-09',
  gio: '18:00',
  ...x,
});

beforeEach(moi);

describe('Hẹn test · hàm thuần', () => {
  it('năm sinh theo khối và năm học (bắt đầu tháng 7)', () => {
    expect(ctx.htNamSinh_(6, '2026-12-28')).toBe(2015);
    expect(ctx.htNamSinh_(6, '2027-03-01')).toBe(2015);
    expect(ctx.htNamSinh_(6, '2027-08-01')).toBe(2016);
    expect(ctx.htNamSinh_('', '2027-08-01')).toBe('');
  });
  it('mã hẹn kế tiếp theo tháng, không lẫn tháng khác', () => {
    expect(ctx.htMaTiep_('2027-01', ['HT2701-0009', 'HT2612-0020'])).toBe('HT2701-0010');
    expect(ctx.htMaTiep_('2027-02', ['HT2701-0009'])).toBe('HT2702-0001');
  });
  it('điểm 0–10, nhận dấu phẩy; sai thì chặn', () => {
    expect(ctx.htDiem_('7,5')).toBe(7.5);
    expect(ctx.htDiem_('')).toBe('');
    for (const x of ['11', 'a', '-1', '10.5']) expect(() => ctx.htDiem_(x)).toThrow('0 đến 10');
  });
  it('chặn ngày không có thật, giờ sai, trống', () => {
    expect(() => ctx.htKiemNgayGio_('2026-02-30', '18:00')).toThrow('Chọn ngày test.');
    expect(() => ctx.htKiemNgayGio_('2026-12-30', '25:00')).toThrow('Chọn giờ test.');
    expect(() => ctx.htKiemNgayGio_('', '')).toThrow();
  });
  it('trạng thái phiếu theo chữ bộ nạp Phiếu Test nhận', () => {
    expect(ctx.htTrangThaiPhieu_('Đã hẹn')).toBe('Nháp');
    expect(ctx.htTrangThaiPhieu_('Đã test', '')).toBe('Chờ GV chấm');
    expect(ctx.htTrangThaiPhieu_('Đã test', 7)).toBe('Hoàn thành');
    expect(ctx.htTrangThaiPhieu_('Hủy')).toBe('Huỷ');
    expect(ctx.htTrangThaiPhieu_('Dời lịch')).toBe('');
  });
  it('SĐT về 10 số: bỏ dấu cách, chấm; +84 và số rơi 0 đầu', () => {
    expect(ctx.htSdt_('0900 000.001')).toBe('0900000001');
    expect(ctx.htSdt_('+84900000001')).toBe('0900000001');
    expect(ctx.htSdt_(900000001)).toBe('0900000001');
    expect(ctx.htSdt_('09000')).toBe('09000');
  });
});

describe('Hẹn test · ghi Sheet', () => {
  it('tạo lượt hẹn: một dòng tab Hẹn test, lead sang L5A, ghi ngày hẹn', () => {
    ctx.htHen(base());
    const h = hen(3);
    expect(h['Mã lead']).toBe('MKT2612-0001');
    expect(h['Tình trạng']).toBe('Đã hẹn');
    expect(h['Trạng thái phiếu']).toBe('Nháp');
    expect(h['Cơ sở test']).toBe('CS1');
    expect(h['SĐT PH']).toBe('0900000001');
    expect(String(o('CS1', 3, LEAD.NHOM))).toMatch(/^L5A/);
    expect(o('CS1', 3, LEAD.HEN)).not.toBe('');
  });
  it('lead thiếu tên: chặn; có tên thì ghi tên và năm sinh vào dòng lead', () => {
    expect(() => ctx.htHen(base({ dong: 4, ma: 'MKT2612-0002', sdt: '0900000002' }))).toThrow(
      'Nhập tên học sinh.',
    );
    ctx.htHen(
      base({ dong: 4, ma: 'MKT2612-0002', sdt: '0900000002', hs: 'Học sinh B', namSinh: '2015' }),
    );
    expect(o('CS1', 4, LEAD.HS)).toBe('Học sinh B');
    expect(o('CS1', 4, LEAD.NAM)).toBe(2015);
  });
  it('lead chưa có mã: cấp mã theo tháng của Ngày giờ nhận, đúng dòng và SĐT lúc bấm', () => {
    ctx.htHen(base({ dong: 5, ma: '', sdt: '0900000003', khoi: '7' }));
    expect(String(o('CS1', 5, LEAD.MA))).toMatch(/^MKT2612-\d{4}$/);
    expect(hen(3)['Khối']).toBe('7');
  });
  it('chặn: lead chưa có mã mà dòng đã đổi SĐT (người khác vừa sắp xếp) thì không ghi', () => {
    expect(() => ctx.htHen(base({ dong: 5, ma: '', sdt: '0900000009', khoi: '7' }))).toThrow(
      'Không thấy dòng lead',
    );
  });
  it('kết quả tìm lead theo MÃ, không theo số dòng: chèn đổi chỗ dòng vẫn ghi đúng lead', () => {
    ctx.htHen(base());
    const ma = String(hen(3)['Mã hẹn']);
    // Đổi chỗ dòng 3 và dòng 6 của tab CS1 (người khác sắp xếp).
    const t = ss.tab('CS1');
    for (let k = 1; k <= 29; k++) {
      const a = t.get(3, k);
      t.set(3, k, t.get(6, k));
      t.set(6, k, a);
    }
    ctx.htKetQua(ma, 'TEST', '7,5');
    expect(hen(3)['Điểm']).toBe(7.5);
    expect(hen(3)['Trạng thái phiếu']).toBe('Hoàn thành');
    expect(String(o('CS1', 6, LEAD.NHOM))).toMatch(/^L6B/);
    expect(String(o('CS1', 3, LEAD.GD))).toMatch(/^L8/);
  });
  it('dời lịch: dòng cũ «Dời lịch» không nạp, dòng mới giữ mã cũ ở «Dời từ»', () => {
    ctx.htHen(base());
    const cu = String(hen(3)['Mã hẹn']);
    ctx.htHen(base({ ngay: '2027-01-10', doiTu: cu }));
    expect(hen(3)['Tình trạng']).toBe('Dời lịch');
    expect(hen(3)['Trạng thái phiếu']).toBe('');
    expect(hen(4)['Dời từ']).toBe(cu);
    expect(hen(4)['Tình trạng']).toBe('Đã hẹn');
  });
  it('chặn hẹn trùng khi em đang có lịch; dời từ mã đã đổi thì báo', () => {
    ctx.htHen(base());
    expect(() => ctx.htHen(base())).toThrow('đang có lịch');
    expect(() => ctx.htHen(base({ doiTu: 'HT2701-9999' }))).toThrow('vừa được người khác cập nhật');
  });
  it('hủy có lý do: lead sang nhóm con của lý do; không đến; sửa lại về Đã hẹn', () => {
    ctx.htHen(base());
    const ma = String(hen(3)['Mã hẹn']);
    expect(() => ctx.htKetQua(ma, 'HUY', '')).toThrow('Chọn lý do huỷ.');
    ctx.htKetQua(ma, 'HUY', 'L5H · Huỷ test, con ốm');
    expect(hen(3)['Tình trạng']).toBe('Hủy');
    expect(hen(3)['Trạng thái phiếu']).toBe('Huỷ');
    expect(String(o('CS1', 3, LEAD.NHOM))).toMatch(/^L5H/);
    expect(() => ctx.htKetQua(ma, 'VANG', '')).toThrow('Bấm «Sửa lại» trước');
    ctx.htKetQua(ma, 'LAI', '');
    ctx.htKetQua(ma, 'VANG', '');
    expect(hen(3)['Ghi chú']).toBe('Không đến');
    expect(String(hen(3)['Lý do huỷ'])).toMatch(/^L5M/);
    ctx.htKetQua(ma, 'LAI', '');
    expect(hen(3)['Tình trạng']).toBe('Đã hẹn');
    expect(hen(3)['Ghi chú']).toBe('');
    expect(hen(3)['Lý do huỷ']).toBe('');
  });
  it('đã test chưa có điểm: Chờ GV chấm, lead L6A; nhập điểm sau: L6B', () => {
    ctx.htHen(base());
    const ma = String(hen(3)['Mã hẹn']);
    ctx.htKetQua(ma, 'TEST', '');
    expect(hen(3)['Trạng thái phiếu']).toBe('Chờ GV chấm');
    expect(String(o('CS1', 3, LEAD.NHOM))).toMatch(/^L6A/);
    ctx.htKetQua(ma, 'TEST', '8');
    expect(String(o('CS1', 3, LEAD.NHOM))).toMatch(/^L6B/);
  });
  it('không kéo lùi: lead đã L8 vẫn L8 khi hẹn thêm', () => {
    ctx.htHen(base({ dong: 6, ma: 'MKT2612-0004', sdt: '0900000004' }));
    expect(String(o('CS1', 6, LEAD.GD))).toMatch(/^L8/);
  });
  it('không kéo lùi: lead còn lượt khác đã test thì «Sửa lại» lượt sau không đưa về L5A, không xoá ngày test', () => {
    ctx.htHen(base());
    const a = String(hen(3)['Mã hẹn']);
    ctx.htKetQua(a, 'TEST', '8');
    ctx.htHen(base({ ngay: '2027-01-16', mon: 'Văn' }));
    const b = String(hen(4)['Mã hẹn']);
    ctx.htKetQua(b, 'HUY', 'L5H · Huỷ test, con ốm');
    ctx.htKetQua(b, 'LAI', '');
    expect(String(o('CS1', 3, LEAD.NHOM))).toMatch(/^L6B/);
    expect(o('CS1', 3, LEAD.TEST)).not.toBe('');
  });
  it('không kéo lùi: lượt sau «Đã test, chưa có điểm» không đưa L6B về L6A khi lượt trước đã có điểm', () => {
    ctx.htHen(base());
    ctx.htKetQua(String(hen(3)['Mã hẹn']), 'TEST', '8');
    ctx.htHen(base({ ngay: '2027-01-16', mon: 'Văn' }));
    ctx.htKetQua(String(hen(4)['Mã hẹn']), 'TEST', '');
    expect(String(o('CS1', 3, LEAD.NHOM))).toMatch(/^L6B/);
  });
  it('online: mặc định không cần cơ sở test; chọn «Tại cơ sở» thì bắt chọn cơ sở', () => {
    const d = {
      tab: 'ONLINE',
      dong: 3,
      ma: 'MKT2612-0005',
      sdt: '0900000005',
      ngay: '2027-01-09',
      gio: '14:00',
    };
    expect(() => ctx.htHen({ ...d, hinhThuc: 'Offline' })).toThrow('Chọn cơ sở test.');
    ctx.htHen({ ...d, hinhThuc: 'Offline', coSoTest: 'CS2' });
    expect(hen(3)['Cơ sở test']).toBe('CS2');
    expect(hen(3)['Cơ sở']).toBe('ONLINE');
  });
  it('SĐT lead có dấu cách thì ghi 10 số; sai độ dài thì chặn lúc hẹn', () => {
    lead('CS1', 3, { 9: '0900 000 001' });
    ctx.htHen(base({ sdt: '0900 000 001' }));
    expect(hen(3)['SĐT PH']).toBe('0900000001');
    lead('CS1', 4, { 9: '09000', 10: 'Học sinh B' });
    expect(() => ctx.htHen(base({ dong: 4, ma: 'MKT2612-0002', sdt: '09000' }))).toThrow('10 số');
  });
  it('dòng mới không ghi đè dòng gõ tay bên dưới (không có Mã hẹn)', () => {
    ctx.htHen(base());
    ss.tab('Hẹn test').set(4, ctx.HT.COT.indexOf('Ghi chú') + 1, 'ghi chú gõ tay');
    ctx.htHen(base({ dong: 4, ma: 'MKT2612-0002', sdt: '0900000002', hs: 'Học sinh B' }));
    expect(hen(4)['Ghi chú']).toBe('ghi chú gõ tay');
    expect(hen(5)['Mã lead']).toBe('MKT2612-0002');
  });
  it('hẹn xong thì ô tick «Hẹn test» (cột G) của dòng lead tự bỏ', () => {
    lead('CS1', 3, { 7: true });
    ctx.htHen(base());
    expect(o('CS1', 3, 7)).toBe('');
  });
  it('tên cột nạp Phiếu Test: hình thức, cấp độ đề, cơ sở test, GV chấm đúng khoá bộ nạp; Offline/Online đúng tên danh mục', () => {
    expect(ctx.HT.NAP['Hình thức']).toBe('hinh_thuc_test');
    expect(ctx.HT.NAP['Cấp độ đề']).toBe('cap_de');
    expect(ctx.HT.NAP['Cơ sở test']).toBe('co_so_test');
    expect(ctx.HT.NAP['GV chấm']).toBe('gv_cham');
    ctx.htHen(base());
    expect(hen(3)['Hình thức']).toBe('Offline');
    expect(hen(3)['Cấp độ đề']).toBe('Cơ bản');
  });
  it('CS4 tự động: bảng báo hẹn trên hệ thống', () => {
    ss.act = 'CS4 (tự động)';
    ss.tab('CS4 (tự động)').active = 3;
    expect(ctx.htTai().loi).toMatch(/CS4 hẹn test trên hệ thống/);
  });
});
