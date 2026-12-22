// Đối soát TỪNG DÒNG dữ liệu nạp (16.7, mig 935; doanh_so mig 941): chuẩn hoá + băm Y HỆT app.legacy_canon, app.legacy_hash ở DB,
// rồi so từng mã cũ, từng trường với kết quả app.legacy_row_fingerprints. Chỉ có mã băm và TÊN trường; không in giá trị gốc.
import { createHash } from 'node:crypto';
import type { Dong } from './doc-bang.ts';

export type KieuChuan = 'chu' | 'ten' | 'sdt' | 'ngay' | 'so' | 'nam';
export type LoaiDoiSoat =
  'phu_huynh' | 'hoc_sinh' | 'lop' | 'ghi_danh' | 'so_du' | 'co_hoi' | 'doanh_so';
// Mig 985: thêm phu_huynh (01_PHUHUYNH), so_du (09_SODU).
export const LOAI_DOI_SOAT: LoaiDoiSoat[] = [
  'phu_huynh',
  'hoc_sinh',
  'lop',
  'ghi_danh',
  'so_du',
  'co_hoi',
  'doanh_so',
];

/** Tab của file nạp NAP_*.xlsx cho từng loại. */
export const TAB_NAP: Record<LoaiDoiSoat, string> = {
  phu_huynh: '01_PHUHUYNH',
  hoc_sinh: '02_HOCSINH',
  so_du: '09_SODU',
  lop: '03_LOP',
  ghi_danh: '04_GHIDANH',
  co_hoi: 'CO_HOI',
  // Doanh số lịch sử (mig 934, 941): tệp riêng truyền bằng --doanh-so (cột như app.import_legacy_revenue); nằm chung file nạp thì tab này.
  doanh_so: 'DOANH_SO',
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
  // Họ tên GIỮ DẤU (Chat 12:18): sai dấu phải ra LỆCH.
  if (kieu === 'ten') {
    const t = v.normalize('NFC').toLowerCase().replace(/\s+/g, ' ').trim();
    return t === '' ? null : t;
  }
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
  // false khi bộ đọc không hiểu ô file (lịch học sai dạng): trường đó CHƯA SO ĐƯỢC, không tính KHỚP.
  docDuoc?: (d: Dong) => boolean;
  // true khi giá trị so KHÔNG lấy từ ô file mà thay bằng giá trị hàm nạp tự ghi (ô trống → 0, KHAC…).
  // Chat 23:05: khác DB thì vẫn LỆCH; giống thì CHƯA SO ĐƯỢC, không tính KHỚP.
  macDinh?: (d: Dong) => boolean;
};

const o = (cot: string) => (d: Dong) => d[cot] ?? null;
/** Ô file trống (sau khi bỏ khoảng trắng). */
const trong = (cot: string) => (d: Dong) => (d[cot] ?? '').trim() === '';

/**
 * Mở hay đóng theo cột tinh_trang. Q-127 (anh 15:44 22/12): «Đóng» trên Sheet là ngừng tuyển, lớp vẫn chạy → nhóm mở.
 * Chỉ «Đã đóng», «Kết thúc», «Huỷ» (lớp hết thật) là đóng. Mig 966: lớp riêng đã kết thúc nạp ở Đã đóng (DB cũng ra «dong»), không lịch.
 */
function nhomTrangThaiLop(v: string | undefined): string | null {
  const g = gapChu(v ?? '');
  if (['da dong', 'ket thuc', 'da ket thuc', 'huy', 'da huy'].includes(g)) return 'dong';
  return g === '' ? null : 'mo';
}
const laLopRieng = (d: Dong) => gapChu(d.loai_lop ?? '').includes('rieng');
/** Ghi danh hai lớp Đại/Hình (mig 959): có ma_lop_cu_2. DB gộp hai nửa về một dòng (mig 985). */
const laCapDaiHinh = (d: Dong) => (d.ma_lop_cu_2 ?? '').trim() !== '';
const laDung = (d: Dong) => gapChu(d.tinh_trang_moi ?? '') === 'dung';

