// Khuôn gọn 17 cột (LeadMkt.gs, v11) + bảng Hẹn test (HenTest.gs) trên SpreadsheetApp giả của Chat (thu/gia.cjs). Dữ liệu giả.
// Giao diện bảng thử riêng bằng thu/thu.cjs (Chromium). Bài «sửa lỗi n» là 8 lỗi Code E tìm khi phản biện v7, Chat sửa ở v8.
// Bài «sửa lỗi v8» là lỗi phản biện v8, Chat sửa ở v9.
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { runInContext } from 'node:vm';
import { describe, expect, it } from 'vitest';

type Range = {
  getValue: () => unknown;
  setValue: (v: unknown) => unknown;
  setValues: (v: unknown[][]) => unknown;
};
type Sheet = {
  getRange: (r: number, c: number, nr?: number, nc?: number) => Range;
  getMaxColumns: () => number;
  _v: Record<string, { ds: string[] } | null>;
};
type Ctx = Record<string, (...a: never[]) => unknown> & {
  HMT: { COT: Record<string, number> };
  HT: { COT: string[]; NAP: Record<string, string> };
};
const G = createRequire(import.meta.url)('./thu/gia.cjs') as {
  ctx: Ctx;
  S: Record<string, Sheet>;
  ss: { _act: string };
  mk: (ten: string, dong: number, cot: number) => Sheet;
  L: string[];
  kho: Record<string, string>;
};
const { ctx, S, ss, L } = G;
const C = ctx.HMT.COT;
const goi = (f: string, ...a: unknown[]) => (ctx[f] as (...x: unknown[]) => unknown)(...a);
const lay = (t: string, r: number, c: string) => S[t]!.getRange(r, C[c]!).getValue();
const dat = (t: string, r: number, o: Record<string, unknown>) =>
  Object.keys(o).forEach((k) => S[t]!.getRange(r, C[k]!).setValue(o[k]));
const hen = (r: number) => {
  const o: Record<string, unknown> = {};
  ctx.HT.COT.forEach((c, i) => (o[c] = S['Hẹn test CS1']!.getRange(r, i + 1).getValue()));
  return o;
};
const suaHen = (r: number, cot: string, v: unknown) => {
  const x = S['Hẹn test CS1']!.getRange(r, ctx.HT.COT.indexOf(cot) + 1);
  x.setValue(v);
  goi('onEdit', { range: x });
};
/** Tab khuôn 29 cột cũ: dòng 2 tiêu đề, dữ liệu từ dòng 3. */
const tabCu = (ten: string, dong: Record<number, Record<number, unknown>>) => {
  const s = (S[ten] = G.mk(ten, 80, 29));
  s.getRange(2, 1).setValue('Mã lead');
  Object.entries(dong).forEach(([r, o]) =>
    Object.entries(o).forEach(([c, v]) => s.getRange(+r, +c).setValue(v)),
  );
  return s;
};

