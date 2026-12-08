/**
 * HMT · Chuẩn bị nạp dữ liệu (KHO 3.7). Thay HMT5_CHUAN_BI_IMPORT bản 03/11.
 * Khuôn file nạp của hệ thống (sau migration 811–817) và khuôn các tab cấu hình. Không có dữ liệu thật trong mã.
 * Hướng dẫn cài và dùng: docs/van-hanh/apps-script-chuan-bi-nap.md.
 */

/** Tab xuất theo đúng thứ tự nạp (mig 816). Cột có dấu * là bắt buộc phải có tiêu đề. */
var KHUON_NAP = [
  {
    tab: '00_NGUOIDUNG',
    cot: [
      'username*',
      'ho_ten*',
      'ma_nv',
      'vai_tro*',
      'co_so_truy_cap*',
      'trang_thai',
      'email',
      'quan_ly',
    ],
  },
  {
    tab: '03_LOP',
    cot: [
      'ma_lop_cu*',
      'loai_lop*',
      'phan_loai',
      'trinh_do',
      'nam_hoc*',
      'mon*',
      'khoi*',
      'lich_hoc*',
      'thoi_luong_buoi',
      'so_buoi*',
      'so_buoi_da_hoc',
      'tong_so_buoi',
      'ma_gv',
      'ngay_khai_giang',
      'si_so_toi_da',
      'tinh_trang*',
      'hinh_thuc',
      'co_so*',
      'nguon_tab',
      'nguon_dong',
    ],
  },
  {
    tab: '01_PHUHUYNH',
    cot: [
      'ma_cu*',
      'ho_ten*',
      'sdt*',
      'sdt_2',
      'ho_ten_2',
      'dia_chi',
      'email',
      'co_so*',
      'nguon_tab',
      'nguon_dong',
    ],
  },
  {
    tab: '02_HOCSINH',
    cot: [
      'ma_cu*',
      'ho_ten*',
      'ngay_sinh*',
      'gioi_tinh',
      'sdt_ph*',
      'truong',
      'loai_truong',
      'khoi*',
      'ghi_chu',
      'co_so*',
      'nguon_tab',
      'nguon_dong',
    ],
  },
  {
    tab: '04_GHIDANH',
    cot: [
      'ma_ghi_danh_cu',
      'hoc_sinh_ma_cu*',
      'sdt_ph',
      'ho_ten_hs',
      'ma_lop_cu*',
      'mon',
      'tinh_trang_moi*',
      'ngay_vao_lop',
      'thoi_luong_buoi*',
      'gio_da_hoc_cu',
      'gio_du_kien*',
      'gio_da_hoc*',
      'gio_con_lai*',
      'hoc_phi_con_du_dong*',
      'bao_luu_tu',
      'bao_luu_den',
      'ngay_chot',
      'nguon_tab',
      'nguon_dong',
    ],
  },
  {
    tab: '09_SODU',
    cot: [
      'hoc_sinh_ma_cu*',
      'ho_ten_hs',
      'cong_no_phai_thu_dong*',
      'tien_thu_thua_dong*',
      'ngay_chot',
      'nguon_tab',
      'nguon_dong',
    ],
  },
  {
    tab: '05_COHOI',
    cot: [
      'ma_cu*',
      'ngay_tao*',
      'ho_ten_ph*',
      'sdt_ph*',
      'sdt_2',
      'danh_sach_em',
      'nam_sinh',
      'khoi',
      'truong',
      'dia_chi',
      'nhu_cau',
      'nguon_goc*',
      'nguon*',
      'medium',
      'co_so*',
      'nguoi_phu_trach*',
      'nguoi_phu_trach_goc',
      'tinh_trang_cu',
      'giai_doan*',
      'nhom_con',
      'ghi_chu',
      'nguon_tab',
      'nguon_dong',
    ],
  },
  {
    tab: '06_PHIEUTEST',
    cot: [
      'ma_cu*',
      'sdt_ph*',
      'sdt_2',
      'ngay_test*',
      'gio_test',
      'ho_ten_hs*',
      'khoi*',
      'mon',
      'diem',
      'trang_thai_phieu*',
      'ly_do_huy',
      'hinh_thuc_test',
      'cap_de',
      'gv_cham',
      'ghi_chu',
      'nguon_tab',
      'nguon_dong',
    ],
  },
];

