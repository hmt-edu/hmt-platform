// Đối soát lớp 3 «staging ↔ gốc»: so TỪNG dòng bảng TRUY_VET (Apps Script gom, kỳ vọng) với kết quả hàm
// app.import_export_check (thực tế đã nạp trên staging). Ghép bằng ref_hash = sha256(salt + legacy_ref):
// báo cáo KHÔNG chứa SĐT, tên, ghi chú; chỉ ref cắt ngắn, 4 số cuối SĐT, tên trường và mã danh mục.
import { createHash } from 'node:crypto';
import type { Dong } from './doc-bang.ts';

export type Loai =
  | 'THIEU_O_STAGING'
  | 'THUA_O_STAGING'
  | 'SAI_TRUONG'
  | 'TRUNG_O_GOC'
  | 'TRUNG_O_STAGING'
  | 'GOP_VAO_KHONG_CO_DICH'
  | 'TONG_KIEM';
export type BanGhi = 'CO_HOI' | 'PHIEU_TEST';
export type Lech = {
  loai: Loai;
  ban_ghi: BanGhi | '';
  ref: string;
  sdt_4: string;
  truong: string;
  gia_tri_goc: string;
  gia_tri_staging: string;
  nguon_tab: string;
  nguon_dong: string;
};

/** Trường so theo từng loại bản ghi: tên cột trong TRUY_VET = tên khoá trong kết quả hàm. */
export const TRUONG_SO: Record<BanGhi, string[]> = {
  CO_HOI: [
    'giai_doan',
    'nhom_con',
    'nguoi_phu_trach',
    'nguon',
    'kenh',
    'hinh_thuc_hoc',
    'ngay_chot_l8d',
  ],
  PHIEU_TEST: [
    'ngay_test',
    'gio_test',
    'trang_thai',
    'diem',
    'gv_cham',
    'hinh_thuc_test',
    'ly_do_huy',
  ],
};

/** Trường đếm ở tổng kiểm: theo từng loại bản ghi. */
const TRUONG_DEM: Record<BanGhi, string[]> = {
  CO_HOI: ['giai_doan', 'nhom_con', 'nguoi_phu_trach'],
  PHIEU_TEST: ['trang_thai'],
};

/** Giá trị bất kỳ → chữ (chỉ chữ, số, đúng/sai; còn lại là rỗng). */
export function chu(v: unknown): string {
  return typeof v === 'string'
    ? v
    : typeof v === 'number' || typeof v === 'boolean'
      ? String(v)
      : '';
}

export function bamRef(salt: string, legacyRef: string): string {
  return createHash('sha256')
    .update(salt + legacyRef, 'utf8')
    .digest('hex');
}

/** 4 số cuối của SĐT trong mã cũ (cơ hội: cả mã là SĐT; phiếu test: phần trước dấu «|»). */
export function bon(legacyRef: string): string {
  const sdt = (legacyRef.split('|')[0] ?? '').replace(/\D/g, '');
  return sdt.slice(-4);
}

/** Chuẩn hoá để so: bỏ khoảng trắng thừa, không phân biệt hoa thường; ngày lấy 10 ký tự đầu; số so theo giá trị. */
export function chuanSo(truong: string, v: unknown): string {
  const s = chu(v).trim();
  if (s === '') return '';
  if (/^\d{4}-\d{2}-\d{2}/.test(s)) return s.slice(0, 10);
  if (truong === 'diem') {
    const n = Number(s.replace(',', '.'));
    return Number.isFinite(n) ? String(Math.round(n * 100) / 100) : s.toUpperCase();
  }
  return s.replace(/\s+/g, ' ').toUpperCase();
}

type KyVong = { ban_ghi: BanGhi; ref: string; sdt_4: string; dong: Dong };

function loaiKetQua(ketQua: string): BanGhi | 'GOP' | null {
  const k = ketQua.trim().toUpperCase();
  if (k === 'XUAT_CO_HOI') return 'CO_HOI';
  if (k === 'XUAT_PHIEU_TEST') return 'PHIEU_TEST';
  if (k.startsWith('GOP_VAO')) return 'GOP';
  return null;
}

export type DauVao = {
  truyVet: Dong[];
  /** Các dòng hàm trả, đã gộp mọi trang, tách theo loại. */
  coHoi: Record<string, unknown>[];
  phieuTest: Record<string, unknown>[];
  salt: string;
};

