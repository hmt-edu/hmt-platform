// Đối soát TỪNG DÒNG dữ liệu nạp (16.7, mig 935): chuẩn hoá + băm Y HỆT app.legacy_canon, app.legacy_hash ở DB,
// rồi so từng mã cũ, từng trường với kết quả app.legacy_row_fingerprints. Chỉ có mã băm và TÊN trường; không in giá trị gốc.
import { createHash } from 'node:crypto';
import type { Dong } from './doc-bang.ts';

export type KieuChuan = 'chu' | 'sdt' | 'ngay' | 'so' | 'nam';
export type LoaiDoiSoat = 'hoc_sinh' | 'lop' | 'ghi_danh' | 'co_hoi';
export const LOAI_DOI_SOAT: LoaiDoiSoat[] = ['hoc_sinh', 'lop', 'ghi_danh', 'co_hoi'];

/** Tab của file nạp NAP_*.xlsx cho từng loại. */
export const TAB_NAP: Record<LoaiDoiSoat, string> = {
  hoc_sinh: '02_HOCSINH',
  lop: '03_LOP',
  ghi_danh: '04_GHIDANH',
  co_hoi: 'CO_HOI',
};

const SO_LE_TOI_DA = 6; // allow-number: 6 chữ số lẻ, cùng app.legacy_canon

/** Bỏ dấu tiếng Việt, chữ thường, gộp khoảng trắng: như app.normalize_person_name (unaccent + lower). */
function gapChu(v: string): string {
  return v
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'D')
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .trim();
}

/** Làm tròn và bỏ số 0 thừa như trim_scale(round(x, 6)) của Postgres (làm tròn nửa lên, xa số 0). */
function chuanSo(v: string): string {
  const neg = v.startsWith('-');
  const [nguyen = '0', le = ''] = (neg ? v.slice(1) : v).split('.');
  let digits = (nguyen + (le + '0'.repeat(SO_LE_TOI_DA + 1)).slice(0, SO_LE_TOI_DA + 1)).replace(
    /^0+(?=\d)/,
    '',
  );
  const tron = Number(digits.at(-1)) >= 5; // allow-number: chữ số làm tròn nửa lên
  digits = digits.slice(0, -1);
  let n = BigInt(digits || '0') + (tron ? 1n : 0n);
  const chia = 10n ** BigInt(SO_LE_TOI_DA);
  const phanNguyen = n / chia;
  n %= chia;
  const phanLe = n.toString().padStart(SO_LE_TOI_DA, '0').replace(/0+$/, '');
  const out = phanLe ? `${phanNguyen}.${phanLe}` : `${phanNguyen}`;
  return neg && out !== '0' ? `-${out}` : out;
}

/** Chuẩn hoá một giá trị theo kiểu; Y HỆT app.legacy_canon (mig 935). Trống trả null. */
export function chuanHoa(kieu: KieuChuan, giaTri: string | null | undefined): string | null {
  const v = (giaTri ?? '').trim();
  if (v === '') return null;
  if (kieu === 'sdt') {
    const d = v.replace(/[^0-9]/g, '');
    if (/^84[0-9]{9}$/.test(d)) return `0${d.slice(2)}`;
    if (/^[0-9]{9}$/.test(d)) return `0${d}`;
    return d === '' ? null : d;
  }
  if (kieu === 'ngay') return /^[0-9]{4}-[0-9]{2}-[0-9]{2}/.exec(v)?.[0] ?? null;
  if (kieu === 'nam') return /[0-9]{4}/.exec(v)?.[0] ?? null;
  if (kieu === 'so') {
    const s = v.replace(/,/g, '.');
    if (/^-?[0-9]+(\.[0-9]+)?$/.test(s)) return chuanSo(s);
  }
  const g = gapChu(v);
  return g === '' ? null : g;
}

/** sha256(muối | trường | giá trị đã chuẩn hoá), hex thường; như app.legacy_hash. */
export function bam(muoi: string, truong: string, chuan: string | null): string | null {
  if (chuan === null) return null;
  return createHash('sha256').update(`${muoi}|${truong}|${chuan}`, 'utf8').digest('hex');
}

/** Một trường của file: kiểu chuẩn hoá và cách lấy giá trị từ dòng. */
// boQuaKhiTrong: ô file trống thì hệ thống tự điền khi nạp (ví dụ ngày khai giảng = ngày chốt số dư): không so.
type Truong = {
  ten: string;
  kieu: KieuChuan;
  lay: (d: Dong) => string | null;
  boQuaKhiTrong?: boolean;
};

const o = (cot: string) => (d: Dong) => d[cot] ?? null;