/** Tên các tab của bảng tính chuẩn bị. */
var TAB = {
  CO_SO: 'CAU_HINH_CO_SO',
  COT: 'COT_NGUON',
  QUY_DOI: 'QUY_DOI',
  KHUON_HT: 'KHUON_HE_THONG',
  XEM: 'CAN_NGUOI_XEM',
  SOAT: 'KET_QUA_SOAT',
  DOI_SOAT: 'DOI_SOAT',
};

/** Cột của tab cấu hình 5 cơ sở: một dòng một cơ sở, cùng một khuôn. */
var COT_CO_SO = [
  'ma_co_so',
  'ten_goi',
  'bat',
  'file_cac_lop',
  'file_hen_test',
  'file_hoc_phi',
  'file_nguoi_dung',
  'ngay_chot',
  'don_vi_tien',
];

/** Cột của tab ánh xạ cột nguồn (dùng chung cho 5 cơ sở). */
var COT_COT_NGUON = [
  'nhom',
  'khoa',
  'file',
  'tab_nguon',
  'dong_tieu_de',
  'tieu_de',
  'dien_tiep',
  'gop',
];

/** Cột của tab quy đổi giá trị. */
var COT_QUY_DOI = ['muc', 'gia_tri_cu', 'gia_tri_moi', 'nhap_tron', 'ghi_chu'];

/**
 * Ánh xạ mặc định: nhóm nguồn (một dòng nguồn ra một dòng đích), khoá dùng trong mã, file nguồn, tab nguồn (dấu * khớp mọi chữ),
 * dòng tiêu đề, các tiêu đề có thể có (cách nhau «;»). Theo khuôn Sheet cũ ghi ở tab MO_TA_COT của file mẫu
 * docs/van-hanh/mau/HMT5_FILE_MAU_NAP_DU_LIEU_GIA.xlsx. Anh sửa tiêu đề cho đúng Sheet thật trên tab COT_NGUON.
 */
