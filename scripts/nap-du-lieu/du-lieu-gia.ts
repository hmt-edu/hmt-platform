// Bộ dữ liệu GIẢ cỡ một cơ sở để diễn tập «Nạp cả bộ» (KHO 3.9). Không có dữ liệu thật: tên dạng «HD…»,
// SĐT dải 0900xxxxxx, email @example.test. Khuôn cột theo các hàm nạp sau migration 811–817
// (docs/nghiep-vu/nap-du-lieu.md). Hai bản: SẠCH (nạp đúng thứ tự phải ra 0 Lỗi, 0 Hoãn; DOI_SOAT khớp)
// và BẨN (bản sạch + dòng lỗi cố ý + dòng phụ thuộc ra Hoãn; tab KET_QUA_DU_KIEN ghi kết quả từng dòng bẩn).
// Mọi số trong file này là số minh hoạ của dữ liệu giả, không phải tham số nghiệp vụ.
import type { Cell, Sheet } from './xlsx-viet.ts';

export type Options = {
  /** Lần diễn tập (1–9): đổi tiền tố mã và dải SĐT để nạp lại trên cùng staging không đụng lần trước. */
  lan: number;
  /** Mã cơ sở nạp vào (cơ sở đã bật Vận hành lớp). */
  coSo: string;
  /** Hạt giống ngẫu nhiên: cùng hạt giống ra đúng cùng một file. */
  seed: number;
};

export const DEFAULT_OPTIONS: Options = { lan: 1, coSo: 'CS5', seed: 20261209 };

/** Cỡ bộ dữ liệu (một cơ sở). */
export const SIZE = {
  giaoVien: 10,
  lop: 25,
  phuHuynh: 300,
  phuHuynhHaiCon: 50,
  ghiDanhThem: 50,
  soDuCongNo: 60,
  soDuThuThua: 40,
  coHoiSdtMoi: 50,
  phieuTest: 150,
} as const;

type Row = Record<string, Cell>;

export type Dataset = {
  nguoiDung: Row[];
  lop: Row[];
  phuHuynh: Row[];
  hocSinh: Row[];
  ghiDanh: Row[];
  soDu: Row[];
  coHoi: Row[];
  phieuTest: Row[];
  buoiHoc: Row[];
  diemDanh: Row[];
};

export const COLUMNS: Record<keyof Dataset, string[]> = {
  nguoiDung: [
    'username',
    'ho_ten',
    'ma_nv',
    'vai_tro',
    'co_so_truy_cap',
    'trang_thai',
    'email',
    'quan_ly',
  ],
  lop: [
    'ma_lop_cu',
    'loai_lop',
    'phan_loai',
    'trinh_do',
    'nam_hoc',
    'mon',
    'khoi',
    'lich_hoc',
    'thoi_luong_buoi',
    'so_buoi',
    'so_buoi_da_hoc',
    'tong_so_buoi',
    'ma_gv',
    'ngay_khai_giang',
    'si_so_toi_da',
    'tinh_trang',
    'hinh_thuc',
    'co_so',
    'nguon_tab',
    'nguon_dong',
  ],
  phuHuynh: [
    'ma_cu',
    'ho_ten',
    'sdt',
    'sdt_2',
    'ho_ten_2',
    'dia_chi',
    'email',
    'co_so',
    'nguon_tab',
    'nguon_dong',
  ],
  hocSinh: [
    'ma_cu',
    'ho_ten',
    'ngay_sinh',
    'gioi_tinh',
    'sdt_ph',
    'truong',
    'loai_truong',
    'khoi',
    'ghi_chu',
    'co_so',
    'nguon_tab',
    'nguon_dong',
  ],
  ghiDanh: [
    'ma_ghi_danh_cu',
    'hoc_sinh_ma_cu',
    'sdt_ph',
    'ho_ten_hs',
    'ma_lop_cu',
    'mon',
    'tinh_trang_moi',
    'ngay_vao_lop',
    'thoi_luong_buoi',
    'gio_da_hoc_cu',
    'gio_du_kien',
    'gio_da_hoc',
    'gio_con_lai',
    'hoc_phi_con_du_dong',
    'bao_luu_tu',
    'bao_luu_den',
    'ngay_chot',
    'nguon_tab',
    'nguon_dong',
  ],
  soDu: [
    'hoc_sinh_ma_cu',
    'ho_ten_hs',
    'cong_no_phai_thu_dong',
    'tien_thu_thua_dong',
    'ngay_chot',
    'nguon_tab',
    'nguon_dong',
  ],
  coHoi: [
    'ma_cu',
    'ngay_tao',
    'ho_ten_ph',
    'sdt_ph',
    'sdt_2',
    'danh_sach_em',
    'nam_sinh',
    'khoi',
    'truong',
    'dia_chi',
    'nhu_cau',
    'nguon_goc',
    'nguon',
    'medium',
    'co_so',
    'nguoi_phu_trach',
    'nguoi_phu_trach_goc',
    'tinh_trang_cu',
    'giai_doan',
    'nhom_con',
    'ghi_chu',
    'nguon_tab',
    'nguon_dong',
  ],
  phieuTest: [
    'ma_cu',
    'sdt_ph',
    'sdt_2',
    'ngay_test',
    'gio_test',
    'ho_ten_hs',
    'khoi',
    'mon',
    'diem',
    'trang_thai_phieu',
    'ly_do_huy',
    'hinh_thuc_test',
    'cap_de',
    'gv_cham',
    'ghi_chu',
    'nguon_tab',
    'nguon_dong',
  ],
  buoiHoc: [
    'ma_lop_cu',
    'ngay',
    'ma_gv',
    'ten_bai',
    'so_x',
    'so_P',
    'so_KP',
    'so_N',
    'so_M',
    'tinh_trang',
    'nguon_tab',
    'nguon_dong',
  ],
  diemDanh: [
    'ma_lop_cu',
    'hoc_sinh_ma_cu',
    'ho_ten',
    'ngay',
    'ky_hieu',
    'trang_thai_moi',
    'tinh_gio',
    'diem_btvn',
    'diem_btvn_goc',
    'nhan_xet',
    'nguon_tab',
    'nguon_dong',
  ],
};

export const TAB_NAMES: Record<keyof Dataset, string> = {
  nguoiDung: '00_NGUOIDUNG',
  lop: '03_LOP',
  phuHuynh: '01_PHUHUYNH',
  hocSinh: '02_HOCSINH',
  ghiDanh: '04_GHIDANH',
  soDu: '09_SODU',
  coHoi: '05_COHOI',
  phieuTest: '06_PHIEUTEST',
  buoiHoc: '07_BUOIHOC',
  diemDanh: '08_DIEMDANH',
};

/** Thứ tự tab trong file: đúng thứ tự nạp (mig 816), rồi hai tab chỉ đối chiếu. */
export const TAB_ORDER: (keyof Dataset)[] = [
  'nguoiDung',
  'lop',
  'phuHuynh',
  'hocSinh',
  'ghiDanh',
  'soDu',
  'coHoi',
  'phieuTest',
  'buoiHoc',
  'diemDanh',
];

