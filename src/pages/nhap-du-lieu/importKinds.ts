// Các loại nạp dữ liệu cũ của màn Nhập (QT-18, chỉ Admin). Cột theo file mẫu HMT5_FILE_MAU_NAP_DU_LIEU_GIA.xlsx (từng tab xuất ra CSV UTF-8)
// và docs/nghiep-vu/nap-du-lieu.md. Mọi luật kiểm dòng nằm ở hàm trong cơ sở dữ liệu / Edge Function; giao diện chỉ kiểm tên cột.

export type ImportKind =
  'NGUOI_DUNG' | 'CO_HOI' | 'PHU_HUYNH' | 'HOC_SINH' | 'LOP' | 'GHI_DANH' | 'PHIEU_TEST' | 'SO_DU';

export type ImportKindConfig = {
  kind: ImportKind;
  title: string;
  description: string;
  /** Tên cột nhận (đúng như dòng đầu của file, chữ thường, không dấu). Cột khác trong file bị bỏ qua. */
  columns: string[];
  /** Cột bắt buộc có trong file (ô trống từng dòng do máy chủ kiểm). */
  required: string[];
  /** Gọi Edge Function (cần quyền máy chủ để tạo tài khoản) thay vì hàm DB. */
  viaFunction: boolean;
  /** Tên cột người trong kết quả (chỉ để đặt tên bảng). */
  subject: string;
  /** Loại đào tạo (D1e): gọi hàm import_training_records; kết quả có Cảnh báo và báo cáo lỗi theo loại. */
  training?: boolean;
};