var COT_NGUON_MAU = [
  // Người dùng: HMT_CONFIG_USER › CONFIG_USER
  ['NGUOI_DUNG', 'username', 'NGUOI_DUNG', 'CONFIG_USER', 1, 'username', '', ''],
  ['NGUOI_DUNG', 'ho_ten', 'NGUOI_DUNG', 'CONFIG_USER', 1, 'ho_ten', '', ''],
  ['NGUOI_DUNG', 'ma_nv', 'NGUOI_DUNG', 'CONFIG_USER', 1, 'ma_nv', '', ''],
  ['NGUOI_DUNG', 'vai_tro', 'NGUOI_DUNG', 'CONFIG_USER', 1, 'ROLE;vai_tro', '', ''],
  ['NGUOI_DUNG', 'co_so_truy_cap', 'NGUOI_DUNG', 'CONFIG_USER', 1, 'co_so_truy_cap', '', ''],
  ['NGUOI_DUNG', 'trang_thai', 'NGUOI_DUNG', 'CONFIG_USER', 1, 'trang_thai', '', ''],
  ['NGUOI_DUNG', 'email', 'NGUOI_DUNG', 'CONFIG_USER', 1, 'email_dang_nhap;email', '', ''],
  ['NGUOI_DUNG', 'quan_ly', 'NGUOI_DUNG', 'CONFIG_USER', 1, 'quan_ly', '', ''],
  // Lớp: CÁC LỚP › LỊCH LỚP
  ['LOP', 'nhom_lop', 'CAC_LOP', 'LỊCH LỚP', 1, 'Loại;Nhóm', 'Có', ''],
  ['LOP', 'mon', 'CAC_LOP', 'LỊCH LỚP', 1, 'Môn', 'Có', ''],
  ['LOP', 'lop', 'CAC_LOP', 'LỊCH LỚP', 1, 'Lớp', '', ''],
  ['LOP', 'lich_hoc', 'CAC_LOP', 'LỊCH LỚP', 1, 'Lịch học', '', ''],
  ['LOP', 'thoi_luong', 'CAC_LOP', 'LỊCH LỚP', 1, 'Thời lượng', '', ''],
  ['LOP', 'giao_vien', 'CAC_LOP', 'LỊCH LỚP', 1, 'Giáo viên', '', ''],
  ['LOP', 'ngay_kg', 'CAC_LOP', 'LỊCH LỚP', 1, 'Ngày KG', '', ''],
  ['LOP', 'si_so', 'CAC_LOP', 'LỊCH LỚP', 1, 'Sĩ số tối đa', '', ''],
  ['LOP', 'tinh_trang', 'CAC_LOP', 'LỊCH LỚP', 1, 'Tình Trạng;Tình trạng', '', ''],
  ['LOP', 'phan_loai', 'CAC_LOP', 'LỊCH LỚP', 1, 'Phân loại;CB/NC', '', ''],
  ['LOP', 'trinh_do', 'CAC_LOP', 'LỊCH LỚP', 1, 'Trình độ', '', ''],
  ['LOP', 'so_buoi', 'CAC_LOP', 'LỊCH LỚP', 1, 'Số buổi còn lại;Số buổi', '', ''],
  ['LOP', 'so_buoi_da_hoc', 'CAC_LOP', 'LỊCH LỚP', 1, 'Số buổi đã học', '', ''],
  ['LOP', 'tong_so_buoi', 'CAC_LOP', 'LỊCH LỚP', 1, 'Tổng số buổi', '', ''],
  ['LOP', 'nam_hoc', 'CAC_LOP', 'LỊCH LỚP', 1, 'Năm học', '', ''],
  ['LOP', 'hinh_thuc', 'CAC_LOP', 'LỊCH LỚP', 1, 'Mô hình;Hình thức', '', ''],
  // Học sinh, phụ huynh, ghi danh: CÁC LỚP › 1. Thông tin HS (mỗi dòng là một ghi danh)
  ['HOC_SINH', 'sdt1', 'CAC_LOP', '1. Thông tin HS', 1, 'SDT(1)', '', ''],
  ['HOC_SINH', 'sdt2', 'CAC_LOP', '1. Thông tin HS', 1, 'SDT(2)', '', ''],
  ['HOC_SINH', 'ph1', 'CAC_LOP', '1. Thông tin HS', 1, 'PH (01)', '', ''],
  ['HOC_SINH', 'ph2', 'CAC_LOP', '1. Thông tin HS', 1, 'PH (02)', '', ''],
  ['HOC_SINH', 'email_ph', 'CAC_LOP', '1. Thông tin HS', 1, 'Email PH;Email', '', ''],
  ['HOC_SINH', 'dia_chi', 'CAC_LOP', '1. Thông tin HS', 1, 'Địa chỉ', '', ''],
  ['HOC_SINH', 'ma_hs', 'CAC_LOP', '1. Thông tin HS', 1, 'Mã HS chốt (02);Mã HS', '', ''],
  ['HOC_SINH', 'ten_hs', 'CAC_LOP', '1. Thông tin HS', 1, 'Họ và tên HS', '', ''],
  [
    'HOC_SINH',
    'ngay_sinh',
    'CAC_LOP',
    '1. Thông tin HS',
    1,
    'Ngày/tháng/năm (Sinh nhật);Sinh nhật',
    '',
    '',
  ],
  ['HOC_SINH', 'gioi_tinh', 'CAC_LOP', '1. Thông tin HS', 1, 'Giới tính', '', ''],
  ['HOC_SINH', 'truong', 'CAC_LOP', '1. Thông tin HS', 1, 'Trường đang học', '', ''],
  ['HOC_SINH', 'loai_truong', 'CAC_LOP', '1. Thông tin HS', 1, 'Loại trường', '', ''],
  ['HOC_SINH', 'khoi', 'CAC_LOP', '1. Thông tin HS', 1, 'Khối', '', ''],
  ['HOC_SINH', 'muc_tieu', 'CAC_LOP', '1. Thông tin HS', 1, 'Mục tiêu/Lưu ý', '', ''],
  ['HOC_SINH', 'ma_ghi_danh', 'CAC_LOP', '1. Thông tin HS', 1, 'Mã ghi danh', '', ''],
  ['HOC_SINH', 'ma_lop', 'CAC_LOP', '1. Thông tin HS', 1, 'Mã lớp', '', ''],
  ['HOC_SINH', 'mon', 'CAC_LOP', '1. Thông tin HS', 1, 'Môn học', '', ''],
  ['HOC_SINH', 'tinh_trang', 'CAC_LOP', '1. Thông tin HS', 1, 'Tình trạng', '', ''],
  ['HOC_SINH', 'ngay_vao_lop', 'CAC_LOP', '1. Thông tin HS', 1, 'Chi tiết;Ngày vào lớp', '', ''],
  ['HOC_SINH', 'thoi_luong', 'CAC_LOP', '1. Thông tin HS', 1, 'Thời lượng/buổi (h)', '', ''],
  ['HOC_SINH', 'da_hoc_cu', 'CAC_LOP', '1. Thông tin HS', 1, 'Đã học (h)', '', ''],
  ['HOC_SINH', 'du_kien', 'CAC_LOP', '1. Thông tin HS', 1, 'Dự kiến học được (h)', '', ''],
  ['HOC_SINH', 'da_hoc', 'CAC_LOP', '1. Thông tin HS', 1, 'Đã học được (h)', '', ''],
  ['HOC_SINH', 'con_lai', 'CAC_LOP', '1. Thông tin HS', 1, 'Còn lại', '', ''],
  ['HOC_SINH', 'bao_luu_tu', 'CAC_LOP', '1. Thông tin HS', 1, 'Bảo lưu từ', '', ''],
  ['HOC_SINH', 'bao_luu_den', 'CAC_LOP', '1. Thông tin HS', 1, 'Bảo lưu đến', '', ''],
  // Học phí: HỌC PHÍ › Thông tin HS (một dòng một học sinh)
  ['HOC_PHI', 'sdt', 'HOC_PHI', 'Thông tin HS', 1, 'SDT;SĐT', '', ''],
  ['HOC_PHI', 'ten_hs', 'HOC_PHI', 'Thông tin HS', 1, 'Họ và tên HS;Họ và tên', '', ''],
  ['HOC_PHI', 'con_phai_tt', 'HOC_PHI', 'Thông tin HS', 1, 'Còn phải TT', '', ''],
  ['HOC_PHI', 'hoc_phi_con_du', 'HOC_PHI', 'Thông tin HS', 1, 'Học Phí còn dư', '', ''],
  // Cơ hội: HẸN TEST › Lead MKT T5…T9-2026 (tiêu đề dòng 3)
  ['CO_HOI', 'ngay', 'HEN_TEST', 'Lead MKT T*', 3, 'Ngày', '', ''],
  ['CO_HOI', 'ho_ten_ph', 'HEN_TEST', 'Lead MKT T*', 3, 'Họ và tên PH', '', ''],
  ['CO_HOI', 'sdt_ph', 'HEN_TEST', 'Lead MKT T*', 3, 'SĐT PH', '', ''],
  ['CO_HOI', 'sdt_hs', 'HEN_TEST', 'Lead MKT T*', 3, 'SĐT HS', '', ''],
  ['CO_HOI', 'ten_hs', 'HEN_TEST', 'Lead MKT T*', 3, 'Họ và tên HS', '', ''],
  ['CO_HOI', 'lop', 'HEN_TEST', 'Lead MKT T*', 3, 'Lớp', '', ''],
  ['CO_HOI', 'truong', 'HEN_TEST', 'Lead MKT T*', 3, 'Trường', '', ''],
  ['CO_HOI', 'nguon', 'HEN_TEST', 'Lead MKT T*', 3, 'Nguồn', '', ''],
  ['CO_HOI', 'co_so', 'HEN_TEST', 'Lead MKT T*', 3, 'Cơ sở', '', ''],
  ['CO_HOI', 'nguoi_phu_trach', 'HEN_TEST', 'Lead MKT T*', 3, 'Người phụ trách', '', ''],
  ['CO_HOI', 'tinh_trang', 'HEN_TEST', 'Lead MKT T*', 3, 'Tình trạng', '', ''],
  ['CO_HOI', 'nhu_cau', 'HEN_TEST', 'Lead MKT T*', 3, 'Nhu cầu KH', '', ''],
  [
    'CO_HOI',
    'ghi_chu',
    'HEN_TEST',
    'Lead MKT T*',
    3,
    'Note TVTS;Liên hệ lần 1;Liên hệ lần 2;Liên hệ lần 3;Chi tiết;Ghi chú',
    '',
    'Có',
  ],
  // Phiếu test: HẸN TEST › HMT5 Hẹn test …
  ['PHIEU_TEST', 'ngay', 'HEN_TEST', '*Hẹn test*', 1, 'Ngày', 'Có', ''],
  ['PHIEU_TEST', 'gio', 'HEN_TEST', '*Hẹn test*', 1, 'Giờ', 'Có', ''],
  ['PHIEU_TEST', 'sdt', 'HEN_TEST', '*Hẹn test*', 1, 'SĐT', '', ''],
  ['PHIEU_TEST', 'ten_con', 'HEN_TEST', '*Hẹn test*', 1, 'Họ và tên con', '', ''],
  ['PHIEU_TEST', 'lop', 'HEN_TEST', '*Hẹn test*', 1, 'Lớp', '', ''],
  ['PHIEU_TEST', 'mon', 'HEN_TEST', '*Hẹn test*', 1, 'Môn', '', ''],
  ['PHIEU_TEST', 'diem', 'HEN_TEST', '*Hẹn test*', 1, 'Điểm test đầu vào', '', ''],
  ['PHIEU_TEST', 'tinh_trang', 'HEN_TEST', '*Hẹn test*', 1, 'Tình trạng', '', ''],
  ['PHIEU_TEST', 'gv_cham', 'HEN_TEST', '*Hẹn test*', 1, 'GV Chấm', '', ''],
  ['PHIEU_TEST', 'hinh_thuc', 'HEN_TEST', '*Hẹn test*', 1, 'Hình thức', '', ''],
  ['PHIEU_TEST', 'cap_de', 'HEN_TEST', '*Hẹn test*', 1, 'Cấp đề', '', ''],
  ['PHIEU_TEST', 'ghi_chu', 'HEN_TEST', '*Hẹn test*', 1, 'Ghi chú', '', ''],
];