describe('Khuôn gọn: chuyển khuôn 29 → 17 cột', () => {
  it('đủ dòng, đúng cột, Trường nối vào Ghi chú, còn 17 cột', () => {
    const d = new Date('2026-12-01T00:00:00+07:00');
    const s = tabCu('CS2', {
      3: {
        1: 'CU-1',
        2: d,
        5: 'Zalo',
        8: 'PH 1',
        9: '0911111111',
        10: 'HS 1',
        13: 'THCS Mẫu',
        25: 'gọi rồi',
      },
      5: { 1: 'CU-2', 8: 'PH 2', 9: '0922222222' },
    });
    goi('chuyenKhuonGon');
    expect([lay('CS2', 2, 'MA'), lay('CS2', 3, 'MA'), lay('CS2', 4, 'MA')]).toEqual([
      'CU-1',
      'CU-2',
      '',
    ]);
    expect(lay('CS2', 2, 'NGAY')).toBe(d);
    expect(lay('CS2', 2, 'GHI_CHU')).toBe('gọi rồi · Trường: THCS Mẫu');
    expect(s.getMaxColumns()).toBe(17);
  });

  it('sửa lỗi 1 (phản biện v7): đứt giữa chừng (sau khi ghi, trước khi dựng khuôn) rồi chạy lại vẫn đủ lead, đúng cột', () => {
    tabCu('CS2', {
      3: { 1: 'CU-1', 8: 'PH 1', 9: '0911111111' },
      4: { 1: 'CU-2', 9: '0922222222' },
    });
    const goc = ctx.dungKhuon_;
    let lan = 0;
    ctx.dungKhuon_ = function (this: unknown, ...a: never[]) {
      if (lan++ === 0) throw new Error('Hết 6 phút');
      return goc!.apply(this, a);
    };
    expect(() => goi('chuyenKhuonGon')).toThrow();
    ctx.dungKhuon_ = goc!;
    goi('chuyenKhuonGon');
    expect([lay('CS2', 2, 'MA'), lay('CS2', 3, 'MA')]).toEqual(['CU-1', 'CU-2']);
  });

  it('sửa lỗi 2 (phản biện v7): SĐT dạng số (rơi số 0) thành 10 số có 0', () => {
    tabCu('CS5', { 3: { 1: 'CU-9', 8: 'PH 9', 9: 911111111 } });
    goi('chuyenKhuonGon');
    expect(String(lay('CS5', 2, 'SDT'))).toBe('0911111111');
  });

  it('sửa lỗi 3 (phản biện v7): ngày dạng chữ «05/01/2027» thành ô ngày thật', () => {
    tabCu('CS5', { 3: { 1: 'CU-9', 2: '05/01/2027', 9: '0911111111' } });
    goi('chuyenKhuonGon');
    expect(Object.prototype.toString.call(lay('CS5', 2, 'NGAY'))).toBe('[object Date]');
  });

  it('sửa lỗi 4 (phản biện v7): Liên hệ 1–3 và Năm sinh của khuôn cũ còn giữ (nối vào Ghi chú)', () => {
    tabCu('CS5', { 3: { 1: 'CU-9', 9: '0911111111', 12: '2014', 19: 'hẹn gọi lại' } });
    goi('chuyenKhuonGon');
    const g = String(lay('CS5', 2, 'GHI_CHU'));
    expect(g).toMatch(/hẹn gọi lại/);
    expect(g).toMatch(/2014/);
  });
});