export const IMPORT_KINDS: ImportKindConfig[] = [
  {
    kind: 'NGUOI_DUNG',
    title: 'Người dùng',
    description:
      'Nhân viên, giáo viên, trợ giảng. Tạo tài khoản, cấp mật khẩu tạm (hiện một lần để tải file).',
    columns: [
      'username',
      'ho_ten',
      'ma_nv',
      'vai_tro',
      'co_so_truy_cap',
      'trang_thai',
      'email',
      'quan_ly',
    ],
    required: ['username', 'ho_ten', 'vai_tro', 'co_so_truy_cap'],
    viaFunction: true,
    subject: 'Người dùng',
  },
  {
    kind: 'CO_HOI',
    title: 'Cơ hội',
    description:
      'Cơ hội kèm phụ huynh và lead gốc, đúng giai đoạn trong file. Nạp Người dùng trước (người phụ trách). Cơ hội từ L5 thiếu tên hoặc năm sinh học sinh vẫn nạp, đánh dấu thiếu thông tin học sinh.',
    columns: [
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
      'co_so_goc',
      'nguoi_phu_trach',
      'nguoi_phu_trach_goc',
      'tinh_trang_cu',
      'giai_doan',
      'nhom_con',
      'ngay_chot_don_sheet',
      'hinh_thuc',
      'ghi_chu',
    ],
    required: [
      'ma_cu',
      'ngay_tao',
      'ho_ten_ph',
      'sdt_ph',
      'nguon_goc',
      'nguon',
      'co_so',
      'nguoi_phu_trach',
      'giai_doan',
    ],
    viaFunction: false,
    subject: 'Phụ huynh',
  },
  {
    kind: 'PHU_HUYNH',
    title: 'Phụ huynh',
    description:
      'Hồ sơ phụ huynh theo mã cũ. Trùng mã cũ hoặc số điện thoại thì bỏ qua, không tự gộp.',
    columns: ['ma_cu', 'ho_ten', 'sdt', 'sdt_2', 'ho_ten_2', 'dia_chi', 'co_so', 'email', 'co_nap'],
    required: ['ma_cu', 'ho_ten', 'sdt', 'co_so'],
    viaFunction: false,
    subject: 'Phụ huynh',
  },
  {
    kind: 'HOC_SINH',
    title: 'Học sinh',
    description:
      'Hồ sơ học sinh theo mã cũ, gắn phụ huynh theo số điện thoại (nạp Phụ huynh trước).',
    columns: [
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
      'co_nap',
    ],
    required: ['ma_cu', 'ho_ten', 'ngay_sinh', 'sdt_ph', 'co_so'],
    viaFunction: false,
    subject: 'Học sinh',
  },
  {
    kind: 'LOP',
    title: 'Lớp',
    description:
      'Lớp học theo mã lớp cũ. Chỉ sinh buổi từ ngày chốt số dư của cơ sở (hoặc ngày khai giảng nếu muộn hơn); so_buoi là số buổi CÒN LẠI. Lớp đã đóng không nạp. Lớp chưa ghép được giáo viên vẫn nạp, có cảnh báo.',
    columns: [
      'ma_lop_cu',
      'loai_lop',
      'phan_loai',
      'trinh_do',
      'nam_hoc',
      'mon',
      'khoi',
      'lich_hoc',
      'so_buoi',
      'ma_gv',
      'ma_cskh',
      'gv_theo_thu',
      'ngay_khai_giang',
      'si_so_toi_da',
      'tinh_trang',
      'co_so',
      'hinh_thuc',
      'so_buoi_da_hoc',
      'tong_so_buoi',
    ],
    required: [
      'ma_lop_cu',
      'loai_lop',
      'nam_hoc',
      'mon',
      'khoi',
      'lich_hoc',
      'so_buoi',
      'tinh_trang',
      'co_so',
    ],
    viaFunction: false,
    subject: 'Lớp',
    training: true,
  },
  {
    kind: 'GHI_DANH',
    title: 'Ghi danh',
    description:
      'Ghi danh học sinh vào lớp kèm giờ còn lại và học phí còn dư (sinh một dòng Số dư đầu kỳ và một đơn đầu kỳ). Nạp Lớp và Học sinh trước. Dòng lỗi bỏ qua; dòng thiếu học sinh hoặc lớp là Hoãn, nạp lại sau.',
    columns: [
      'hoc_sinh_ma_cu',
      'ma_lop_cu',
      'tinh_trang_moi',
      'ngay_vao_lop',
      'thoi_luong_buoi',
      'gio_du_kien',
      'gio_da_hoc',
      'gio_con_lai',
      'hoc_phi_con_du_dong',
      'gio_da_hoc_cu',
      'nguon_tab',
      'nguon_dong',
      'ma_ghi_danh_cu',
      'mon',
      'bao_luu_tu',
      'bao_luu_den',
      'ngay_dung',
      'ly_do_dung',
    ],
    required: [
      'hoc_sinh_ma_cu',
      'ma_lop_cu',
      'tinh_trang_moi',
      'thoi_luong_buoi',
      'gio_du_kien',
      'gio_da_hoc',
      'gio_con_lai',
      'hoc_phi_con_du_dong',
    ],
    viaFunction: false,
    subject: 'Ghi danh',
    training: true,
  },
  {
    kind: 'PHIEU_TEST',
    title: 'Phiếu Test',
    description:
      'Phiếu Test đã làm, gắn vào cơ hội theo số điện thoại. Phiếu xong có điểm thành "Hoàn thành (dữ liệu cũ)". Nạp Cơ hội và Học sinh trước. Dòng lỗi không chặn dòng đúng.',
    columns: [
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
      'ghi_chu',
      'hinh_thuc_test',
      'cap_de',
      'gv_cham',
      'co_so_test',
      'trinh_do',
      'phan_loai',
      'nhan_xet',
      'nguoi_phu_trach',
    ],
    required: ['ma_cu', 'sdt_ph', 'ngay_test', 'ho_ten_hs', 'khoi', 'trang_thai_phieu'],
    viaFunction: false,
    subject: 'Phiếu Test',
    training: true,
  },
  {
    kind: 'SO_DU',
    title: 'Số dư',
    description:
      'Số dư tiền đầu kỳ theo học sinh: công nợ phải thu (ghi số âm trong sổ) và tiền thu thừa, tính bằng đồng. Giờ còn lại nạp ở Ghi danh. Dòng lỗi bỏ qua; dòng thiếu học sinh là Hoãn, nạp lại sau.',
    columns: ['hoc_sinh_ma_cu', 'cong_no_phai_thu_dong', 'tien_thu_thua_dong', 'ngay_chot'],
    required: ['hoc_sinh_ma_cu', 'cong_no_phai_thu_dong', 'tien_thu_thua_dong'],
    viaFunction: false,
    subject: 'Số dư',
    training: true,
  },
];

