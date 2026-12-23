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

/**
 * Hợp đồng TRUY_VET (Apps Script Gom.gs, #1287, đã gộp): cột kỳ vọng và cách ghép với cột hàm 870 trả.
 * `cot` = cột TRUY_VET; `ung` = các cột của hàm (mã, tên, tên đăng nhập cũ…): khớp khi MỘT trong chúng khớp.
 */
type Truong = {
  ten: string;
  cot: string;
  ung: string[];
  kieu?: 'ngay' | 'diem' | 'trang_thai' | 'ten';
};
export const TRUONG_CO_HOI: Truong[] = [
  { ten: 'giai_doan', cot: 'giai_doan', ung: ['giai_doan', 'giai_doan_ten'] },
  { ten: 'nhom_con', cot: 'nhom_con', ung: ['nhom_con', 'nhom_con_ten'] },
  {
    ten: 'nguoi_phu_trach',
    cot: 'nguoi_phu_trach',
    ung: ['nguoi_phu_trach', 'nguoi_phu_trach_cu'],
  },
  { ten: 'nguon_source', cot: 'nguon_source', ung: ['loai_nguon_ten', 'loai_nguon'], kieu: 'ten' },
  { ten: 'nguon_channel', cot: 'nguon_channel', ung: ['nguon_ten', 'nguon'], kieu: 'ten' },
  { ten: 'nguon_medium', cot: 'nguon_medium', ung: ['kenh_ten', 'kenh'], kieu: 'ten' },
  { ten: 'hinh_thuc_hoc', cot: 'hinh_thuc_hoc', ung: ['hinh_thuc_hoc', 'hinh_thuc_hoc_ten'] },
  { ten: 'ngay_chot_l8d', cot: 'ngay_chot_l8d', ung: ['ngay_chot_l8d'], kieu: 'ngay' },
];
export const TRUONG_PHIEU: Truong[] = [
  { ten: 'ngay_test', cot: 'ngay_test', ung: ['ngay_test'], kieu: 'ngay' },
  {
    ten: 'trang_thai',
    cot: 'trang_thai',
    ung: ['trang_thai_ten', 'trang_thai'],
    kieu: 'trang_thai',
  },
  { ten: 'diem', cot: 'diem', ung: ['diem'], kieu: 'diem' },
];
/** Cột hàm trả mà TRUY_VET không có: công cụ KHÔNG so và nói rõ trong biên bản. */
export const COT_KHONG_SO = ['gio_test', 'gv_cham', 'hinh_thuc_test', 'cap_de', 'ly_do_huy'];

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

/** Bỏ dấu, hoa thường, khoảng trắng thừa (chữ «đ» cũng về «d»). */
export function gap(s: string): string {
  return s
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/đ/gi, 'd')
    .replace(/\s+/g, ' ')
    .trim()
    .toLowerCase();
}

/** Nhóm trạng thái phiếu theo cùng luật hàm nạp (815): tên ở Sheet và tên danh mục khác chữ nhưng cùng nhóm. */
export function nhomTrangThai(ten: string): string {
  const k = gap(ten);
  if (k === '') return '';
  if (k.startsWith('hoan thanh')) return 'HOAN_THANH';
  if (k.startsWith('cho gv') || k.startsWith('cho giao vien')) return 'CHO_CHAM';
  if (k.startsWith('huy') || k.startsWith('da huy')) return 'HUY';
  if (k.startsWith('nhap')) return 'NHAP';
  if (k.startsWith('dang test')) return 'DANG_TEST';
  return k;
}

/** Hai giá trị cùng nghĩa? Mỗi kiểu có cách so riêng; trống ở gốc thì không so (xử lý ở chỗ gọi). */
export function khopGiaTri(kieu: Truong['kieu'], goc: string, stg: string): boolean {
  if (kieu === 'ngay') return goc.slice(0, 10) === stg.slice(0, 10);
  if (kieu === 'diem') {
    const a = Number(goc.replace(',', '.'));
    const b = Number(stg.replace(',', '.'));
    return Number.isFinite(a) && Number.isFinite(b)
      ? Math.abs(a - b) < 0.005
      : gap(goc) === gap(stg);
  }
  if (kieu === 'trang_thai') return nhomTrangThai(goc) === nhomTrangThai(stg);
  const a = gap(goc);
  const b = gap(stg);
  if (a === b) return true;
  if (kieu === 'ten') {
    // Tên kênh ở Sheet có thể ghi «Facebook Ads: Inbox», danh mục ghi «Inbox» (hoặc ngược lại).
    const hau = (x: string): string => x.split(':').pop()?.trim() ?? x;
    return hau(a) === hau(b);
  }
  return false;
}