describe('Bảng Hẹn test: cấp mã, hẹn, dời, sửa tay', () => {
  let ma = '';
  it('nhập SĐT cấp mã; hẹn ghi một dòng, bỏ tick, lead sang L5B; dời lịch giữ mã cũ', () => {
    ss._act = 'CS1';
    dat('CS1', 2, {
      SDT: '0933333333',
      PH: 'PH A',
      HS: 'HS A',
      KHOI: '6',
      NGUOI: 'Tư vấn Một',
      GIAI_DOAN: L[5],
      TICK: true,
    });
    goi('onEdit', { range: S.CS1!.getRange(2, C.SDT!) });
    ma = String(lay('CS1', 2, 'MA'));
    expect(ma).toMatch(/^MKT\d{4}-\d{4}$/);
    goi('htHen', {
      ma,
      tab: 'CS1',
      namSinh: '2015',
      ngay: '2027-01-10',
      gio: '09:00',
      hinhThuc: 'Offline',
      coSoTest: 'CS1',
    });
    expect(hen(2)['Mã lead']).toBe(ma);
    expect(hen(2)['Trạng thái phiếu']).toBe('Nháp');
    expect(lay('CS1', 2, 'TICK')).toBe('');
    expect(String(lay('CS1', 2, 'NHOM_CON'))).toMatch(/^L5B/);
    const m1 = hen(2)['Mã hẹn'];
    goi('htHen', {
      ma,
      tab: 'CS1',
      namSinh: '2015',
      ngay: '2027-01-12',
      gio: '09:00',
      hinhThuc: 'Offline',
      coSoTest: 'CS1',
      doiTu: m1,
    });
    expect([hen(2)['Tình trạng'], hen(3)['Dời từ']]).toEqual(['Dời lịch', m1]);
  });

  it('tên cột nạp Phiếu Test đúng khoá bộ nạp', () => {
    expect(ctx.HT.NAP['Hình thức']).toBe('hinh_thuc_test');
    expect(ctx.HT.NAP['Cấp độ đề']).toBe('cap_de');
    expect(ctx.HT.NAP['GV chấm']).toBe('gv_cham');
    expect(Object.keys(ctx.HT.NAP).every((x) => ctx.HT.COT.includes(x))).toBe(true);
  });

  it('sửa lỗi 5 (phản biện v7): sửa tay dòng «Dời lịch» về «Đã hẹn» không tạo hai phiếu Nháp cho một em', () => {
    suaHen(2, 'Tình trạng', 'Đã hẹn');
    const nhap = [2, 3].filter(
      (r) => hen(r)['Tình trạng'] === 'Đã hẹn' && hen(r)['Trạng thái phiếu'] === 'Nháp',
    );
    S['Hẹn test CS1']!.getRange(2, 2).setValue('Dời lịch');
    S['Hẹn test CS1']!.getRange(2, ctx.HT.COT.indexOf('Trạng thái phiếu') + 1).setValue('');
    expect(nhap).toHaveLength(1);
  });

  it('sửa lỗi 6 (phản biện v7): sửa tay «Hủy» khi Lý do huỷ trống không để phiếu «Huỷ» thiếu lý do (bộ nạp báo HMT_NAP_LY_DO_HUY_SAI)', () => {
    suaHen(3, 'Tình trạng', 'Hủy');
    const kq = [hen(3)['Trạng thái phiếu'], hen(3)['Lý do huỷ']];
    suaHen(3, 'Tình trạng', 'Đã hẹn');
    expect(kq).not.toEqual(['Huỷ', '']);
  });

  it('sửa lỗi 7 (phản biện v7): dán điểm nhiều ô cùng lúc vẫn cập nhật Trạng thái phiếu', () => {
    const x = S['Hẹn test CS1']!.getRange(3, ctx.HT.COT.indexOf('Điểm') + 1, 2, 1);
    x.setValues([[8], ['']]);
    goi('onEdit', { range: x });
    const tt = hen(3)['Trạng thái phiếu'];
    S['Hẹn test CS1']!.getRange(3, ctx.HT.COT.indexOf('Điểm') + 1).setValue('');
    expect(tt).toBe('Hoàn thành');
  });

  it('sửa lỗi 8 (phản biện v7): Lý do huỷ ghi đúng tên hoặc mã danh mục TEST_CANCEL_REASON (không kèm «L5H · »)', () => {
    goi('htKetQua', hen(3)['Mã hẹn'], 'LAI', {});
    goi('htKetQua', hen(3)['Mã hẹn'], 'HUY', { lyDo: 'L5H · Huỷ test, con ốm' });
    expect(['L5H', 'Huỷ test, con ốm']).toContain(hen(3)['Lý do huỷ']);
  });
});