export function kindConfig(kind: ImportKind): ImportKindConfig {
  const found = IMPORT_KINDS.find((k) => k.kind === kind);
  if (!found) throw new Error(`Loại nạp không có: ${kind}`);
  return found;
}

/** Một dòng của bảng chọn loại (khung QT18_chon_loai): đủ 8 loại theo thứ tự nạp đã chốt; loại chưa có hàm nạp là "Sắp có", nút Nhập khoá. */
export type ImportKindRow = {
  title: string;
  description: string;
  /** Loại cần nạp trước (chữ hiển thị); "Không cần" nếu không phụ thuộc. */
  needs: string;
  /** null = Sắp có (chưa có hàm nạp). */
  kind: ImportKind | null;
  /** QT-L5: các loại phải nạp trước (khớp chữ ở `needs`); dùng để đánh dấu loại còn thiếu điều kiện. */
  needsKinds: ImportKind[];
};

// Thứ tự nạp (Q-209, anh OK 10/11): Người dùng, Lớp, Phụ huynh, Học sinh, Ghi danh, Số dư, Cơ hội, Phiếu test.
// Buổi học, Điểm danh chỉ để đối chiếu, không nạp. Lớp, Ghi danh, Số dư, Phiếu test: chờ hàm nạp (D1e, B2), nên "Sắp có".
export const IMPORT_KIND_ROWS: ImportKindRow[] = [
  {
    title: 'Người dùng',
    description:
      'Tài khoản nhân viên, giáo viên, trợ giảng. Nạp xong cấp mật khẩu tạm hàng loạt, hiện một lần.',
    needs: 'Không cần',
    needsKinds: [],
    kind: 'NGUOI_DUNG',
  },
  {
    title: 'Lớp',
    description: 'Lớp học và mã lớp cũ.',
    needs: 'Người dùng (giáo viên)',
    needsKinds: ['NGUOI_DUNG'],
    kind: 'LOP',
  },
  {
    title: 'Phụ huynh',
    description: 'Hồ sơ phụ huynh, khớp theo SĐT đã chuẩn hoá. Giữ mã cũ để tra cứu.',
    needs: 'Không cần',
    needsKinds: [],
    kind: 'PHU_HUYNH',
  },
  {
    title: 'Học sinh',
    description: 'Hồ sơ học sinh, khớp theo phụ huynh + tên + năm sinh. Giữ mã cũ.',
    needs: 'Phụ huynh',
    needsKinds: ['PHU_HUYNH'],
    kind: 'HOC_SINH',
  },
  {
    title: 'Ghi danh',
    description:
      'Ghi danh của học sinh vào lớp. Dòng lỗi bỏ qua, dòng thiếu học sinh hoặc lớp là Hoãn.',
    needs: 'Lớp, Học sinh',
    needsKinds: ['LOP', 'HOC_SINH'],
    kind: 'GHI_DANH',
  },
  {
    title: 'Số dư',
    description:
      'Số dư tiền đầu kỳ (công nợ, tiền thu thừa). Giờ nạp ở Ghi danh. Dòng lỗi bỏ qua, dòng thiếu học sinh là Hoãn.',
    needs: 'Phụ huynh, Học sinh',
    needsKinds: ['PHU_HUYNH', 'HOC_SINH'],
    kind: 'SO_DU',
  },
  {
    title: 'Cơ hội',
    description: 'Cơ hội tuyển sinh đang theo dõi.',
    needs: 'Phụ huynh, Học sinh',
    needsKinds: ['PHU_HUYNH', 'HOC_SINH'],
    kind: 'CO_HOI',
  },
  {
    title: 'Phiếu Test',
    description: 'Phiếu Test đã làm.',
    needs: 'Cơ hội, Học sinh',
    needsKinds: ['CO_HOI', 'HOC_SINH'],
    kind: 'PHIEU_TEST',
  },
];

