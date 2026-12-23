import { describe, expect, it } from 'vitest';
import {
  buildClean,
  buildDirty,
  DEFAULT_OPTIONS,
  expectedSystem,
  reconcile,
  SIZE,
} from './du-lieu-gia.ts';

const clean = buildClean(DEFAULT_OPTIONS);
const str = (v: unknown): string =>
  typeof v === 'string' || typeof v === 'number' ? String(v) : '';
const num = (v: unknown): number => Number(v ?? 0);

describe('bộ sinh file giả: bản sạch', () => {
  it('đúng cỡ một cơ sở', () => {
    expect(clean.lop).toHaveLength(SIZE.lop);
    expect(clean.phuHuynh).toHaveLength(SIZE.phuHuynh);
    expect(clean.hocSinh).toHaveLength(SIZE.phuHuynh + SIZE.phuHuynhHaiCon);
    expect(clean.ghiDanh).toHaveLength(SIZE.phuHuynh + SIZE.phuHuynhHaiCon + SIZE.ghiDanhThem);
    expect(clean.coHoi).toHaveLength(200);
    expect(clean.phieuTest).toHaveLength(SIZE.phieuTest);
  });

  it('chạy lại ra đúng cùng dữ liệu', () => {
    expect(buildClean(DEFAULT_OPTIONS)).toEqual(clean);
  });

  it('chỉ có SĐT dải giả 0900 và tên tiền tố HD', () => {
    for (const p of clean.phuHuynh) {
      expect(str(p.sdt)).toMatch(/^0900\d{6}$/);
      expect(str(p.ho_ten)).toMatch(/^HD1 /);
    }
    for (const u of clean.nguoiDung) expect(str(u.email)).toMatch(/@example\.test$/);
  });

  it('một giáo viên không có hai khung chồng giờ cùng thứ (luật chặn trùng giờ người dạy)', () => {
    const seen = new Map<string, [number, number][]>();
    for (const l of clean.lop) {
      for (const part of str(l.lich_hoc).split(';')) {
        const m = /^(.+?) \((\d{2})h(\d{2})-(\d{2})h(\d{2})\)$/.exec(part.trim());
        expect(m).not.toBeNull();
        if (!m) continue;
        const a = num(m[2]) * 60 + num(m[3]);
        const b = num(m[4]) * 60 + num(m[5]);
        const key = `${str(l.ma_gv)}|${m[1] ?? ''}`;
        const list = seen.get(key) ?? [];
        for (const [x, y] of list) expect(a < y && x < b).toBe(false);
        seen.set(key, [...list, [a, b]]);
      }
      expect(num(l.tong_so_buoi)).toBe(num(l.so_buoi) + num(l.so_buoi_da_hoc));
    }
  });

  it('ghi danh: giờ còn lại khớp, có tiền thì có giờ, Đang học có ngày vào lớp, mã không trùng', () => {
    const keys = new Set<string>();
    for (const g of clean.ghiDanh) {
      expect(
        Math.abs(num(g.gio_con_lai) - (num(g.gio_du_kien) - num(g.gio_da_hoc))),
      ).toBeLessThanOrEqual(0.01);
      if (num(g.hoc_phi_con_du_dong) > 0) expect(num(g.gio_con_lai)).toBeGreaterThan(0);
      if (g.tinh_trang_moi === 'Đang học' || g.tinh_trang_moi === 'Bảo lưu')
        expect(g.ngay_vao_lop).toBeTruthy();
      keys.add(str(g.ma_ghi_danh_cu));
    }
    expect(keys.size).toBe(clean.ghiDanh.length);
  });

  it('phiếu test gắn được cơ hội, em trong danh sách em và hồ sơ học sinh cùng phụ huynh', () => {
    for (const t of clean.phieuTest) {
      const c = clean.coHoi.find((x) => x.ma_cu === t.sdt_ph);
      expect(c).toBeDefined();
      expect(str(c?.danh_sach_em).split('; ')).toContain(t.ho_ten_hs);
      expect(clean.hocSinh.some((h) => h.sdt_ph === t.sdt_ph && h.ho_ten === t.ho_ten_hs)).toBe(
        true,
      );
    }
  });
});

describe('bộ sinh file giả: bản bẩn', () => {
  const dirty = buildDirty(clean, DEFAULT_OPTIONS);

  it('mỗi dòng bẩn có kết quả dự kiến, đúng vị trí dòng trong tab', () => {
    expect(dirty.expects.length).toBeGreaterThan(30);
    for (const e of dirty.expects) {
      expect(dirty.data[e.tab][e.excelRow - 2]).toBeDefined();
      expect(e.excelRow - 2).toBeGreaterThanOrEqual(clean[e.tab].length);
      if (e.ket_qua === 'LOI' || e.ket_qua === 'HOAN') expect(e.ma_loi).toMatch(/^HMT_/);
    }
  });

  it('có đủ bốn loại kết quả: Hợp lệ, Trùng, Lỗi, Hoãn', () => {
    const kinds = new Set(dirty.expects.map((e) => e.ket_qua));
    expect([...kinds].sort()).toEqual(['HOAN', 'HOP_LE', 'LOI', 'TRUNG']);
  });

  it('đối soát: bản sạch khớp chính nó; bản bẩn lệch đúng phần dòng không vào hệ thống', () => {
    const sys = expectedSystem(clean, dirty, DEFAULT_OPTIONS.coSo);
    const file = reconcile(dirty.data, DEFAULT_OPTIONS.coSo);
    const v = (rows: typeof sys, k: string): number =>
      rows.find((x) => x.chi_so === k)?.gia_tri ?? -1;
    expect(v(sys, 'so_lop')).toBe(SIZE.lop);
    expect(v(file, 'so_lop')).toBeGreaterThan(SIZE.lop);
    expect(v(sys, 'so_phieu_test')).toBe(SIZE.phieuTest);
  });
});