// ---------------------------------------------------------------------------
// Tiện ích
// ---------------------------------------------------------------------------

function rng(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const pad = (n: number, w: number): string => String(n).padStart(w, '0');

function pick<T>(r: () => number, list: readonly T[]): T {
  const v = list[Math.floor(r() * list.length)];
  if (v === undefined) throw new Error('Danh sách rỗng');
  return v;
}

function intBetween(r: () => number, lo: number, hi: number): number {
  return lo + Math.floor(r() * (hi - lo + 1));
}

function addDays(iso: string, days: number): string {
  const d = new Date(`${iso}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/** Ngày chốt số dư mặc định (tham số opening_balance_date); chỉ để dựng ngày giả trước/sau ngày chốt. */
export const NGAY_CHOT_GIA = '2026-11-17';

// ---------------------------------------------------------------------------
// Bộ sạch
// ---------------------------------------------------------------------------

type Slot = { thu: string; gio: string; gioBatDau: string; gioKetThuc: string; thoiLuong: number };

const SLOT_TOI_1 = { gio: '17h30-19h00', gioBatDau: '17:30', gioKetThuc: '19:00', thoiLuong: 1.5 };
const SLOT_TOI_2 = { gio: '19h15-21h15', gioBatDau: '19:15', gioKetThuc: '21:15', thoiLuong: 2 };
const SLOT_SANG = { gio: '08h00-10h00', gioBatDau: '08:00', gioKetThuc: '10:00', thoiLuong: 2 };
const SLOT_CHIEU = { gio: '14h00-16h00', gioBatDau: '14:00', gioKetThuc: '16:00', thoiLuong: 2 };

/** Các khung một giáo viên có thể dạy trong tuần, không khung nào chồng nhau (luật chặn trùng giờ người dạy, mig 808). */
function teacherSlots(): Slot[] {
  const out: Slot[] = [];
  for (const thu of ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6']) {
    out.push({ thu, ...SLOT_TOI_1 }, { thu, ...SLOT_TOI_2 });
  }
  for (const thu of ['Thứ 7', 'CN']) out.push({ thu, ...SLOT_SANG }, { thu, ...SLOT_CHIEU });
  return out;
}

const HO = ['Nguyễn', 'Trần', 'Lê', 'Phạm', 'Hoàng', 'Vũ', 'Đặng', 'Bùi', 'Đỗ', 'Ngô'];

export type Context = {
  opts: Options;
  /** Tiền tố mã cũ của lần diễn tập, ví dụ «HD1». */
  p: string;
  /** Dải SĐT của lần diễn tập: 0900 + lần + 5 số. */
  phone: (block: number, n: number) => string;
};

export function makeContext(opts: Options): Context {
  if (!Number.isInteger(opts.lan) || opts.lan < 1 || opts.lan > 9)
    throw new Error('lan phải từ 1 đến 9');
  return {
    opts,
    p: `HD${opts.lan}`,
    // 0900 · lần (1 số) · khối (1 số: 1 phụ huynh, 2 số thứ hai, 3 cơ hội SĐT mới, 9 dòng bẩn) · 4 số thứ tự.
    phone: (block, n) => `0900${opts.lan}${block}${pad(n, 4)}`,
  };
}

type Teacher = { username: string; maNv: string; slots: Slot[] };

export function buildClean(opts: Options = DEFAULT_OPTIONS): Dataset {
  const ctx = makeContext(opts);
  const { p, phone } = ctx;
  const r = rng(opts.seed);
  const coSo = opts.coSo;
  const u = (s: string): string => `${p.toLowerCase()}.${s}`;
  const email = (name: string): string => `${name}@example.test`;

  // ---- 00 Người dùng
  const nguoiDung: Row[] = [];
  const quanLy = u('ql01');
  const addUser = (
    username: string,
    hoTen: string,
    maNv: string,
    vaiTro: string,
    quan: string | null,
  ): void => {
    nguoiDung.push({
      username,
      ho_ten: hoTen,
      ma_nv: maNv,
      vai_tro: vaiTro,
      co_so_truy_cap: coSo,
      trang_thai: 'Đang làm',
      email: email(username),
      quan_ly: quan,
    });
  };
  addUser(quanLy, `${p} Trưởng cơ sở Giả`, `${p}-9001`, 'BRANCH_MANAGER', null);
  const sales = [1, 2, 3].map((i) => u(`tv${pad(i, 2)}`));
  sales.forEach((s, i) =>
    addUser(s, `${p} Tư vấn Giả ${pad(i + 1, 2)}`, `${p}-91${pad(i + 1, 2)}`, 'SALES', quanLy),
  );
  addUser(u('cskh01'), `${p} CSKH Giả 01`, `${p}-9201`, 'CSKH', quanLy);
  addUser(u('kt01'), `${p} Kế toán Giả 01`, `${p}-9301`, 'ACCOUNTANT', quanLy);
  const teachers: Teacher[] = [];
  for (let i = 1; i <= SIZE.giaoVien; i += 1) {
    const username = u(`gv${pad(i, 2)}`);
    const maNv = `${p}-2${pad(i, 3)}`;
    addUser(username, `${p} Giáo viên Giả ${pad(i, 2)}`, maNv, 'TEACHER', quanLy);
    teachers.push({ username, maNv, slots: teacherSlots() });
  }
  addUser(u('tg01'), `${p} Trợ giảng Giả 01`, `${p}-3001`, 'TA', quanLy);
  addUser(u('tg02'), `${p} Trợ giảng Giả 02`, `${p}-3002`, 'TA', quanLy);

  // ---- 03 Lớp
  const lop: Row[] = [];
  type ClassInfo = {
    ma: string;
    mon: string;
    khoi: number;
    thoiLuong: number;
    khaiGiang: string;
    sapKhaiGiang: boolean;
    daHoc: number;
    conLai: number;
    maGv: string;
    days: string[];
  };
  const classes: ClassInfo[] = [];
  for (let i = 0; i < SIZE.lop; i += 1) {
    const teacher = teachers[i % teachers.length];
    if (!teacher) throw new Error('thiếu giáo viên');
    const khoi = 2 + (i % 11);
    // Khối từ 7: Đại số / Hình học (an toàn cả khi bật luật môn theo khối, mig 589); dưới 7: Toán. Vài lớp Văn, Anh.
    const mon =
      i % 7 === 5
        ? 'Tiếng Anh'
        : i % 7 === 6
          ? 'Ngữ văn'
          : khoi >= 7
            ? i % 2
              ? 'Hình học'
              : 'Đại số'
            : 'Toán';
    const hai = i % 3 === 0; // lớp hai buổi mỗi tuần
    const first = teacher.slots.shift();
    if (!first) throw new Error('hết khung giờ');
    const slots: Slot[] = [first];
    if (hai) {
      const idx = teacher.slots.findIndex((s) => s.gio === first.gio && s.thu !== first.thu);
      const second = idx >= 0 ? teacher.slots.splice(idx, 1)[0] : undefined;
      if (second) slots.push(second);
    }
    const sapKhaiGiang = i >= SIZE.lop - 2;
    const khaiGiang = sapKhaiGiang
      ? addDays(NGAY_CHOT_GIA, 49 + i)
      : addDays('2026-08-01', intBetween(r, 0, 80));
    const tuan = sapKhaiGiang
      ? 0
      : Math.floor((Date.parse(NGAY_CHOT_GIA) - Date.parse(khaiGiang)) / (7 * 864e5));
    const daHoc = tuan * slots.length;
    const conLai = intBetween(r, 12, 30);
    const rieng = i % 12 === 11;
    const ma = `${p}-${khoi}${rieng ? 'R' : 'M'}${pad(i + 1, 2)}`;
    classes.push({
      ma,
      mon,
      khoi,
      thoiLuong: first.thoiLuong,
      khaiGiang,
      sapKhaiGiang,
      daHoc,
      conLai,
      maGv: teacher.maNv,
      days: slots.map((s) => s.thu),
    });
    lop.push({
      ma_lop_cu: ma,
      loai_lop: rieng ? 'Lớp riêng' : 'Lớp chung',
      phan_loai: i % 4 === 3 ? 'NC' : 'CB',
      trinh_do: rieng ? null : pick(r, ['S', 'A', 'B', 'C']),
      nam_hoc: '2627',
      mon,
      khoi: String(khoi),
      lich_hoc: slots.map((s) => `${s.thu} (${s.gio})`).join('; '),
      thoi_luong_buoi: first.thoiLuong,
      so_buoi: conLai,
      so_buoi_da_hoc: daHoc,
      tong_so_buoi: daHoc + conLai,
      ma_gv: teacher.maNv,
      ngay_khai_giang: khaiGiang,
      si_so_toi_da: rieng ? 3 : 20,
      tinh_trang: sapKhaiGiang ? 'Sắp khai giảng' : 'Đang chạy',
      hinh_thuc: i % 5 === 4 ? 'Online' : 'Offline',
      co_so: coSo,
      nguon_tab: 'LỊCH LỚP',
      nguon_dong: i + 3,
    });
  }

  // ---- 01 Phụ huynh, 02 Học sinh
  const phuHuynh: Row[] = [];
  const hocSinh: Row[] = [];
  type Student = { ma: string; ten: string; sdt: string; khoi: number; namSinh: number };
  const students: Student[] = [];
  const kidsOf = new Map<string, Student[]>();
  let hsNo = 0;
  for (let i = 1; i <= SIZE.phuHuynh; i += 1) {
    const sdt = phone(1, i);
    const ho = pick(r, HO);
    const coSdt2 = i % 6 === 0;
    phuHuynh.push({
      ma_cu: sdt,
      ho_ten: `${p} Phụ huynh ${ho} ${pad(i, 4)}`,
      sdt,
      sdt_2: coSdt2 ? phone(2, i) : null,
      ho_ten_2: coSdt2 ? `${p} Người thân ${pad(i, 4)}` : null,
      dia_chi: i % 3 === 0 ? `Địa chỉ giả ${i}` : null,
      email: i % 10 === 0 ? email(`${p.toLowerCase()}.ph${pad(i, 4)}`) : null,
      co_so: coSo,
      nguon_tab: '1. Thông tin HS',
      nguon_dong: i + 2,
    });
    const soCon = i <= SIZE.phuHuynhHaiCon ? 2 : 1;
    const kids: Student[] = [];
    for (let k = 0; k < soCon; k += 1) {
      hsNo += 1;
      const khoi = intBetween(r, 2, 12);
      const namSinh = 2026 - 6 - khoi;
      const ma = `${p}-HS-${pad(hsNo, 4)}`;
      const ten = `${p} Học sinh ${ho} ${pad(hsNo, 4)}`;
      const chiNam = hsNo % 35 === 0; // vài em chỉ có năm sinh (vẫn nạp, cảnh báo thiếu ngày sinh)
      hocSinh.push({
        ma_cu: ma,
        ho_ten: ten,
        ngay_sinh: chiNam
          ? String(namSinh)
          : `${namSinh}-${pad(intBetween(r, 1, 12), 2)}-${pad(intBetween(r, 1, 28), 2)}`,
        gioi_tinh: hsNo % 2 ? 'Nam' : 'Nữ',
        sdt_ph: sdt,
        truong: `Trường Giả ${intBetween(r, 1, 15)}`,
        loai_truong: hsNo % 4 === 0 ? 'Tư thục' : 'Công lập',
        khoi: String(khoi),
        ghi_chu: hsNo % 9 === 0 ? 'Mục tiêu giả' : null,
        co_so: coSo,
        nguon_tab: '1. Thông tin HS',
        nguon_dong: hsNo + 2,
      });
      const st = { ma, ten, sdt, khoi, namSinh };
      students.push(st);
      kids.push(st);
    }
    kidsOf.set(sdt, kids);
  }

  // ---- 04 Ghi danh (mỗi em một ghi danh; 50 em thêm ghi danh thứ hai, 3 trong đó cùng lớp: R-GIO-04)
  const ghiDanh: Row[] = [];
  const running = classes.filter((c) => !c.sapKhaiGiang);
  const upcoming = classes.filter((c) => c.sapKhaiGiang);
  let gdNo = 0;
  const addEnrollment = (st: Student, cls: ClassInfo): void => {
    gdNo += 1;
    const t = cls.thoiLuong;
    let tinhTrang = 'Đang học';
    if (cls.sapKhaiGiang) tinhTrang = 'Đã xếp lớp';
    else if (gdNo % 40 === 0) tinhTrang = 'Bảo lưu';
    else if (gdNo % 33 === 0) tinhTrang = 'Đã xếp lớp';
    else if (gdNo % 29 === 0) tinhTrang = 'Chờ xếp lớp';
    const buoiDaHoc =
      tinhTrang === 'Đang học' || tinhTrang === 'Bảo lưu'
        ? intBetween(r, 0, Math.max(cls.daHoc, 1))
        : 0;
    const buoiConLai = gdNo % 25 === 0 ? 0 : intBetween(r, 4, Math.max(cls.conLai, 4));
    const daHoc = buoiDaHoc * t;
    const conLai = buoiConLai * t;
    const donGia = pick(r, [150000, 180000, 200000, 250000]);
    const vaoLop =
      tinhTrang === 'Đang học' || tinhTrang === 'Bảo lưu'
        ? addDays(
            cls.khaiGiang,
            intBetween(
              r,
              0,
              Math.max(
                0,
                Math.floor((Date.parse(NGAY_CHOT_GIA) - Date.parse(cls.khaiGiang)) / 864e5) - 7,
              ),
            ),
          )
        : null;
    ghiDanh.push({
      ma_ghi_danh_cu: `${p}-GD-${pad(gdNo, 4)}`,
      hoc_sinh_ma_cu: st.ma,
      sdt_ph: st.sdt,
      ho_ten_hs: st.ten,
      ma_lop_cu: cls.ma,
      mon: cls.mon,
      tinh_trang_moi: tinhTrang,
      ngay_vao_lop: vaoLop,
      thoi_luong_buoi: t,
      gio_da_hoc_cu: 0,
      gio_du_kien: daHoc + conLai,
      gio_da_hoc: daHoc,
      gio_con_lai: conLai,
      hoc_phi_con_du_dong: Math.round(conLai * donGia),
      bao_luu_tu: null,
      bao_luu_den: tinhTrang === 'Bảo lưu' ? addDays(NGAY_CHOT_GIA, 90) : null,
      ngay_chot: null,
      nguon_tab: '1. Thông tin HS',
      nguon_dong: gdNo + 2,
    });
  };
  students.forEach((st, i) => {
    // Em vào lớp cùng khối nếu có (vài em vào lớp sắp khai giảng).
    const sameGrade = running.filter((c) => c.khoi === st.khoi);
    const pool = sameGrade.length ? sameGrade : running;
    const cls =
      i % 20 === 19 && upcoming.length ? upcoming[i % upcoming.length] : pool[i % pool.length];
    if (cls) addEnrollment(st, cls);
  });
  for (let i = 0; i < SIZE.ghiDanhThem; i += 1) {
    const st = students[(i * 7) % students.length];
    if (!st) continue;
    // 3 em đầu: ghi danh thứ hai cùng lớp (hai ghi danh một lớp, phân biệt bằng ma_ghi_danh_cu).
    const own = ghiDanh.find((g) => g.hoc_sinh_ma_cu === st.ma);
    const cls =
      i < 3 ? classes.find((c) => c.ma === own?.ma_lop_cu) : running[(i * 5 + 3) % running.length];
    if (cls) addEnrollment(st, cls);
  }

  // ---- 09 Số dư (chỉ em có tiền; tiền bằng đồng)
  const soDu: Row[] = [];
  for (let i = 0; i < SIZE.soDuCongNo + SIZE.soDuThuThua; i += 1) {
    const st = students[(i * 3 + 1) % students.length];
    if (!st) continue;
    const no = i < SIZE.soDuCongNo;
    soDu.push({
      hoc_sinh_ma_cu: st.ma,
      ho_ten_hs: st.ten,
      cong_no_phai_thu_dong: no ? intBetween(r, 1, 20) * 250000 : 0,
      tien_thu_thua_dong: no ? 0 : intBetween(r, 1, 30) * 50000,
      ngay_chot: null,
      nguon_tab: 'Thông tin HS',
      nguon_dong: i + 3,
    });
  }

  // ---- 05 Cơ hội (ma_cu = SĐT). 150 cơ hội của phụ huynh đã có, 50 cơ hội SĐT mới (giai đoạn L1–L4).
  const coHoi: Row[] = [];
  type Opp = { sdt: string; stage: string; kids: Student[] };
  const opps: Opp[] = [];
  const NGUON: [string, string, string | null][] = [
    ['Marketing', 'Facebook Ads', 'Facebook Ads: Inbox'],
    ['Marketing', 'Facebook Ads', 'Facebook Ads: Lead Form'],
    ['Marketing', 'Google Ads', null],
    ['Marketing', 'Hotline', null],
    ['Marketing', 'Walk-in', null],
    ['Marketing', 'Zalo', null],
    ['Telemarketing', 'Cold Call', 'Cold Call: Flyer'],
    ['Event', 'Event', 'Event: Outdoor'],
  ];
  const NHOM_CON: Record<string, string[]> = {
    L1: [],
    L2: ['L2A', 'L2B', 'L2C'],
    L3: ['L3A', 'L3B', 'L3C'],
    L4: ['L4A', 'L4B', 'L4C'],
    L5: [],
    L6: [],
    L7: ['L7A', 'L7B', 'L7M'],
    L8: [],
  };
  const stagesCu = [
    ...Array<string>(10).fill('L4'),
    ...Array<string>(40).fill('L5'),
    ...Array<string>(30).fill('L6'),
    ...Array<string>(30).fill('L7'),
    ...Array<string>(40).fill('L8'),
  ];
  const stagesMoi = [
    ...Array<string>(15).fill('L1'),
    ...Array<string>(15).fill('L2'),
    ...Array<string>(15).fill('L3'),
    ...Array<string>(5).fill('L4'),
  ];
  stagesCu.forEach((stage, i) => {
    const ph = phuHuynh[i];
    const sdt = String(ph?.sdt ?? '');
    opps.push({ sdt, stage, kids: kidsOf.get(sdt) ?? [] });
  });
  stagesMoi.forEach((stage, i) => {
    const sdt = phone(3, i + 1);
    const khoi = intBetween(r, 2, 12);
    opps.push({
      sdt,
      stage,
      kids: [{ ma: '', ten: `${p} Em ${pad(i + 1, 4)}`, sdt, khoi, namSinh: 2026 - 6 - khoi }],
    });
  });
  opps.forEach((o, i) => {
    const [nguonGoc, nguon, medium] = pick(r, NGUON);
    const ph = phuHuynh.find((x) => x.sdt === o.sdt);
    coHoi.push({
      ma_cu: o.sdt,
      ngay_tao: addDays('2026-05-01', intBetween(r, 0, 190)),
      ho_ten_ph: ph ? ph.ho_ten : `${p} Phụ huynh mới ${pad(i + 1, 4)}`,
      sdt_ph: o.sdt,
      sdt_2: null,
      danh_sach_em: o.kids.map((k) => k.ten).join('; '),
      nam_sinh: o.kids.map((k) => String(k.namSinh)).join('; '),
      khoi: o.kids[0] ? String(o.kids[0].khoi) : null,
      truong: null,
      dia_chi: null,
      nhu_cau: i % 4 === 0 ? 'Cần củng cố' : null,
      nguon_goc: nguonGoc,
      nguon,
      medium,
      co_so: coSo,
      nguoi_phu_trach: pick(r, sales),
      nguoi_phu_trach_goc: null,
      tinh_trang_cu: `Tình trạng cũ ${o.stage}`,
      giai_doan: o.stage,
      nhom_con: (NHOM_CON[o.stage] ?? []).length ? pick(r, NHOM_CON[o.stage] ?? []) : null,
      ghi_chu: i % 5 === 0 ? 'Ghi chú giả' : null,
      nguon_tab: 'Lead MKT giả',
      nguon_dong: i + 3,
    });
  });

  // ---- 06 Phiếu test: em phải có trong danh sách em của cơ hội VÀ có hồ sơ học sinh cùng phụ huynh.
  const phieuTest: Row[] = [];
  const withTest = opps.filter((o) => ['L5', 'L6', 'L7', 'L8'].includes(o.stage) && o.kids[0]?.ma);
  const targets: { o: Opp; k: Student }[] = withTest.map((o) => ({ o, k: o.kids[0] as Student }));
  for (const o of withTest) {
    if (targets.length >= SIZE.phieuTest) break;
    const k2 = o.kids[1];
    if (k2) targets.push({ o, k: k2 });
  }
  targets.slice(0, SIZE.phieuTest).forEach(({ o, k }, i) => {
    const ngay = addDays('2026-06-01', intBetween(r, 0, 160));
    let trangThai = 'Hoàn thành';
    if (o.stage === 'L5') trangThai = i % 3 === 0 ? 'Huỷ' : i % 3 === 1 ? 'Nháp' : 'Chờ GV chấm';
    else if (o.stage === 'L6') trangThai = i % 2 ? 'Chờ GV chấm' : 'Hoàn thành';
    const coDiem = trangThai === 'Hoàn thành';
    phieuTest.push({
      ma_cu: `${p}-PT-${pad(i + 1, 4)}`,
      sdt_ph: o.sdt,
      sdt_2: null,
      ngay_test: ngay,
      gio_test: pick(r, ['17:30', '18:00', '19:00', '09:00']),
      ho_ten_hs: k.ten,
      khoi: String(k.khoi),
      mon: k.khoi >= 7 ? 'Đại số' : 'Toán',
      diem: coDiem ? intBetween(r, 30, 100) / 10 : null,
      trang_thai_phieu: trangThai,
      ly_do_huy: trangThai === 'Huỷ' ? 'L5C' : null,
      hinh_thuc_test: i % 4 === 0 ? 'Online' : 'Offline',
      cap_de: i % 3 === 0 ? 'Nâng cao' : 'Cơ bản',
      gv_cham: trangThai === 'Nháp' || trangThai === 'Huỷ' ? null : pick(r, teachers).maNv,
      ghi_chu: null,
      nguon_tab: 'Hẹn test giả',
      nguon_dong: i + 3,
    });
  });

  // ---- 07, 08: chỉ đối chiếu (không nạp). Hai buổi gần nhất của 3 lớp đầu.
  const buoiHoc: Row[] = [];
  const diemDanh: Row[] = [];
  running.slice(0, 3).forEach((cls, ci) => {
    const members = ghiDanh.filter(
      (g) => g.ma_lop_cu === cls.ma && g.tinh_trang_moi === 'Đang học',
    );
    [14, 7].forEach((back, bi) => {
      const ngay = addDays(NGAY_CHOT_GIA, -back);
      buoiHoc.push({
        ma_lop_cu: cls.ma,
        ngay,
        ma_gv: cls.maGv,
        ten_bai: `Bài giả ${bi + 1}`,
        so_x: members.length,
        so_P: 0,
        so_KP: 0,
        so_N: 0,
        so_M: 0,
        tinh_trang: 'Đã học',
        nguon_tab: '2. Điểm danh',
        nguon_dong: 8,
      });
      members.forEach((g, gi) => {
        diemDanh.push({
          ma_lop_cu: cls.ma,
          hoc_sinh_ma_cu: g.hoc_sinh_ma_cu,
          ho_ten: g.ho_ten_hs,
          ngay,
          ky_hieu: 'x',
          trang_thai_moi: 'Có mặt',
          tinh_gio: 'Có',
          diem_btvn: null,
          diem_btvn_goc: null,
          nhan_xet: null,
          nguon_tab: '2. Điểm danh',
          nguon_dong: 12 + gi + ci,
        });
      });
    });
  });

  return { nguoiDung, lop, phuHuynh, hocSinh, ghiDanh, soDu, coHoi, phieuTest, buoiHoc, diemDanh };
}

// ---------------------------------------------------------------------------
// Đối soát (khuôn tab DOI_SOAT, mig 816)
// ---------------------------------------------------------------------------

export type Reconcile = { co_so: string; chi_so: string; gia_tri: number; don_vi: string };

const num = (v: Cell): number => {
  if (typeof v === 'number') return v;
  const s = String(v ?? '')
    .trim()
    .replace(/\./g, '')
    .replace(',', '.');
  const n = Number(s);
  return Number.isFinite(n) ? n : 0;
};

/** Số đối soát tính từ các dòng (như script gom tính trên file). */
export function reconcile(d: Dataset, coSo: string): Reconcile[] {
  const distinct = (rows: Row[], key: string): Row[] => {
    const seen = new Set<string>();
    return rows.filter((x) => {
      const k = String(x[key] ?? '');
      if (!k || seen.has(k)) return false;
      seen.add(k);
      return true;
    });
  };
  const gd = distinct(d.ghiDanh, 'ma_ghi_danh_cu');
  const sd = distinct(d.soDu, 'hoc_sinh_ma_cu');
  const ch = distinct(d.coHoi, 'ma_cu');
  const out: Reconcile[] = [
    {
      co_so: coSo,
      chi_so: 'so_phu_huynh',
      gia_tri: distinct(d.phuHuynh, 'ma_cu').length,
      don_vi: 'ban_ghi',
    },
    {
      co_so: coSo,
      chi_so: 'so_hoc_sinh',
      gia_tri: distinct(d.hocSinh, 'ma_cu').length,
      don_vi: 'ban_ghi',
    },
    {
      co_so: coSo,
      chi_so: 'so_lop',
      gia_tri: distinct(d.lop, 'ma_lop_cu').length,
      don_vi: 'ban_ghi',
    },
    {
      co_so: coSo,
      chi_so: 'so_ghi_danh_dang_hoc',
      gia_tri: gd.filter((g) => g.tinh_trang_moi === 'Đang học').length,
      don_vi: 'ban_ghi',
    },
    {
      co_so: coSo,
      chi_so: 'tong_gio_con_lai',
      gia_tri: Math.round(gd.reduce((s, g) => s + num(g.gio_con_lai), 0) * 100) / 100,
      don_vi: 'gio',
    },
    {
      co_so: coSo,
      chi_so: 'tong_cong_no_dong',
      gia_tri: sd.reduce((s, x) => s + num(x.cong_no_phai_thu_dong), 0),
      don_vi: 'dong',
    },
    {
      co_so: coSo,
      chi_so: 'tong_thu_thua_dong',
      gia_tri: sd.reduce((s, x) => s + num(x.tien_thu_thua_dong), 0),
      don_vi: 'dong',
    },
    { co_so: coSo, chi_so: 'so_co_hoi', gia_tri: ch.length, don_vi: 'ban_ghi' },
  ];
  for (let l = 1; l <= 8; l += 1) {
    out.push({
      co_so: coSo,
      chi_so: `so_co_hoi_L${l}`,
      gia_tri: ch.filter((x) => x.giai_doan === `L${l}`).length,
      don_vi: 'ban_ghi',
    });
  }
  out.push({
    co_so: coSo,
    chi_so: 'so_phieu_test',
    gia_tri: distinct(d.phieuTest, 'ma_cu').length,
    don_vi: 'ban_ghi',
  });
  return out;
}

// ---------------------------------------------------------------------------
// Bộ bẩn: thêm dòng lỗi cố ý, mỗi dòng MỘT lỗi; kết quả dự kiến ghi kèm.
// ---------------------------------------------------------------------------

export type Expect = {
  tab: keyof Dataset;
  /** Dòng của tab trong file Excel (dòng 1 là tên cột). */
  excelRow: number;
  ket_qua: 'HOP_LE' | 'TRUNG' | 'LOI' | 'HOAN';
  ma_loi: string;
  ghi_chu: string;
  /** Dòng này vào hệ thống (đếm vào số đối soát của hệ thống). */
  vao: boolean;
  /** Dòng vào hệ thống với giá trị khác file (ví dụ lớp đã đóng thì Chờ xếp lớp; giờ âm thì 0 giờ). */
  he_thong?: Row;
};

export function buildDirty(
  clean: Dataset,
  opts: Options = DEFAULT_OPTIONS,
): { data: Dataset; expects: Expect[] } {
  const { p, phone } = makeContext(opts);
  const d: Dataset = structuredClone(clean);
  const expects: Expect[] = [];
  const add = (tab: keyof Dataset, row: Row, e: Omit<Expect, 'tab' | 'excelRow'>): void => {
    d[tab].push(row);
    expects.push({ tab, excelRow: d[tab].length + 1, ...e });
  };
  const first = <T>(xs: T[]): T => {
    const v = xs[0];
    if (v === undefined) throw new Error('Bộ sạch rỗng');
    return v;
  };
  const u = (s: string): string => `${p.toLowerCase()}.${s}`;
  const baseUser = first(clean.nguoiDung.filter((x) => x.vai_tro === 'SALES'));
  const baseLop = first(
    clean.lop.filter((x) => x.tinh_trang === 'Đang chạy' && x.loai_lop === 'Lớp chung'),
  );
  const basePh = first(clean.phuHuynh);
  const baseHs = first(clean.hocSinh);
  const baseGd = first(clean.ghiDanh.filter((g) => g.tinh_trang_moi === 'Đang học'));
  const baseSd = first(clean.soDu);
  const baseCh = first(clean.coHoi.filter((c) => c.giai_doan === 'L3'));
  const basePt = first(clean.phieuTest);
  const quan = baseUser.quan_ly;

  // 00 Người dùng
  add(
    'nguoiDung',
    {
      ...baseUser,
      username: u('admin99'),
      ma_nv: `${p}-9901`,
      email: `${u('admin99')}@example.test`,
      vai_tro: 'ADMIN',
    },
    {
      ket_qua: 'LOI',
      ma_loi: 'HMT_NAP_KHONG_NAP_ADMIN',
      ghi_chu: 'Không nạp vai trò Admin từ file',
      vao: false,
    },
  );
  add(
    'nguoiDung',
    {
      ...baseUser,
      username: u('tv99'),
      ma_nv: `${p}-9902`,
      email: `${u('tv99')}@example.test`,
      quan_ly: u('khongco'),
    },
    {
      ket_qua: 'LOI',
      ma_loi: 'HMT_QUAN_LY_SAI',
      ghi_chu: 'Quản lý không có trong file và hệ thống',
      vao: false,
    },
  );
  add(
    'nguoiDung',
    {
      ...baseUser,
      username: `9${p.toLowerCase()}tv`,
      ma_nv: `${p}-9903`,
      email: `x9${p.toLowerCase()}@example.test`,
      quan_ly: quan,
    },
    {
      ket_qua: 'LOI',
      ma_loi: 'HMT_TEN_DANG_NHAP_SAI',
      ghi_chu: 'Tên đăng nhập bắt đầu bằng số',
      vao: false,
    },
  );
  add(
    'nguoiDung',
    {
      ...baseUser,
      username: u('tv98'),
      ma_nv: `${p}-9904`,
      email: `${u('tv98')}@example.test`,
      vai_tro: 'Tư vấn',
    },
    {
      ket_qua: 'LOI',
      ma_loi: 'HMT_VAI_TRO_SAI',
      ghi_chu: 'Vai trò ghi chữ, không phải mã',
      vao: false,
    },
  );

  // 03 Lớp
  const lopDong = `${p}-9M90`;
  const lopLichSai = `${p}-9M91`;
  const lopRow = (ma: string, extra: Row): Row => ({ ...baseLop, ma_lop_cu: ma, ...extra });
  add('lop', lopRow(lopDong, { tinh_trang: 'Đã đóng', ma_gv: null }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_LOP_DONG',
    ghi_chu: 'Lớp đóng không nạp; ghi danh của lớp này vào Chờ xếp lớp',
    vao: false,
  });
  add('lop', lopRow(lopLichSai, { lich_hoc: 'T7 14:30-16:00', ma_gv: null }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_LICH_SAI',
    ghi_chu: 'Lịch học sai dạng (đúng: «Thứ 7 (14h30-16h00)»)',
    vao: false,
  });
  add('lop', lopRow(`${p}-9M92`, {}), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_TRUNG_GIO_NGUOI_DAY',
    ghi_chu: 'Cùng giáo viên, cùng lịch với lớp đã nạp (mig 808)',
    vao: false,
  });
  add('lop', lopRow(`${p}-9M93`, { nam_hoc: '2526', ma_gv: null }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_DANH_MUC_KHONG_CO',
    ghi_chu: 'Năm học không có trong danh mục',
    vao: false,
  });
  add('lop', lopRow(`${p}-9M94`, { phan_loai: 'Cơ bản', ma_gv: null }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_THIEU_COT',
    ghi_chu: 'Lớp chung: phan_loai phải là mã CB/NC',
    vao: false,
  });
  add('lop', lopRow(`${p}-9M95`, { tong_so_buoi: 999, ma_gv: null }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_SO_SAI',
    ghi_chu: 'tong_so_buoi khác so_buoi_da_hoc + so_buoi',
    vao: false,
  });
  add(
    'lop',
    { ...baseLop },
    { ket_qua: 'TRUNG', ma_loi: '', ghi_chu: 'Lặp mã lớp cũ đã nạp ở trên', vao: false },
  );

  // 01 Phụ huynh
  const phSai = phone(9, 1);
  add(
    'phuHuynh',
    { ...basePh, ma_cu: phSai, sdt: phSai.slice(1), sdt_2: null, ho_ten: `${p} Phụ huynh bẩn 01` },
    { ket_qua: 'LOI', ma_loi: 'HMT_SDT_SAI', ghi_chu: 'SĐT 9 số (mất số 0)', vao: false },
  );
  add(
    'phuHuynh',
    { ...basePh, ma_cu: phone(9, 2), sdt_2: null, ho_ten: `${p} Phụ huynh bẩn 02` },
    {
      ket_qua: 'TRUNG',
      ma_loi: '',
      ghi_chu: 'SĐT trùng phụ huynh đã nạp (khác mã cũ): bỏ qua, không gộp',
      vao: false,
    },
  );
  add(
    'phuHuynh',
    {
      ...basePh,
      ma_cu: phone(9, 3),
      sdt: phone(9, 3),
      sdt_2: null,
      email: 'sai-email@',
      ho_ten: `${p} Phụ huynh bẩn 03`,
    },
    { ket_qua: 'LOI', ma_loi: 'HMT_EMAIL_SAI', ghi_chu: 'Email sai dạng', vao: false },
  );
  add(
    'phuHuynh',
    { ...basePh, ma_cu: phone(9, 4), sdt: phone(9, 4), sdt_2: null, ho_ten: null },
    { ket_qua: 'LOI', ma_loi: 'HMT_THIEU_HO_TEN', ghi_chu: 'Thiếu họ tên', vao: false },
  );

  // 02 Học sinh
  const hs = (n: number, extra: Row): Row => ({
    ...baseHs,
    ma_cu: `${p}-HS-9${pad(n, 3)}`,
    ho_ten: `${p} Học sinh bẩn ${pad(n, 3)}`,
    ...extra,
  });
  const hsGioiTinh = `${p}-HS-9002`;
  const hsTrung = `${p}-HS-9005`;
  add('hocSinh', hs(1, { sdt_ph: phSai }), {
    ket_qua: 'HOAN',
    ma_loi: 'HMT_PHU_HUYNH_KHONG_KHOP',
    ghi_chu: 'Phụ huynh của em lỗi ở tab 01 (SĐT 9 số)',
    vao: false,
  });
  add('hocSinh', hs(2, { gioi_tinh: 'Female' }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_GIOI_TINH_SAI',
    ghi_chu: 'Giới tính phải là Nam/Nữ',
    vao: false,
  });
  add('hocSinh', hs(3, { khoi: '13' }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_KHOI_SAI',
    ghi_chu: 'Khối ngoài 1–12',
    vao: false,
  });
  add('hocSinh', hs(4, { ngay_sinh: '10/05/2015' }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NGAY_SINH_SAI',
    ghi_chu: 'Ngày sinh không theo yyyy-mm-dd',
    vao: false,
  });
  add(
    'hocSinh',
    { ...baseHs, ma_cu: hsTrung },
    {
      ket_qua: 'TRUNG',
      ma_loi: '',
      ghi_chu:
        'Cùng phụ huynh, cùng tên, cùng năm sinh với em đã nạp (R-CRM-27); mã cũ này không được lưu',
      vao: false,
    },
  );

  // 04 Ghi danh
  const gd = (n: number, extra: Row): Row => ({
    ...baseGd,
    ma_ghi_danh_cu: `${p}-GD-9${pad(n, 3)}`,
    ...extra,
  });
  add('ghiDanh', gd(1, { gio_con_lai: num(baseGd.gio_con_lai) + 1 }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_GIO_LECH',
    ghi_chu: 'gio_con_lai khác gio_du_kien − gio_da_hoc',
    vao: false,
  });
  add('ghiDanh', gd(2, { gio_du_kien: 10, gio_da_hoc: 12, gio_con_lai: -2 }), {
    ket_qua: 'HOP_LE',
    ma_loi: '',
    ghi_chu: 'Giờ còn lại âm (Q-192): nạp với 0 giờ, dấu «Cần kiểm giờ», cảnh báo [GIO_AM]',
    vao: true,
    he_thong: { gio_con_lai: 0 },
  });
  add(
    'ghiDanh',
    gd(3, { gio_du_kien: num(baseGd.gio_da_hoc), gio_con_lai: 0, hoc_phi_con_du_dong: 500000 }),
    {
      ket_qua: 'LOI',
      ma_loi: 'HMT_NAP_TIEN_KHONG_GIO',
      ghi_chu: 'Còn tiền mà hết giờ',
      vao: false,
    },
  );
  add('ghiDanh', gd(4, { ngay_vao_lop: null }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_THIEU_COT',
    ghi_chu: 'Đang học thiếu ngày vào lớp',
    vao: false,
  });
  add('ghiDanh', gd(5, { tinh_trang_moi: 'Đang chờ' }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_TINH_TRANG_SAI',
    ghi_chu: 'Tình trạng không có trong 8 tình trạng ghi danh',
    vao: false,
  });
  add('ghiDanh', gd(6, { hoc_phi_con_du_dong: null }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_THIEU_COT',
    ghi_chu: 'Thiếu học phí còn dư (bắt buộc từ mig 814)',
    vao: false,
  });
  add('ghiDanh', gd(7, { hoc_sinh_ma_cu: hsGioiTinh }), {
    ket_qua: 'HOAN',
    ma_loi: 'HMT_NAP_HOC_SINH_CHUA_CO',
    ghi_chu: 'Học sinh lỗi ở tab 02 (giới tính)',
    vao: false,
  });
  add('ghiDanh', gd(8, { hoc_sinh_ma_cu: hsTrung }), {
    ket_qua: 'HOAN',
    ma_loi: 'HMT_NAP_HOC_SINH_CHUA_CO',
    ghi_chu: 'Học sinh ra Trùng ở tab 02 nên mã cũ không có',
    vao: false,
  });
  add('ghiDanh', gd(9, { ma_lop_cu: lopLichSai }), {
    ket_qua: 'HOAN',
    ma_loi: 'HMT_NAP_LOP_CHUA_CO',
    ghi_chu: 'Lớp lỗi ở tab 03 (lịch sai)',
    vao: false,
  });
  const gdLopDong = gd(10, {
    ma_lop_cu: lopDong,
    tinh_trang_moi: 'Đang học',
    gio_du_kien: 20,
    gio_da_hoc: 8,
    gio_con_lai: 12,
    hoc_phi_con_du_dong: 2400000,
  });
  add('ghiDanh', gdLopDong, {
    ket_qua: 'HOP_LE',
    ma_loi: '',
    ghi_chu: 'Lớp đã đóng: nạp ở Chờ xếp lớp, giữ giờ còn lại (cảnh báo). Không tính vào Đang học',
    vao: true,
    he_thong: { tinh_trang_moi: 'Chờ xếp lớp' },
  });
  add(
    'ghiDanh',
    { ...baseGd },
    { ket_qua: 'TRUNG', ma_loi: '', ghi_chu: 'Lặp mã ghi danh cũ đã nạp', vao: false },
  );

  // 09 Số dư
  const sdRow = (extra: Row): Row => ({ ...baseSd, ...extra });
  const hsChuaSoDu = first(
    clean.hocSinh.filter((h) => !clean.soDu.some((s) => s.hoc_sinh_ma_cu === h.ma_cu)),
  );
  const hsChuaSoDu2 =
    clean.hocSinh.filter((h) => !clean.soDu.some((s) => s.hoc_sinh_ma_cu === h.ma_cu))[1] ??
    hsChuaSoDu;
  add(
    'soDu',
    sdRow({
      hoc_sinh_ma_cu: hsChuaSoDu.ma_cu,
      ho_ten_hs: hsChuaSoDu.ho_ten,
      cong_no_phai_thu_dong: '1.500.000',
      tien_thu_thua_dong: 0,
    }),
    {
      ket_qua: 'LOI',
      ma_loi: 'HMT_NAP_SO_SAI',
      ghi_chu: 'Tiền có dấu chấm ngăn nghìn (script phải ghi số liền)',
      vao: false,
    },
  );
  add(
    'soDu',
    sdRow({
      hoc_sinh_ma_cu: hsChuaSoDu2.ma_cu,
      ho_ten_hs: hsChuaSoDu2.ho_ten,
      cong_no_phai_thu_dong: -200000,
      tien_thu_thua_dong: 0,
    }),
    { ket_qua: 'LOI', ma_loi: 'HMT_NAP_TIEN_SAI', ghi_chu: 'Tiền âm', vao: false },
  );
  add(
    'soDu',
    sdRow({
      hoc_sinh_ma_cu: `${p}-HS-9003`,
      ho_ten_hs: `${p} Học sinh bẩn 003`,
      cong_no_phai_thu_dong: 300000,
      tien_thu_thua_dong: 0,
    }),
    {
      ket_qua: 'HOAN',
      ma_loi: 'HMT_NAP_HOC_SINH_CHUA_CO',
      ghi_chu: 'Học sinh lỗi ở tab 02 (khối 13)',
      vao: false,
    },
  );
  add(
    'soDu',
    { ...baseSd },
    { ket_qua: 'TRUNG', ma_loi: '', ghi_chu: 'Học sinh đã có dòng số dư', vao: false },
  );

  // 05 Cơ hội
  const ch = (n: number, extra: Row): Row => ({
    ...baseCh,
    ma_cu: phone(9, 100 + n),
    sdt_ph: phone(9, 100 + n),
    ...extra,
  });
  const chLoi = phone(9, 101);
  add('coHoi', ch(1, { giai_doan: 'Tư vấn' }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_GIAI_DOAN_SAI',
    ghi_chu: 'Giai đoạn ghi chữ, phải là mã L1–L8',
    vao: false,
  });
  add('coHoi', ch(2, { giai_doan: 'L3', nhom_con: 'L4A' }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NHOM_CON_SAI',
    ghi_chu: 'Nhóm con không thuộc giai đoạn',
    vao: false,
  });
  add('coHoi', ch(3, { nguon_goc: 'Marketing', nguon: 'Facebook Ads', medium: null }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_THIEU_NGUON',
    ghi_chu: 'Nguồn có kênh mà thiếu medium',
    vao: false,
  });
  add('coHoi', ch(4, { nguoi_phu_trach: u('khongco') }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NGUOI_PHU_TRACH_SAI',
    ghi_chu: 'Người phụ trách không có tài khoản',
    vao: false,
  });
  add('coHoi', ch(5, { ngay_tao: '2027-12-01' }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NGAY_SAI',
    ghi_chu: 'Ngày tạo ở tương lai',
    vao: false,
  });
  add(
    'coHoi',
    { ...baseCh },
    { ket_qua: 'TRUNG', ma_loi: '', ghi_chu: 'Lặp SĐT cơ hội đã nạp', vao: false },
  );

  // 06 Phiếu test
  const pt = (n: number, extra: Row): Row => ({
    ...basePt,
    ma_cu: `${p}-PT-9${pad(n, 3)}`,
    ...extra,
  });
  add('phieuTest', pt(1, { ho_ten_hs: `${p} Em không có trong cơ hội` }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_EM_CHUA_CO',
    ghi_chu: 'Tên em không có trong danh sách em của cơ hội',
    vao: false,
  });
  add('phieuTest', pt(2, { sdt_ph: chLoi }), {
    ket_qua: 'HOAN',
    ma_loi: 'HMT_NAP_CO_HOI_CHUA_CO',
    ghi_chu: 'Cơ hội của SĐT này lỗi ở tab 05 (giai đoạn sai)',
    vao: false,
  });
  add('phieuTest', pt(3, { trang_thai_phieu: 'Huỷ', ly_do_huy: null, diem: null }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_LY_DO_HUY_SAI',
    ghi_chu: 'Phiếu Huỷ thiếu lý do',
    vao: false,
  });
  add('phieuTest', pt(4, { trang_thai_phieu: 'Đang test' }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_TINH_TRANG_SAI',
    ghi_chu: 'Trạng thái phiếu lạ',
    vao: false,
  });
  add('phieuTest', pt(5, { trang_thai_phieu: 'Hoàn thành', diem: 11 }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_SO_SAI',
    ghi_chu: 'Điểm ngoài 0–10',
    vao: false,
  });
  add('phieuTest', pt(6, { gio_test: '18h' }), {
    ket_qua: 'LOI',
    ma_loi: 'HMT_NAP_GIO_SAI',
    ghi_chu: 'Giờ test phải dạng hh:mm',
    vao: false,
  });
  add(
    'phieuTest',
    { ...basePt },
    { ket_qua: 'TRUNG', ma_loi: '', ghi_chu: 'Lặp mã phiếu đã nạp', vao: false },
  );

  return { data: d, expects };
}

/** Số hệ thống dự kiến sau khi nạp bản bẩn: bộ sạch + dòng bẩn vào được hệ thống. */
export function expectedSystem(
  clean: Dataset,
  dirty: { data: Dataset; expects: Expect[] },
  coSo: string,
): Reconcile[] {
  const accepted: Dataset = structuredClone(clean);
  for (const e of dirty.expects) {
    if (!e.vao) continue;
    const row = dirty.data[e.tab][e.excelRow - 2];
    if (!row) continue;
    // Dòng vào hệ thống với giá trị khác file (lớp đã đóng: Chờ xếp lớp; giờ âm: 0 giờ).
    accepted[e.tab].push({ ...row, ...(e.he_thong ?? {}) });
  }
  return reconcile(accepted, coSo);
}

// ---------------------------------------------------------------------------
// Dựng tab
// ---------------------------------------------------------------------------

export function toSheets(d: Dataset): Sheet[] {
  return TAB_ORDER.map((key) => {
    const cols = COLUMNS[key];
    return {
      name: TAB_NAMES[key],
      rows: [cols, ...d[key].map((row) => cols.map((c) => row[c] ?? null))],
    };
  });
}

export function reconcileSheet(rows: Reconcile[]): Sheet {
  return {
    name: 'DOI_SOAT',
    rows: [
      ['co_so', 'chi_so', 'gia_tri', 'don_vi'],
      ...rows.map((x) => [x.co_so, x.chi_so, x.gia_tri, x.don_vi]),
    ],
  };
}