// Giá trị mẫu GIẢ cho file mẫu (nút "Tải file mẫu"): không phải dữ liệu thật. Cột không có trong bảng này lấy chữ "ví dụ".
const SAMPLE_VALUES: Record<string, string> = {
  username: 'nguyen.van.a',
  ho_ten: 'Nguyễn Văn A',
  ma_nv: 'NV0001',
  vai_tro: 'SALES',
  co_so_truy_cap: 'CS5',
  trang_thai: 'DANG_DUNG',
  email: 'nguyen.van.a@example.com',
  quan_ly: 'tran.van.b',
  ma_cu: 'CU0001',
  sdt: '0900000001',
  sdt_2: '',
  sdt_ph: '0900000001',
  ho_ten_ph: 'Nguyễn Thị B',
  ho_ten_2: '',
  co_nap: '',
  dia_chi: 'Số 1 đường Mẫu',
  co_so: 'CS5',
  ngay_tao: '2026-01-15',
  ngay_sinh: '2012-05-20',
  nam_sinh: '2012',
  khoi: '6',
  giai_doan: 'L1',
  ma_lop_cu: '4M1',
  loai_lop: 'Lớp chung',
  phan_loai: 'CB',
  trinh_do: 'A',
  nam_hoc: '2627',
  mon: 'Toán',
  lich_hoc: 'Thứ 5 (19h00-21h00); Thứ 7 (18h30-20h30)',
  so_buoi: '20',
  ma_gv: '2001',
  ma_cskh: 'cskh.cs5',
  gv_theo_thu: 'T7=2002',
  ngay_khai_giang: '2026-09-01',
  si_so_toi_da: '15',
  tinh_trang: 'Đang chạy',
  hinh_thuc: 'Offline',
  so_buoi_da_hoc: '12',
  tong_so_buoi: '32',
  hinh_thuc_test: 'Online',
  cap_de: 'Cơ bản',
  gv_cham: 'GV0012',
  co_so_test: 'CS5',
  nhan_xet: 'Em làm tốt phần hình học',
  hoc_sinh_ma_cu: 'HS0001',
  ngay_test: '2026-09-14',
  gio_test: '17:30',
  ho_ten_hs: 'Nguyễn Văn C',
  diem: '7.5',
  trang_thai_phieu: 'Hoàn thành',
  cong_no_phai_thu_dong: '0',
  tien_thu_thua_dong: '0',
  tinh_trang_moi: 'Đang học',
  ngay_vao_lop: '2026-11-17',
  ma_ghi_danh_cu: 'GD0001',
  bao_luu_tu: '',
  bao_luu_den: '',
  ngay_dung: '',
  ly_do_dung: '',
  thoi_luong_buoi: '2.5',
  gio_du_kien: '50',
  gio_da_hoc: '20',
  gio_con_lai: '30',
  hoc_phi_con_du_dong: '0',
};