/** Mở hay đóng, như mig 927 đọc cột tinh_trang. */
function nhomTrangThaiLop(v: string | undefined): string | null {
  const g = gapChu(v ?? '');
  if (['da dong', 'dong', 'dong lop', 'ket thuc', 'da ket thuc', 'huy', 'da huy'].includes(g))
    return 'dong';
  return g === '' ? null : 'mo';
}
const laLopRieng = (d: Dong) => gapChu(d.loai_lop ?? '').includes('rieng');

/** Danh sách em và năm sinh: tách «;», bỏ tên trống như mig 909, nối lại theo vị trí. */
function emCuaCoHoi(d: Dong): { ten: string | null; nam: string | null } {
  const ten = (d.danh_sach_em ?? '')
    .split(';')
    .map((x) => x.trim())
    .filter((x) => x !== '');
  if (ten.length === 0) return { ten: null, nam: null };
  const nam = (d.nam_sinh ?? '').split(';').map((x) => x.trim());
  return {
    ten: ten.map((x) => chuanHoa('chu', x) ?? '').join(';'),
    nam: ten.map((_, i) => nam[i] ?? '').join(';'),
  };
}

/** Trường so của từng loại; tên trường TRÙNG khoá jsonb của DB. */
export const TRUONG: Record<LoaiDoiSoat, Truong[]> = {
  hoc_sinh: [
    { ten: 'ho_ten', kieu: 'chu', lay: o('ho_ten') },
    { ten: 'nam_sinh', kieu: 'nam', lay: o('ngay_sinh') },
    { ten: 'khoi', kieu: 'so', lay: o('khoi') },
    { ten: 'sdt_ph', kieu: 'sdt', lay: o('sdt_ph') },
    { ten: 'ten_ph', kieu: 'chu', lay: o('ho_ten_ph') },
    { ten: 'co_so', kieu: 'chu', lay: o('co_so') },
  ],
  lop: [
    { ten: 'mon', kieu: 'chu', lay: o('mon') },
    { ten: 'khoi', kieu: 'so', lay: o('khoi') },
    { ten: 'loai', kieu: 'chu', lay: (d) => (laLopRieng(d) ? 'rieng' : 'nhom') },
    {
      ten: 'phan_loai',
      kieu: 'chu',
      lay: (d) => d.phan_loai?.trim() || (laLopRieng(d) ? 'CB' : null),
    },
    { ten: 'si_so_toi_da', kieu: 'so', lay: o('si_so_toi_da') },
    { ten: 'trang_thai', kieu: 'chu', lay: (d) => nhomTrangThaiLop(d.tinh_trang) },
    { ten: 'so_buoi_da_hoc', kieu: 'so', lay: (d) => d.so_buoi_da_hoc?.trim() || '0' },
    { ten: 'ngay_khai_giang', kieu: 'ngay', lay: o('ngay_khai_giang'), boQuaKhiTrong: true },
  ],
  ghi_danh: [
    { ten: 'ma_hs_cu', kieu: 'chu', lay: o('hoc_sinh_ma_cu') },
    { ten: 'ma_lop_cu', kieu: 'chu', lay: o('ma_lop_cu') },
    { ten: 'trang_thai', kieu: 'chu', lay: (d) => d.tinh_trang_moi?.trim() || 'CHO_XEP_LOP' },
    { ten: 'gio_con_lai', kieu: 'so', lay: o('gio_con_lai') },
    { ten: 'ngay_vao_lop', kieu: 'ngay', lay: o('ngay_vao_lop'), boQuaKhiTrong: true },
    { ten: 'so_du', kieu: 'so', lay: o('hoc_phi_con_du_dong') },
  ],
  co_hoi: [
    { ten: 'ngay_tao', kieu: 'ngay', lay: o('ngay_tao') },
    { ten: 'co_so', kieu: 'chu', lay: o('co_so') },
    { ten: 'nguon_goc', kieu: 'chu', lay: o('nguon_goc') },
    { ten: 'nguon', kieu: 'chu', lay: o('nguon') },
    { ten: 'medium', kieu: 'chu', lay: o('medium') },
    { ten: 'giai_doan', kieu: 'chu', lay: o('giai_doan') },
    { ten: 'nhom_con', kieu: 'chu', lay: o('nhom_con') },
    { ten: 'nguoi_phu_trach', kieu: 'chu', lay: o('nguoi_phu_trach') },
    { ten: 'sdt_ph', kieu: 'sdt', lay: o('sdt_ph') },
    { ten: 'ten_hs', kieu: 'chu', lay: (d) => emCuaCoHoi(d).ten },
    { ten: 'nam_sinh', kieu: 'chu', lay: (d) => emCuaCoHoi(d).nam },
    { ten: 'ngay_chot', kieu: 'ngay', lay: o('ngay_chot_don_sheet') },
  ],
};