describe('Ghi chú tự thêm ngày giờ (ghiChuGio_), nhớ số mã lead', () => {
  const g = (cu: unknown, moi: unknown) => goi('ghiChuGio_', cu, moi, '28/12/26 20:05');
  it('gõ mới, viết thêm: phần mới đứng đầu kèm giờ; sửa chữ, xoá dòng, dán lại cùng chữ: giữ nguyên', () => {
    expect(g('', 'gọi lại')).toBe('28/12/26 20:05: gọi lại');
    expect(g('cũ', 'cũ thêm')).toBe('28/12/26 20:05: thêm\ncũ');
    expect(g('PH hẹn thứ 7', 'PH hẹn thứ 6')).toBe('PH hẹn thứ 6');
    expect(g('28/12/26 20:01: a\nold', 'old')).toBe('old');
    expect(g('abc', 'abc')).toBe('abc');
  });
  it('Trường chuyển từ khuôn cũ vẫn đọc được sau khi thêm ghi chú', () => {
    ss._act = 'CS1';
    S.CS1!.getRange(6, C.GHI_CHU!).setValue('Trường: THCS Mẫu');
    const x = S.CS1!.getRange(6, C.GHI_CHU!);
    x.setValue('Trường: THCS Mẫu gọi PH');
    goi('onEdit', { range: x, oldValue: 'Trường: THCS Mẫu' });
    expect((goi('htLead_', S.CS1, 6) as { truong: string }).truong).toBe('THCS Mẫu');
  });
  it('sửa lỗi v8: gõ tay một mã vào cột Mã lead (một ô) rồi cấp tiếp: không trùng mã (số mã đang nhớ không bị bỏ)', () => {
    const cap = (r: number, sdt: string) => {
      const x = S.CS1!.getRange(r, C.SDT!);
      x.setValue(sdt);
      goi('onEdit', { range: x });
      return String(lay('CS1', r, 'MA'));
    };
    const m1 = cap(7, '0911000001');
    const tay = m1.replace(/\d{4}$/, (x) => String(+x + 1).padStart(4, '0'));
    const o = S.CS1!.getRange(8, C.MA!);
    o.setValue(tay);
    goi('onEdit', { range: o });
    expect(cap(9, '0911000002')).not.toBe(tay);
  });
});

describe('Chỉ hẹn test khi lead từ L5 (anh Trường 20:37)', () => {
  it('lead L4 thì chặn ở htHen', () => {
    ss._act = 'CS1';
    dat('CS1', 10, {
      SDT: '0944444444',
      PH: 'PH B',
      HS: 'HS B',
      KHOI: '7',
      NGUOI: 'Tư vấn Một',
      GIAI_DOAN: L[4],
    });
    goi('onEdit', { range: S.CS1!.getRange(10, C.SDT!) });
    const ma = String(lay('CS1', 10, 'MA'));
    expect(() =>
      goi('htHen', {
        ma,
        tab: 'CS1',
        namSinh: '2014',
        ngay: '2027-01-10',
        gio: '09:00',
        hinhThuc: 'Offline',
        coSoTest: 'CS1',
      }),
    ).toThrow();
  });
});

describe('DongBoCs4 chạy cùng LeadMkt.gs v9 (cùng dự án)', () => {
  it('dựng tab CS4 (tự động) 29 cột, dữ liệu từ dòng 3, bỏ số mã nhớ; mã lead cấp sau vẫn đúng', () => {
    const { ctx: k } = G as unknown as { ctx: object };
    const dong = Array.from({ length: 26 }, () => '');
    dong[0] = 'CH-9001';
    dong[8] = '0955555555';
    Object.assign(k, {
      PropertiesService: {
        getScriptProperties: () => ({
          getProperty: (x: string) =>
            ({
              SHEET_EXPORT_URL: 'https://vi-du.invalid/sheet-export',
              SHEET_EXPORT_TOKEN: 'khoa-gia',
              SHEET_EXPORT_TU_THANG: '2026-11',
            })[x] ?? null,
        }),
      },
      UrlFetchApp: {
        fetchAll: (q: unknown[]) =>
          q.map(() => ({
            getResponseCode: () => 200,
            getContentText: () => JSON.stringify({ rows: [dong] }),
          })),
      },
    });
    runInContext(readFileSync(join(__dirname, 'DongBoCs4.gs'), 'utf8'), k);
    G.kho.MA = JSON.stringify({ '2026-12': 'MKT2612-0099' });
    goi('dongBoCs4');
    const t = S['CS4 (tự động)']!;
    expect(t.getMaxColumns()).toBe(29);
    expect(t.getRange(2, 1).getValue()).toBe('Mã lead');
    expect(t.getRange(3, 1).getValue()).toBe('CH-9001');
    expect(t.getRange(3, 29).getValue()).toBe('hệ thống');
    expect(G.kho.MA).toBeUndefined();
  });
});