/** Ý nghĩa ngắn của từng cột nhận (bảng «Cột nhận của loại» ở bước Tải file, khung QT18_tai_file). Chỉ là mô tả, luật kiểm dòng nằm ở máy chủ. */
const COLUMN_MEANING: Record<string, string> = {
  co_so: 'Mã cơ sở (CS1 đến CS5)',
  co_so_goc: 'Cơ sở gốc trên Sheet (ví dụ ONLINE; trống nếu như cột Cơ sở)',
  co_so_truy_cap: 'Các cơ sở người dùng được vào, cách nhau dấu chấm phẩy',
  cong_no_phai_thu_dong: 'Công nợ phải thu, tính bằng đồng',
  danh_sach_em: 'Tên các học sinh, cách nhau dấu chấm phẩy',
  dia_chi: 'Địa chỉ',
  diem: 'Điểm bài test (dấu phẩy hoặc dấu chấm)',
  email: 'Email',
  ghi_chu: 'Ghi chú',
  co_nap:
    'Cờ nạp (để trống nếu không có): thieu_nam_sinh cho học sinh chưa có năm sinh, thieu_ten_ph cho phụ huynh chưa có tên',
  giai_doan: 'Giai đoạn cơ hội (L1 đến L8)',
  gio_con_lai: 'Số giờ còn lại',
  gio_da_hoc: 'Số giờ đã học',
  gio_da_hoc_cu: 'Số giờ đã học ở hệ thống cũ',
  gio_du_kien: 'Số giờ dự kiến của ghi danh',
  hoc_phi_con_du_dong: 'Học phí còn dư của ghi danh, tính bằng đồng (không còn thì ghi 0)',
  gio_test: 'Giờ test (hh:mm, giờ Việt Nam)',
  gioi_tinh: 'Giới tính (Nam hoặc Nữ)',
  ho_ten: 'Họ tên',
  ho_ten_2: 'Họ tên người thân thứ hai',
  ho_ten_hs: 'Họ tên học sinh',
  ho_ten_ph: 'Họ tên phụ huynh',
  hoc_sinh_ma_cu: 'Mã cũ của học sinh',
  khoi: 'Khối (1 đến 12)',
  lich_hoc: 'Lịch học các buổi trong tuần',
  loai_lop: 'Loại lớp',
  loai_truong: 'Loại trường',
  ly_do_huy: 'Lý do huỷ test',
  ma_cu: 'Mã cũ trên Sheet',
  ma_gv: 'Mã giáo viên',
  ma_cskh: 'Mã nhân viên cũ hoặc tên đăng nhập của CSKH phụ trách (đúng một người mới gắn)',
  gv_theo_thu:
    'Giáo viên theo thứ, không bắt buộc (ví dụ T3=2012; CN=2005); thứ không ghi dùng ma_gv',
  ma_lop_cu: 'Mã lớp cũ',
  hinh_thuc: 'Hình thức học (Ghi danh: trống là Offline; Cơ hội: trống để trống)',
  hinh_thuc_test: 'Hình thức test (trống: Không rõ, dữ liệu cũ)',
  cap_de: 'Cấp đề (trống: Không rõ, dữ liệu cũ)',
  gv_cham: 'Mã nhân viên cũ hoặc tên đăng nhập của giáo viên chấm',
  co_so_test: 'Mã hoặc tên cơ sở nơi test (trống: cơ sở của cơ hội)',
  nhan_xet: 'Nhận xét kết quả test (có cả ghi_chu thì ghi chú thành ghi chú của phiếu)',
  ma_nv: 'Mã nhân sự cũ (nạp Lớp ghép giáo viên theo mã này)',
  medium: 'Medium trong danh mục nguồn',
  mon: 'Môn học (trống là Toán)',
  nam_hoc: 'Năm học',
  nam_sinh: 'Năm sinh của học sinh',
  ngay_chot: 'Ngày chốt số dư (trống: theo tham số)',
  ngay_khai_giang: 'Ngày khai giảng (yyyy-mm-dd)',
  ngay_sinh: 'Ngày sinh (yyyy-mm-dd, hoặc chỉ năm yyyy)',
  ngay_tao: 'Ngày tạo (yyyy-mm-dd)',
  ngay_test: 'Ngày test (yyyy-mm-dd)',
  ngay_vao_lop: 'Ngày vào lớp (yyyy-mm-dd)',
  ma_ghi_danh_cu: 'Mã ghi danh cũ (trống: mã học sinh và mã lớp)',
  bao_luu_tu: 'Bảo lưu từ ngày (trống: ngày chốt)',
  bao_luu_den: 'Bảo lưu đến ngày (bắt buộc để có hạn bảo lưu)',
  ngay_dung: 'Ngày dừng học (yyyy-mm-dd, bắt buộc khi tình trạng Dừng)',
  ly_do_dung: 'Lý do dừng học (danh mục; trống: Lý do khác)',
  ngay_chot_don_sheet: 'Ngày chốt đơn trên Sheet (yyyy-mm-dd, chỉ cho nhóm con L8D)',
  nguoi_phu_trach:
    'Người phụ trách: mã cũ, tên đăng nhập hoặc email (Phiếu Test: trống thì theo cơ hội)',
  nguoi_phu_trach_goc: 'Người phụ trách ban đầu',
  nguon: 'Nguồn khách',
  nguon_dong: 'Số dòng trên Sheet gốc (bỏ qua)',
  nguon_goc: 'Nguồn gốc khách',
  nguon_tab: 'Tab trên Sheet gốc (bỏ qua)',
  nhom_con: 'Nhóm con của giai đoạn (L5, L6, L8 do hệ thống đặt, chữ cũ vào ghi chú)',
  nhu_cau: 'Nhu cầu của khách',
  phan_loai: 'Phân loại CB/NC (Lớp: phân loại lớp; Phiếu Test: phân loại đề xuất)',
  quan_ly: 'Tên đăng nhập của quản lý trực tiếp',
  sdt: 'Số điện thoại',
  sdt_2: 'Số điện thoại thứ hai',
  sdt_ph: 'Số điện thoại phụ huynh',
  si_so_toi_da: 'Sĩ số tối đa',
  so_buoi: 'Số buổi còn lại (từ ngày chốt)',
  so_buoi_da_hoc: 'Số buổi đã học ở hệ thống cũ (trống: đánh số buổi từ 1)',
  tong_so_buoi: 'Tổng số buổi của khoá (bằng đã học cộng còn lại)',
  thoi_luong_buoi: 'Số giờ mỗi buổi',
  tien_thu_thua_dong: 'Tiền thu thừa, tính bằng đồng',
  tinh_trang: 'Tình trạng',
  tinh_trang_cu: 'Tình trạng ở hệ thống cũ',
  tinh_trang_moi: 'Tình trạng ghi danh',
  trang_thai: 'Trạng thái tài khoản',
  trang_thai_phieu: 'Trạng thái phiếu Test',
  trinh_do: 'Trình độ S/A/B/C (Phiếu Test: trình độ đề xuất)',
  truong: 'Trường học',
  username: 'Tên đăng nhập',
  vai_tro: 'Vai trò (mã vai trò)',
};