export function doiSoat(v: DauVao): Lech[] {
  const lech: Lech[] = [];
  const them = (x: Partial<Lech> & Pick<Lech, 'loai'>): void => {
    lech.push({
      ban_ghi: '',
      ref: '',
      sdt_4: '',
      truong: '',
      gia_tri_goc: '',
      gia_tri_staging: '',
      nguon_tab: '',
      nguon_dong: '',
      ...x,
    });
  };

  // 1. Kỳ vọng từ TRUY_VET.
  const kyVong = new Map<string, KyVong>();
  const dichGop: Dong[] = [];
  for (const d of v.truyVet) {
    const loai = loaiKetQua(d.ket_qua ?? '');
    if (loai === null) continue;
    if (loai === 'GOP') {
      dichGop.push(d);
      continue;
    }
    const lr = d.legacy_ref_dich ?? '';
    const h = bamRef(v.salt, lr);
    const key = `${loai}:${h}`;
    if (kyVong.has(key)) {
      them({
        loai: 'TRUNG_O_GOC',
        ban_ghi: loai,
        ref: h.slice(0, 10),
        sdt_4: bon(lr),
        nguon_tab: d.tab ?? '',
        nguon_dong: d.so_dong_nguon ?? d._dong ?? '',
      });
      continue;
    }
    kyVong.set(key, { ban_ghi: loai, ref: h, sdt_4: bon(lr), dong: d });
  }
  // Dòng gộp phải trỏ về một cơ hội/phiếu test có xuất.
  for (const d of dichGop) {
    const lr = d.legacy_ref_dich ?? '';
    const h = bamRef(v.salt, lr);
    if (!kyVong.has(`CO_HOI:${h}`) && !kyVong.has(`PHIEU_TEST:${h}`)) {
      them({
        loai: 'GOP_VAO_KHONG_CO_DICH',
        ref: h.slice(0, 10),
        sdt_4: bon(lr),
        nguon_tab: d.tab ?? '',
        nguon_dong: d.so_dong_nguon ?? d._dong ?? '',
      });
    }
  }

  // 2. Thực tế ở staging.
  const thucTe = new Map<string, Record<string, unknown>>();
  const nap = (ban: BanGhi, rows: Record<string, unknown>[]): void => {
    for (const r of rows) {
      const h = chu(r.ref_hash);
      const key = `${ban}:${h}`;
      if (thucTe.has(key)) {
        them({
          loai: 'TRUNG_O_STAGING',
          ban_ghi: ban,
          ref: h.slice(0, 10),
          sdt_4: chu(r.sdt_4),
        });
        continue;
      }
      thucTe.set(key, r);
    }
  };
  nap('CO_HOI', v.coHoi);
  nap('PHIEU_TEST', v.phieuTest);

  // 3. So từng dòng.
  for (const [key, kv] of kyVong) {
    const tt = thucTe.get(key);
    const vi = {
      nguon_tab: kv.dong.tab ?? '',
      nguon_dong: kv.dong.so_dong_nguon ?? kv.dong._dong ?? '',
    };
    if (!tt) {
      them({
        loai: 'THIEU_O_STAGING',
        ban_ghi: kv.ban_ghi,
        ref: kv.ref.slice(0, 10),
        sdt_4: kv.sdt_4,
        ...vi,
      });
      continue;
    }
    for (const t of TRUONG_SO[kv.ban_ghi]) {
      const goc = chuanSo(t, kv.dong[t]);
      if (goc === '') continue; // TRUY_VET không nêu kỳ vọng cho trường này
      const stg = chuanSo(t, tt[t]);
      if (goc !== stg) {
        them({
          loai: 'SAI_TRUONG',
          ban_ghi: kv.ban_ghi,
          ref: kv.ref.slice(0, 10),
          sdt_4: kv.sdt_4,
          truong: t,
          gia_tri_goc: goc,
          gia_tri_staging: stg,
          ...vi,
        });
      }
    }
  }
  for (const [key, tt] of thucTe) {
    if (!kyVong.has(key)) {
      const ban = key.startsWith('CO_HOI:') ? 'CO_HOI' : 'PHIEU_TEST';
      them({
        loai: 'THUA_O_STAGING',
        ban_ghi: ban,
        ref: chu(tt.ref_hash).slice(0, 10),
        sdt_4: chu(tt.sdt_4),
      });
    }
  }

  // 4. Tổng kiểm: đếm theo trường; chỉ ghi nhóm lệch số lượng.
  for (const ban of ['CO_HOI', 'PHIEU_TEST'] as const) {
    for (const t of TRUONG_DEM[ban]) {
      const dem = (
        lay: (x: { goc?: Dong; tt?: Record<string, unknown> }) => string,
      ): Map<string, [number, number]> => {
        const m = new Map<string, [number, number]>();
        for (const kv of kyVong.values()) {
          if (kv.ban_ghi !== ban) continue;
          const k = lay({ goc: kv.dong });
          if (k === '') continue;
          const c = m.get(k) ?? [0, 0];
          c[0] += 1;
          m.set(k, c);
        }
        for (const [key, tt] of thucTe) {
          if (!key.startsWith(`${ban}:`)) continue;
          const k = lay({ tt });
          if (k === '') continue;
          const c = m.get(k) ?? [0, 0];
          c[1] += 1;
          m.set(k, c);
        }
        return m;
      };
      const m = dem((x) => chuanSo(t, x.goc ? x.goc[t] : x.tt?.[t]));
      for (const [k, [a, b]] of [...m].sort((p, q) => p[0].localeCompare(q[0]))) {
        if (a !== b)
          them({
            loai: 'TONG_KIEM',
            ban_ghi: ban,
            truong: `${t}=${k}`,
            gia_tri_goc: String(a),
            gia_tri_staging: String(b),
          });
      }
    }
  }
  return lech;
}

export const COT_LECH: (keyof Lech)[] = [
  'loai',
  'ban_ghi',
  'ref',
  'sdt_4',
  'truong',
  'gia_tri_goc',
  'gia_tri_staging',
  'nguon_tab',
  'nguon_dong',
];

/** CSV của bảng lệch (không chứa SĐT, tên). */
export function lechRaCsv(lech: Lech[]): string {
  const q = (s: string): string => (/[",;\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s);
  return (
    [COT_LECH.join(','), ...lech.map((l) => COT_LECH.map((c) => q(l[c])).join(','))].join('\n') +
    '\n'
  );
}

export function tomTat(lech: Lech[]): Record<string, number> {
  const t: Record<string, number> = {};
  for (const l of lech) t[l.loai] = (t[l.loai] ?? 0) + 1;
  return t;
}

/** Gộp các dạng JSON hàm trả về một danh sách dòng. */
export function gomDong(j: unknown): Record<string, unknown>[] {
  if (Array.isArray(j)) {
    return j.flatMap((x: unknown) =>
      x && typeof x === 'object' && 'rows' in x ? gomDong(x.rows) : [x as Record<string, unknown>],
    );
  }
  if (j && typeof j === 'object' && 'rows' in j) return gomDong(j.rows);
  return [];
}