/** Quy đổi mẫu (chỉ các mục chung, không có tên người thật). Anh bổ sung NGUON, NHAN_VIEN, CO_HOI, TEST, PHUONG theo Sheet thật. */
var QUY_DOI_MAU = [
  ['HOC_SINH', 'Đang học', 'Đang học', '', 'tình trạng cũ → 8 tình trạng ghi danh'],
  ['HOC_SINH', 'Chưa học', 'Đã xếp lớp', '', ''],
  ['HOC_SINH', 'Bảo lưu', 'Bảo lưu', '', 'cần ngày vào lớp và ngày bảo lưu đến'],
  ['HOC_SINH', 'Nghỉ', 'Dừng', '', ''],
  ['LOP_TINH_TRANG', 'Mở', 'Đang chạy', '', ''],
  [
    'LOP_TINH_TRANG',
    'Đóng',
    'Đã đóng',
    '',
    'lớp đóng: hệ thống không nạp, ghi danh còn giờ vào Chờ xếp lớp',
  ],
  ['MON', 'TOÁN', 'Toán', '', 'khối từ 7 nên ghi Đại số / Hình học'],
  ['MON', 'VĂN', 'Ngữ văn', '', ''],
  ['MON', 'ANH', 'Tiếng Anh', '', ''],
  ['VAI_TRO', 'Giáo viên', 'TEACHER', '', 'tên vai trò → mã'],
  ['VAI_TRO', 'Trợ giảng', 'TA', '', ''],
  ['VAI_TRO', 'Tư vấn tuyển sinh', 'SALES', '', ''],
  ['VAI_TRO', 'CSKH', 'CSKH', '', ''],
  ['VAI_TRO', 'Kế toán', 'ACCOUNTANT', '', ''],
  ['VAI_TRO', 'Trưởng cơ sở', 'BRANCH_MANAGER', '', ''],
  ['HINH_THUC', 'OFF', 'Offline', '', ''],
  ['HINH_THUC', 'ON', 'Online', '', ''],
  ['HINH_THUC', 'ONL', 'Online', '', ''],
  ['TEST', 'Đã test', 'Hoàn thành', '', 'không có điểm thì thành Chờ GV chấm'],
  ['TEST', 'Hủy test', 'Huỷ|L5M', '', 'dạng «trạng thái|mã lý do huỷ»'],
  [
    'NGUON',
    'Page T9',
    'Marketing|Facebook Ads|Facebook Ads: Inbox',
    '',
    'dạng «loại nguồn|nguồn|medium»',
  ],
  ['CO_HOI', 'Tiềm năng LV1', 'L4|L4A', '', 'dạng «giai đoạn|nhóm con»'],
  ['NHAN_VIEN', 'Tư vấn Mẫu', 'tuvanmau', '', 'tên gọi trong Sheet → tên đăng nhập'],
  [
    'PHUONG',
    'Phường Cũ Mẫu',
    'Phường Mới Mẫu',
    'Có',
    'chỉ đổi khi phường cũ nhập TRỌN vào phường mới',
  ],
];

/** Tách cột bắt buộc «*». */
function khuonTab_(tab) {
  for (var i = 0; i < KHUON_NAP.length; i++) {
    if (KHUON_NAP[i].tab === tab) {
      var cot = KHUON_NAP[i].cot.map(function (c) {
        return c.replace('*', '');
      });
      var batBuoc = KHUON_NAP[i].cot
        .filter(function (c) {
          return c.indexOf('*') >= 0;
        })
        .map(function (c) {
          return c.replace('*', '');
        });
      return { tab: tab, cot: cot, batBuoc: batBuoc };
    }
  }
  throw new Error('Không có khuôn tab ' + tab);
}