export type ImportColumnRow = {
  name: string;
  meaning: string;
  required: boolean;
  example: string;
};

/** Các dòng bảng «Cột nhận của loại»: tên cột, ý nghĩa, bắt buộc hay tuỳ chọn, ví dụ giả (cùng giá trị với file mẫu). */
export function columnRows(config: ImportKindConfig): ImportColumnRow[] {
  return Array.from(new Set(config.columns)).map((name) => ({
    name,
    meaning: COLUMN_MEANING[name] ?? name,
    required: config.required.includes(name),
    example: SAMPLE_VALUES[name] ?? 'ví dụ',
  }));
}

/** Nội dung CSV của file mẫu: dòng tên cột (đúng cột hàm nạp nhận) và một dòng ví dụ giả. */
export function sampleCsvText(config: ImportKindConfig): string {
  const cols = Array.from(new Set(config.columns));
  const example = cols.map((c) => SAMPLE_VALUES[c] ?? 'ví dụ');
  return `${cols.join(',')}\n${example.join(',')}\n`;
}

/** QT-L5: chữ ô «Lần nạp gần nhất»: «18/20 dòng · Người nạp»; chưa nạp lần nào thì «Chưa nạp». */
export function importLastText(
  last: { rows_total: number; imported_count: number; importer_name: string | null } | undefined,
): string {
  if (!last) return 'Chưa nạp';
  const who = last.importer_name ? ` · ${last.importer_name}` : '';
  return `${last.imported_count}/${last.rows_total} dòng${who}`;
}

/** QT-L5: các loại cần nạp trước mà chưa nạp lần nào (theo tên hiển thị). Đang tải hoặc lỗi thì không kết luận (trả []). */
export function missingPrerequisites(
  row: ImportKindRow,
  loaded: ReadonlySet<string> | null,
): string[] {
  if (!loaded) return [];
  return row.needsKinds
    .filter((k) => !loaded.has(k))
    .map((k) => IMPORT_KIND_ROWS.find((r) => r.kind === k)?.title ?? k);
}