/** Tab 02_HOCSINH không có tên phụ huynh: ghép từ 01_PHUHUYNH theo SĐT (chính hoặc thứ hai), như hàm nạp nối phụ huynh. */
export function ghepTenPhuHuynh(hocSinh: Dong[], phuHuynh: Dong[]): Dong[] {
  const ten = new Map<string, string>();
  for (const p of phuHuynh) {
    for (const cot of ['sdt', 'sdt_2']) {
      const sdt = chuanHoa('sdt', p[cot]);
      if (sdt && !ten.has(sdt)) ten.set(sdt, p.ho_ten ?? '');
    }
  }
  return hocSinh.map((h) => ({ ...h, ho_ten_ph: ten.get(chuanHoa('sdt', h.sdt_ph) ?? '') ?? '' }));
}

/** Mã cũ của dòng file, như app.import_* đặt legacy_ref. */
export function maCuCuaDong(loai: LoaiDoiSoat, d: Dong): string | null {
  const t = (k: string) => (d[k] ?? '').trim().replace(/\s+/g, ' ') || null;
  if (loai === 'lop') return t('ma_lop_cu');
  if (loai === 'ghi_danh') {
    const hs = t('hoc_sinh_ma_cu');
    const lop = t('ma_lop_cu');
    return t('ma_ghi_danh_cu') ?? (hs && lop ? `${hs}|${lop}` : null);
  }
  return t('ma_cu');
}

export type DongDb = { ref: string; h: Record<string, string[]> };
export type KetQua = 'KHỚP' | 'THIẾU TRÊN STAGING' | 'THỪA TRÊN STAGING' | 'LỆCH';
export type DongKetQua = {
  ref: string; // mã băm mã cũ (không phải mã cũ)
  loai: LoaiDoiSoat;
  ket_qua: KetQua;
  truong_lech: string[];
};

/** So file với DB: mỗi mã cũ một dòng kết quả. File khớp một trường khi mã băm của nó nằm trong mảng chấp nhận của DB. */
export function soTungDong(
  loai: LoaiDoiSoat,
  dongFile: Dong[],
  dongDb: DongDb[],
  muoi: string,
  coSo?: string,
): DongKetQua[] {
  const db = new Map(dongDb.map((r) => [r.ref, r.h]));
  const daGap = new Set<string>();
  const out: DongKetQua[] = [];
  for (const d of dongFile) {
    // Tab không có cột co_so (04_GHIDANH): file nạp đã tách theo cơ sở, không lọc.
    if (coSo && d.co_so?.trim() && d.co_so.trim().toUpperCase() !== coSo.toUpperCase()) continue;
    const ma = maCuCuaDong(loai, d);
    if (!ma) continue;
    const ref = bam(muoi, 'ref', ma) as string;
    if (daGap.has(ref)) continue;
    daGap.add(ref);
    const h = db.get(ref);
    if (!h) {
      out.push({ ref, loai, ket_qua: 'THIẾU TRÊN STAGING', truong_lech: [] });
      continue;
    }
    const lech: string[] = [];
    for (const t of TRUONG[loai]) {
      const chuan = chuanHoa(t.kieu, t.lay(d));
      if (chuan === null && t.boQuaKhiTrong) continue;
      const giaTri = bam(muoi, t.ten, chuan);
      const chapNhan = h[t.ten] ?? [];
      const khop = giaTri === null ? chapNhan.length === 0 : chapNhan.includes(giaTri);
      if (!khop) lech.push(t.ten);
    }
    out.push({ ref, loai, ket_qua: lech.length ? 'LỆCH' : 'KHỚP', truong_lech: lech });
  }
  for (const r of dongDb) {
    if (!daGap.has(r.ref))
      out.push({ ref: r.ref, loai, ket_qua: 'THỪA TRÊN STAGING', truong_lech: [] });
  }
  return out;
}

/** CSV kết quả: ref (băm), loại, kết quả, tên trường lệch. Không có giá trị gốc. */
export function thanhCsv(dong: DongKetQua[]): string {
  const dau = 'ma_cu_bam,loai,ket_qua,truong_lech';
  return (
    [dau, ...dong.map((r) => `${r.ref},${r.loai},${r.ket_qua},${r.truong_lech.join(';')}`)].join(
      '\n',
    ) + '\n'
  );
}