const LICH_MOT_KHUNG =
  /^(?:th[ứu]\s*([2-7])|(?:ch[ủu]\s*nh[ậa]t|cn))\s*\(\s*([0-9]{1,2})h([0-9]{2})\s*-\s*([0-9]{1,2})h([0-9]{2})\s*\)$/i;
const GIO_TOI_DA = 23; // allow-number: giờ lớn nhất của một ngày, như app.import_parse_schedule
const PHUT_TOI_DA = 59; // allow-number: phút lớn nhất
const CHU_NHAT = 7; // allow-number: Chủ nhật là thứ 7 theo ISO
const hai = (n: string) => n.padStart(2, '0'); // allow-number: độ rộng 2 chữ số của giờ

/**
 * Lịch học dạng chuẩn «thứ HH:MM-HH:MM» (thứ ISO), sắp theo thứ rồi giờ, nối «;»; cùng dạng DB dựng từ app.class_slot.
 * Đọc theo đúng mẫu app.import_parse_schedule (mig 105). Ô trống: '' (lớp riêng không lịch). Không đọc được: null.
 */
export function docLich(v: string | undefined): string | null {
  const t = (v ?? '').trim();
  if (t === '') return '';
  const khung: [number, string, string][] = [];
  for (const phan of t.split(';')) {
    const m = LICH_MOT_KHUNG.exec(phan.trim());
    if (!m) return null;
    const [, thu, h1 = '', p1 = '', h2 = '', p2 = ''] = m;
    if (
      Number(h1) > GIO_TOI_DA ||
      Number(h2) > GIO_TOI_DA ||
      Number(p1) > PHUT_TOI_DA ||
      Number(p2) > PHUT_TOI_DA
    )
      return null;
    khung.push([thu ? Number(thu) - 1 : CHU_NHAT, `${hai(h1)}:${p1}`, `${hai(h2)}:${p2}`]);
  }
  khung.sort((a, b) => a[0] - b[0] || a[1].localeCompare(b[1]) || a[2].localeCompare(b[2]));
  return khung.map(([w, a, b]) => `${w} ${a}-${b}`).join(';');
}

/** Danh sách em và năm sinh: tách «;», bỏ tên trống như mig 909, nối lại theo vị trí. */
function emCuaCoHoi(d: Dong): { ten: string | null; nam: string | null } {
  const ten = (d.danh_sach_em ?? '')
    .split(';')
    .map((x) => x.trim())
    .filter((x) => x !== '');
  if (ten.length === 0) return { ten: null, nam: null };
  const nam = (d.nam_sinh ?? '').split(';').map((x) => x.trim());
  return {
    ten: ten.map((x) => chuanHoa('ten', x) ?? '').join(';'),
    nam: ten.map((_, i) => nam[i] ?? '').join(';'),
  };
}

