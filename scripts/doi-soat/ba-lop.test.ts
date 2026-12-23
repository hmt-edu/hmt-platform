// Kiểm đối soát ba lớp bằng dữ liệu GIẢ (SĐT 0900xxxxxx). Không có dữ liệu thật.
import { describe, expect, it } from 'vitest';
import { baLop, chonMau, datBaLop, docKetQuaReconcile, inBaLop } from './ba-lop.ts';
import { bamRef } from './doi-soat.ts';

const SALT = 'muoi-thu';
const sdt = (i: number): string => `09001000${String(i).padStart(2, '0')}`;

// 25 cơ hội giả: giai đoạn L4, nguồn Marketing|Facebook Ads.
const truyVet = Array.from({ length: 25 }, (_x, i) => ({
  _dong: String(i + 2),
  tab: 'Lead MKT T3-2026',
  so_dong_nguon: String(i + 2),
  ket_qua: 'XUAT_CO_HOI',
  khoa: sdt(i),
  legacy_ref_dich: sdt(i),
  giai_doan: 'L4',
  nhom_con: 'L4A',
  nguon_source: 'Marketing',
  nguon_channel: 'Facebook Ads',
}));
const coHoi = (doi: (r: Record<string, string>, i: number) => Record<string, string> = (r) => r) =>
  truyVet.map((d, i) =>
    doi(
      {
        ref_hash: bamRef(SALT, d.khoa),
        sdt_4: d.khoa.slice(-4),
        giai_doan: 'L4',
        nhom_con: 'L4A',
        loai_nguon_ten: 'Marketing',
        nguon_ten: 'Facebook Ads',
      },
      i,
    ),
  );
const ketQuaDung = {
  rows: [
    {
      co_so: 'CS4',
      chi_so: 'so_co_hoi',
      don_vi: 'ban_ghi',
      file: 25,
      system: 25,
      diff: 0,
      result: 'KHOP',
    },
    {
      co_so: 'CS4',
      chi_so: 'tong_cong_no_dong',
      don_vi: 'dong',
      file: 5,
      system: 5,
      diff: 0,
      result: 'KHOP',
    },
  ],
};

describe('đối soát ba lớp', () => {
  it('đọc kết quả import_reconcile dạng {rows} hoặc mảng; tách lớp 1 (bản ghi) và lớp 2 (tiền, giờ)', () => {
    expect(docKetQuaReconcile(ketQuaDung)).toHaveLength(2);
    expect(docKetQuaReconcile(ketQuaDung.rows)).toHaveLength(2);
    expect(docKetQuaReconcile('lạ')).toEqual([]);
    const kq = baLop(
      { truyVet, coHoi: coHoi(), phieuTest: [], salt: SALT },
      docKetQuaReconcile(ketQuaDung),
    );
    expect(kq.lop1.map((r) => r.chi_so)).toEqual(['so_co_hoi']);
    expect(kq.lop2.map((r) => r.chi_so)).toEqual(['tong_cong_no_dong']);
  });

  it('mẫu cố định theo muối: cùng dữ liệu cùng mẫu; chọn đúng 20 trong 25', () => {
    const ds = truyVet.map((d) => d.khoa);
    expect(chonMau(ds, (x) => x, SALT, 20)).toEqual(chonMau([...ds].reverse(), (x) => x, SALT, 20));
    expect(new Set(chonMau(ds, (x) => x, SALT, 20)).size).toBe(20);
    expect(chonMau(ds, (x) => x, 'muoi-khac', 20)).not.toEqual(chonMau(ds, (x) => x, SALT, 20));
  });

  it('khớp hết: đạt, lớp 3 có 20 bản ghi, bảng in không chứa SĐT đầy đủ', () => {
    const kq = baLop(
      { truyVet, coHoi: coHoi(), phieuTest: [], salt: SALT },
      docKetQuaReconcile(ketQuaDung),
    );
    expect(kq.lop3.so_mau).toBe(20);
    expect(kq.lop3.so_lech).toBe(0);
    expect(datBaLop(kq)).toBe(true);
    const chu = inBaLop(kq);
    expect(chu).toContain('Lớp 1');
    expect(chu).toContain('Lớp 3');
    expect(chu).not.toMatch(/09001000\d\d/);
  });

  it('lệch một trường trong mẫu: lớp 3 báo LECH và không đạt', () => {
    const mau = chonMau(
      truyVet.map((d) => d.khoa),
      (x) => x,
      SALT,
      20,
    );
    const sai = mau[0] as string;
    const kq = baLop(
      {
        truyVet,
        coHoi: coHoi((r) => (r.ref_hash === bamRef(SALT, sai) ? { ...r, giai_doan: 'L2' } : r)),
        phieuTest: [],
        salt: SALT,
      },
      docKetQuaReconcile(ketQuaDung),
    );
    expect(kq.lop3.dong.filter((d) => d.ket_qua === 'LECH').map((d) => d.truong)).toContain(
      'giai_doan',
    );
    expect(datBaLop(kq)).toBe(false);
  });

  it('thiếu ở staging và lớp 1 LỆCH đều làm không đạt', () => {
    const thieu = coHoi().slice(1);
    const kq = baLop(
      { truyVet, coHoi: thieu, phieuTest: [], salt: SALT },
      docKetQuaReconcile([
        {
          co_so: 'CS4',
          chi_so: 'so_co_hoi',
          don_vi: 'ban_ghi',
          file: 25,
          system: 24,
          diff: -1,
          result: 'LECH',
        },
      ]),
    );
    expect(kq.lech_toan_bo.some((x) => x.loai === 'THIEU_O_STAGING')).toBe(true);
    expect(datBaLop(kq)).toBe(false);
  });

  it('Phase 1 không có tiền, giờ: lớp 2 ghi «Không áp dụng»', () => {
    const kq = baLop({ truyVet, coHoi: coHoi(), phieuTest: [], salt: SALT }, []);
    expect(inBaLop(kq)).toContain('Không áp dụng cho Phase 1');
  });
});