/** Trường khớp nếu MỘT trong các cột ứng của hàm khớp (mã hoặc tên). Trả giá trị staging đầu tiên không trống để in. */
function soTruong(
  t: Truong,
  goc: string,
  tt: Record<string, unknown>,
): { khop: boolean; stg: string } {
  const cu = t.ung.map((c) => chu(tt[c])).filter((x) => x !== '');
  return { khop: cu.some((x) => khopGiaTri(t.kieu, goc, x)), stg: cu[0] ?? '' };
}

type KyVong = { ban_ghi: BanGhi; ref: string; sdt_4: string; dong: Dong; khoa: string };

export type DauVao = {
  truyVet: Dong[];
  /** Các dòng hàm trả, đã gộp mọi trang, tách theo loại. */
  coHoi: Record<string, unknown>[];
  phieuTest: Record<string, unknown>[];
  salt: string;
};

export type KetQua = { lech: Lech[]; khongSo: string[] };

export function doiSoat(v: DauVao): KetQua {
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
  const viTri = (d: Dong): Pick<Lech, 'nguon_tab' | 'nguon_dong'> => ({
    nguon_tab: d.tab ?? '',
    nguon_dong: d.so_dong_nguon ?? d._dong ?? '',
  });

  // 1. Kỳ vọng từ TRUY_VET. Cơ hội: dòng XUAT_CO_HOI, hoặc dòng XUAT_PHIEU_TEST có giai_doan (dòng Hẹn test đại diện cơ hội; khoá = khoa, tức SĐT).
  const kyVong = new Map<string, KyVong>();
  const dichGop: Dong[] = [];
  const dat = (ban: BanGhi, lr: string, d: Dong): void => {
    const h = bamRef(v.salt, lr);
    const key = `${ban}:${h}`;
    if (kyVong.has(key)) {
      them({ loai: 'TRUNG_O_GOC', ban_ghi: ban, ref: h.slice(0, 10), sdt_4: bon(lr), ...viTri(d) });
      return;
    }
    kyVong.set(key, { ban_ghi: ban, ref: h, sdt_4: bon(lr), dong: d, khoa: d.khoa ?? lr });
  };
  for (const d of v.truyVet) {
    const k = (d.ket_qua ?? '').trim().toUpperCase();
    if (k === 'XUAT_CO_HOI') dat('CO_HOI', d.legacy_ref_dich ?? d.khoa ?? '', d);
    else if (k === 'XUAT_PHIEU_TEST') {
      dat('PHIEU_TEST', d.legacy_ref_dich ?? '', d);
      if ((d.giai_doan ?? '').trim() !== '') dat('CO_HOI', d.khoa ?? '', d);
    } else if (k.startsWith('GOP_VAO')) {
      dichGop.push(d);
      // Dòng đại diện của cơ hội là bản trùng của phiếu: cột kỳ vọng cơ hội nằm ở dòng GOP_VAO này (Code A, 14/12 03:01).
      if ((d.giai_doan ?? '').trim() !== '') dat('CO_HOI', d.khoa ?? '', d);
    }
  }
  // Dòng gộp phải trỏ về một cơ hội (SĐT) hoặc một phiếu (phiếu trùng cùng em cùng ngày) có xuất.
  for (const d of dichGop) {
    const lr = d.legacy_ref_dich ?? '';
    const h = bamRef(v.salt, lr);
    if (!kyVong.has(`CO_HOI:${h}`) && !kyVong.has(`PHIEU_TEST:${h}`)) {
      them({ loai: 'GOP_VAO_KHONG_CO_DICH', ref: h.slice(0, 10), sdt_4: bon(lr), ...viTri(d) });
    }
  }

  // 2. Thực tế ở staging.
  const thucTe = new Map<string, Record<string, unknown>>();
  const nap = (ban: BanGhi, rows: Record<string, unknown>[]): void => {
    for (const r of rows) {
      const h = chu(r.ref_hash);
      const key = `${ban}:${h}`;
      if (thucTe.has(key)) {
        them({ loai: 'TRUNG_O_STAGING', ban_ghi: ban, ref: h.slice(0, 10), sdt_4: chu(r.sdt_4) });
        continue;
      }
      thucTe.set(key, r);
    }
  };
  nap('CO_HOI', v.coHoi);
  nap('PHIEU_TEST', v.phieuTest);

  // 3. So từng dòng; chỉ so trường mà TRUY_VET nêu kỳ vọng (không trống). Ghi lại cặp đã khớp trường để tổng kiểm đếm theo nhãn của gốc.
  const khopTruong = new Map<string, string>(); // `${key}|${trường}` → nhãn gốc đã chuẩn
  for (const [key, kv] of kyVong) {
    const tt = thucTe.get(key);
    if (!tt) {
      them({
        loai: 'THIEU_O_STAGING',
        ban_ghi: kv.ban_ghi,
        ref: kv.ref.slice(0, 10),
        sdt_4: kv.sdt_4,
        ...viTri(kv.dong),
      });
      continue;
    }
    for (const t of kv.ban_ghi === 'CO_HOI' ? TRUONG_CO_HOI : TRUONG_PHIEU) {
      const goc = (kv.dong[t.cot] ?? '').trim();
      if (goc === '') continue;
      const r = soTruong(t, goc, tt);
      if (r.khop) khopTruong.set(`${key}|${t.ten}`, goc);
      else {
        them({
          loai: 'SAI_TRUONG',
          ban_ghi: kv.ban_ghi,
          ref: kv.ref.slice(0, 10),
          sdt_4: kv.sdt_4,
          truong: t.ten,
          gia_tri_goc: goc,
          gia_tri_staging: r.stg,
          ...viTri(kv.dong),
        });
      }
    }
    // Phiếu phải gắn đúng cơ hội (khoá cơ hội = khoa = SĐT).
    if (kv.ban_ghi === 'PHIEU_TEST') {
      const coHoi = chu(tt.co_hoi_ref_hash);
      if (coHoi !== '' && coHoi !== bamRef(v.salt, kv.khoa)) {
        them({
          loai: 'SAI_TRUONG',
          ban_ghi: 'PHIEU_TEST',
          ref: kv.ref.slice(0, 10),
          sdt_4: kv.sdt_4,
          truong: 'co_hoi',
          gia_tri_goc: 'theo khoa',
          gia_tri_staging: 'cơ hội khác',
          ...viTri(kv.dong),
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

  // 4. Tổng kiểm: đếm theo trường; nhãn ở staging lấy theo nhãn của gốc khi trường đã khớp (khác chữ mà cùng nghĩa không tính lệch).
  const dem: { ban: BanGhi; t: Truong }[] = [
    ...['giai_doan', 'nhom_con', 'nguoi_phu_trach'].map((n) => ({
      ban: 'CO_HOI' as const,
      t: TRUONG_CO_HOI.find((x) => x.ten === n) as Truong,
    })),
    { ban: 'PHIEU_TEST', t: TRUONG_PHIEU.find((x) => x.ten === 'trang_thai') as Truong },
  ];
  const nhan = (t: Truong, x: string): string =>
    t.kieu === 'trang_thai' ? nhomTrangThai(x) : gap(x).toUpperCase();
  for (const { ban, t } of dem) {
    const m = new Map<string, [number, number]>();
    const cong = (k: string, i: 0 | 1): void => {
      if (k === '') return;
      const c = m.get(k) ?? [0, 0];
      c[i] += 1;
      m.set(k, c);
    };
    for (const kv of kyVong.values())
      if (kv.ban_ghi === ban) cong(nhan(t, kv.dong[t.cot] ?? ''), 0);
    for (const [key, tt] of thucTe) {
      if (!key.startsWith(`${ban}:`)) continue;
      const g = khopTruong.get(`${key}|${t.ten}`);
      const cu = t.ung.map((c) => chu(tt[c])).find((x) => x !== '') ?? '';
      cong(nhan(t, g ?? cu), 1);
    }
    for (const [k, [a, b]] of [...m].sort((p, q) => p[0].localeCompare(q[0]))) {
      if (a !== b)
        them({
          loai: 'TONG_KIEM',
          ban_ghi: ban,
          truong: `${t.ten}=${k}`,
          gia_tri_goc: String(a),
          gia_tri_staging: String(b),
        });
    }
  }
  const khongSo = [...new Set(COT_KHONG_SO)];
  return { lech, khongSo };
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

/** Dòng báo trong biên bản: cột hàm có mà TRUY_VET không có thì KHÔNG so (không bỏ qua lặng lẽ). */
export function dongKhongSo(khongSo: string[]): string {
  return `KHÔNG SO: các cột ${khongSo.join(', ')} (TRUY_VET không có cột kỳ vọng).`;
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