/** Trường so của từng loại; tên trường TRÙNG khoá jsonb của DB. */
export const TRUONG: Record<LoaiDoiSoat, Truong[]> = {
  // Mig 985. SĐT 2 trùng SĐT 1 thì hàm nạp bỏ (app.import_one_parent): so như ô trống.
  phu_huynh: [
    { ten: 'ho_ten', kieu: 'ten', lay: o('ho_ten') },
    { ten: 'sdt', kieu: 'sdt', lay: o('sdt') },
    {
      ten: 'sdt_2',
      kieu: 'sdt',
      lay: (d) => (chuanHoa('sdt', d.sdt_2) === chuanHoa('sdt', d.sdt) ? null : (d.sdt_2 ?? null)),
    },
    { ten: 'ho_ten_2', kieu: 'ten', lay: o('ho_ten_2') },
    { ten: 'dia_chi', kieu: 'ten', lay: o('dia_chi') },
    { ten: 'email', kieu: 'chu', lay: o('email') },
    { ten: 'co_so', kieu: 'chu', lay: o('co_so') },
  ],
  hoc_sinh: [
    { ten: 'ho_ten', kieu: 'ten', lay: o('ho_ten') },
    { ten: 'nam_sinh', kieu: 'nam', lay: o('ngay_sinh') },
    { ten: 'khoi', kieu: 'so', lay: o('khoi') },
    { ten: 'sdt_ph', kieu: 'sdt', lay: o('sdt_ph') },
    { ten: 'ten_ph', kieu: 'ten', lay: o('ho_ten_ph') },
    { ten: 'co_so', kieu: 'chu', lay: o('co_so') },
    // Mig 985.
    { ten: 'ngay_sinh', kieu: 'ngay', lay: o('ngay_sinh') },
    { ten: 'gioi_tinh', kieu: 'chu', lay: o('gioi_tinh') },
    { ten: 'truong', kieu: 'ten', lay: o('truong') },
    { ten: 'ghi_chu', kieu: 'ten', lay: o('ghi_chu') },
  ],
  lop: [
    { ten: 'mon', kieu: 'chu', lay: o('mon') },
    { ten: 'khoi', kieu: 'so', lay: o('khoi') },
    { ten: 'loai', kieu: 'chu', lay: (d) => (laLopRieng(d) ? 'rieng' : 'nhom') },
    {
      ten: 'phan_loai',
      kieu: 'chu',
      lay: (d) => d.phan_loai?.trim() || (laLopRieng(d) ? 'CB' : null),
      macDinh: (d) => trong('phan_loai')(d) && laLopRieng(d),
    },
    { ten: 'si_so_toi_da', kieu: 'so', lay: o('si_so_toi_da') },
    { ten: 'trang_thai', kieu: 'chu', lay: (d) => nhomTrangThaiLop(d.tinh_trang) },
    {
      ten: 'so_buoi_da_hoc',
      kieu: 'so',
      lay: (d) => d.so_buoi_da_hoc?.trim() || '0',
      macDinh: trong('so_buoi_da_hoc'),
    },
    { ten: 'ngay_khai_giang', kieu: 'ngay', lay: o('ngay_khai_giang'), boQuaKhiTrong: true },
    {
      ten: 'lich_hoc',
      kieu: 'chu',
      // Mig 966: lớp riêng đã kết thúc nạp không lịch (không sinh buổi): so như ô trống.
      lay: (d) =>
        laLopRieng(d) && nhomTrangThaiLop(d.tinh_trang) === 'dong' ? '' : docLich(d.lich_hoc),
      docDuoc: (d) => docLich(d.lich_hoc) !== null,
      macDinh: (d) =>
        laLopRieng(d) && nhomTrangThaiLop(d.tinh_trang) === 'dong' && !trong('lich_hoc')(d),
    },
  ],
  ghi_danh: [
    { ten: 'ma_hs_cu', kieu: 'chu', lay: o('hoc_sinh_ma_cu') },
    { ten: 'ma_lop_cu', kieu: 'chu', lay: o('ma_lop_cu') },
    {
      ten: 'trang_thai',
      kieu: 'chu',
      lay: (d) => d.tinh_trang_moi?.trim() || 'CHO_XEP_LOP',
      macDinh: trong('tinh_trang_moi'),
    },
    { ten: 'gio_con_lai', kieu: 'so', lay: o('gio_con_lai') },
    // Chat 23:18: ghi danh Dừng so riêng giờ còn lại với dòng đối chiếu; gio_con_lai ở trên vẫn so giờ trên sổ
    // (hàm nạp không cấp giờ cho Dừng nên sổ ra 0: LỆCH gio_con_lai, khớp gio_con_lai_dung).
    {
      ten: 'gio_con_lai_dung',
      kieu: 'so',
      lay: (d) => (laDung(d) ? (d.gio_con_lai ?? null) : null),
    },
    { ten: 'ngay_vao_lop', kieu: 'ngay', lay: o('ngay_vao_lop'), boQuaKhiTrong: true },
    { ten: 'so_du', kieu: 'so', lay: o('hoc_phi_con_du_dong') },
    // Mig 985. Cặp Đại/Hình: DB cộng giờ và tiền hai nửa; lớp Hình ở ma_lop_cu_2; môn tách hai nửa nên không so.
    { ten: 'ma_lop_cu_2', kieu: 'chu', lay: o('ma_lop_cu_2') },
    // Chat 22:51: nửa Hình phải cùng tình trạng, ngày vào lớp với dòng file (file chỉ một dòng cho cả cặp).
    {
      ten: 'trang_thai_2',
      kieu: 'chu',
      lay: (d) => (laCapDaiHinh(d) ? d.tinh_trang_moi?.trim() || 'CHO_XEP_LOP' : null),
      macDinh: (d) => laCapDaiHinh(d) && trong('tinh_trang_moi')(d),
    },
    {
      ten: 'ngay_vao_lop_2',
      kieu: 'ngay',
      lay: (d) => (laCapDaiHinh(d) ? (d.ngay_vao_lop ?? null) : null),
      // Như ngay_vao_lop: ô trống mà DB có ngày thì CHƯA SO ĐƯỢC. Không phải cặp: DB cũng trống.
      boQuaKhiTrong: true,
    },
    { ten: 'gio_du_kien', kieu: 'so', lay: o('gio_du_kien') },
    { ten: 'gio_da_hoc', kieu: 'so', lay: o('gio_da_hoc') },
    // Ô trống hàm nạp ghi 0.
    {
      ten: 'gio_da_hoc_cu',
      kieu: 'so',
      lay: (d) => d.gio_da_hoc_cu?.trim() || '0',
      macDinh: trong('gio_da_hoc_cu'),
    },
    // Bảo lưu từ: DB lấy bảo lưu thật, không có thì enrollment.legacy_hold_from (mig 990).
    // Ô trống mà DB có ngày (hàm nạp lấy ngày chốt số dư): CHƯA SO ĐƯỢC.
    { ten: 'bao_luu_tu', kieu: 'ngay', lay: o('bao_luu_tu'), boQuaKhiTrong: true },
    { ten: 'bao_luu_den', kieu: 'ngay', lay: o('bao_luu_den') },
    // Ngày dừng trống: Hoàn thành lớp đã đóng lấy ngày kết thúc lớp (mig 966), nên không so.
    { ten: 'ngay_dung', kieu: 'ngay', lay: o('ngay_dung'), boQuaKhiTrong: true },
    // Dừng mà thiếu lý do: hàm nạp ghi «Lý do khác» (KHAC).
    {
      ten: 'ly_do_dung',
      kieu: 'chu',
      lay: (d) => (laDung(d) ? d.ly_do_dung?.trim() || 'KHAC' : (d.ly_do_dung ?? null)),
      macDinh: (d) => laDung(d) && trong('ly_do_dung')(d),
    },
    {
      ten: 'mon',
      kieu: 'chu',
      lay: (d) => (laCapDaiHinh(d) ? null : (d.mon ?? null)),
      boQuaKhiTrong: true,
    },
  ],
  // Mig 985: tab 09_SODU, một dòng mỗi mã HS cũ; công nợ ghi số dương như file.
  so_du: [
    {
      ten: 'cong_no',
      kieu: 'so',
      lay: (d) => d.cong_no_phai_thu_dong?.trim() || '0',
      macDinh: trong('cong_no_phai_thu_dong'),
    },
    {
      ten: 'thu_thua',
      kieu: 'so',
      lay: (d) => d.tien_thu_thua_dong?.trim() || '0',
      macDinh: trong('tien_thu_thua_dong'),
    },
    // Ngày chốt trống: hàm nạp lấy tham số ngày chốt của cơ sở.
    { ten: 'ngay_chot', kieu: 'ngay', lay: o('ngay_chot'), boQuaKhiTrong: true },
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
    { ten: 'ten_hs', kieu: 'ten', lay: (d) => emCuaCoHoi(d).ten },
    { ten: 'nam_sinh', kieu: 'chu', lay: (d) => emCuaCoHoi(d).nam },
    { ten: 'ngay_chot', kieu: 'ngay', lay: o('ngay_chot_don_sheet') },
  ],
  doanh_so: [
    { ten: 'so_tien', kieu: 'so', lay: o('so_tien_dong') },
    { ten: 'ngay', kieu: 'ngay', lay: o('ngay') },
    { ten: 'loai', kieu: 'chu', lay: o('loai') },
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
  if (loai === 'doanh_so') return t('ma_dong_cu');
  if (loai === 'so_du') return t('hoc_sinh_ma_cu');
  if (loai === 'ghi_danh') {
    const hs = t('hoc_sinh_ma_cu');
    const lop = t('ma_lop_cu');
    return t('ma_ghi_danh_cu') ?? (hs && lop ? `${hs}|${lop}` : null);
  }
  return t('ma_cu');
}

export type DongDb = { ref: string; h: Record<string, string[]> };
export type KetQua = 'KHỚP' | 'THIẾU TRÊN STAGING' | 'THỪA TRÊN STAGING' | 'LỆCH' | 'CHƯA SO ĐƯỢC';

/** Trường không so, ghi rõ trong kết quả (Chat 12:18). */
export const KHONG_SO: Record<LoaiDoiSoat, string[]> = {
  phu_huynh: [],
  hoc_sinh: [],
  so_du: [],
  lop: [],
  ghi_danh: ['don_gia'], // file nạp không có cột đơn giá
  co_hoi: [],
  doanh_so: [],
};
export type DongKetQua = {
  ref: string; // mã băm mã cũ (không phải mã cũ)
  loai: LoaiDoiSoat;
  ket_qua: KetQua;
  truong_lech: string[];
  truong_chua_so: string[];
};

/**
 * Dòng file mà hàm nạp không ghi gì nên không có bản ghi để so (mig 985):
 * số dư cả công nợ và thu thừa bằng 0 (app.import_one_balance không ghi dòng nào).
 */
export function boQuaDong(loai: LoaiDoiSoat, d: Dong): boolean {
  if (loai !== 'so_du') return false;
  const khong = (v: string | undefined) => (chuanHoa('so', v?.trim() || '0') ?? '0') === '0';
  return khong(d.cong_no_phai_thu_dong) && khong(d.tien_thu_thua_dong);
}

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
    if (boQuaDong(loai, d)) continue;
    const ma = maCuCuaDong(loai, d);
    if (!ma) continue;
    const ref = bam(muoi, 'ref', ma) as string;
    if (daGap.has(ref)) continue;
    daGap.add(ref);
    const h = db.get(ref);
    if (!h) {
      out.push({ ref, loai, ket_qua: 'THIẾU TRÊN STAGING', truong_lech: [], truong_chua_so: [] });
      continue;
    }
    const lech: string[] = [];
    const chuaSo: string[] = [];
    for (const t of TRUONG[loai]) {
      const chuan = chuanHoa(t.kieu, t.lay(d));
      if (t.docDuoc && !t.docDuoc(d)) {
        chuaSo.push(t.ten);
        continue;
      }
      // Ô file trống: DB cũng trống thì khớp thật; DB có giá trị hệ thống tự điền thì
      // CHƯA SO ĐƯỢC, không tính KHỚP (Chat 23:05).
      if (chuan === null && t.boQuaKhiTrong) {
        if ((h[t.ten] ?? []).length > 0) chuaSo.push(t.ten);
        continue;
      }
      const giaTri = bam(muoi, t.ten, chuan);
      const chapNhan = h[t.ten] ?? [];
      const khop = giaTri === null ? chapNhan.length === 0 : chapNhan.includes(giaTri);
      if (!khop) lech.push(t.ten);
      else if (t.macDinh?.(d)) chuaSo.push(t.ten);
    }
    const ketQua: KetQua = lech.length ? 'LỆCH' : chuaSo.length ? 'CHƯA SO ĐƯỢC' : 'KHỚP';
    out.push({ ref, loai, ket_qua: ketQua, truong_lech: lech, truong_chua_so: chuaSo });
  }
  for (const r of dongDb) {
    if (!daGap.has(r.ref))
      out.push({
        ref: r.ref,
        loai,
        ket_qua: 'THỪA TRÊN STAGING',
        truong_lech: [],
        truong_chua_so: [],
      });
  }
  return out;
}

/** CSV kết quả: ref (băm), loại, kết quả, tên trường lệch. Không có giá trị gốc. */
export function thanhCsv(dong: DongKetQua[]): string {
  const dau = 'ma_cu_bam,loai,ket_qua,truong_lech,truong_chua_so,truong_khong_so';
  const dongCsv = dong.map((r) =>
    [
      r.ref,
      r.loai,
      r.ket_qua,
      r.truong_lech.join(';'),
      r.truong_chua_so.join(';'),
      KHONG_SO[r.loai].join(';'),
    ].join(','),
  );
  return [dau, ...dongCsv].join('\n') + '\n';
}
