# Apps Script «HMT chuẩn bị nạp» (KHO 3.7, thay HMT5_CHUAN_BI_IMPORT bản 03/11)

Mã: `scripts/apps-script/chuan-bi-nap/*.gs`. Script chạy trong **một bảng tính Google riêng của anh Trường** («HMT chuẩn bị nạp»), **chỉ đọc** các Sheet cũ của 5 cơ sở, gom và làm sạch thành các tab đúng khuôn nạp của hệ thống (sau migration 811–817), kèm tab `DOI_SOAT` và tab `CAN_NGUOI_XEM`. Claude Code không đọc Sheet thật: mã viết theo khuôn Sheet cũ ghi ở tab `MO_TA_COT` của `docs/van-hanh/mau/HMT5_FILE_MAU_NAP_DU_LIEU_GIA.xlsx`; tiêu đề cột thật anh chỉnh ở tab `COT_NGUON`, không phải sửa mã.

Chưa làm (chờ anh duyệt riêng): nút «tạo bản ẩn danh». Tab 07_BUOIHOC, 08_DIEMDANH (chỉ đối chiếu, nằm ở từng file lớp) không gom.

## Cài (một lần)
1. Tạo bảng tính mới trên Drive của anh, đặt tên «HMT chuẩn bị nạp» (để cùng thư mục với nơi muốn nhận file xuất).
2. Tiện ích mở rộng › Apps Script. Xoá `Code.gs` mặc định. Tạo 5 tệp, dán nội dung đúng tên: `Khuon.gs`, `LamSach.gs`, `DocNguon.gs`, `Gom.gs`, `Menu.gs` (lấy từ repo, thư mục `scripts/apps-script/chuan-bi-nap/`). Lưu.
3. Cài đặt dự án: múi giờ `Asia/Ho_Chi_Minh`, bật «V8».
4. Tải lại bảng tính: có menu **HMT chuẩn bị nạp**. Lần đầu chạy Google hỏi quyền (đọc bảng tính anh có quyền, tạo bảng tính mới, di chuyển tệp trong Drive): đồng ý bằng tài khoản của anh.

## Cấu hình (tab tạo bằng mục 1 của menu; đã có thì không ghi đè)
- **`CAU_HINH_CO_SO`**: 5 dòng CS1…CS5, **một khuôn chung**. `ten_goi`: các cách Sheet cũ ghi cơ sở (ví dụ `HMT5-MĐ; HMT5`), cách nhau «;». `bat` = Có để gom cơ sở đó (CS5 trước, anh chốt 08/12). `file_cac_lop`, `file_hen_test`, `file_hoc_phi`, `file_nguoi_dung`: đường dẫn hoặc id Google Sheet của cơ sở (file người dùng có thể dùng chung). `ngay_chot`: để tham khảo. `don_vi_tien`: 1000 (Sheet ghi nghìn đồng).
- **`COT_NGUON`** (dùng chung 5 cơ sở): mỗi dòng một khoá mã cần đọc: `nhom`, `khoa`, `file` (CAC_LOP, HEN_TEST, HOC_PHI, NGUOI_DUNG), `tab_nguon` (dấu `*` khớp mọi chữ, ví dụ `Lead MKT T*`), `dong_tieu_de`, `tieu_de` (các tên cột có thể có, cách «;»), `dien_tiep` (Có: ô trống lấy ô trên, cho ô gộp, nhãn nhóm), `gop` (Có: nối mọi cột khớp thành một ô, dùng cho ghi chú). **Sửa `tieu_de` cho đúng Sheet thật**, không đổi `nhom`, `khoa`.
- **`QUY_DOI`**: `muc`, `gia_tri_cu`, `gia_tri_moi`, `nhap_tron`. Mục:
  - `HOC_SINH` tình trạng cũ → một trong 8 tình trạng ghi danh (bắt buộc có).
  - `LOP_TINH_TRANG` (Mở → Đang chạy, Đóng → Đã đóng), `MON`, `HINH_THUC`, `VAI_TRO` (tên vai trò → mã).
  - `NGUON` chữ cũ → `loại nguồn|nguồn|medium` (ví dụ `Marketing|Facebook Ads|Facebook Ads: Inbox`).
  - `CO_HOI` tình trạng cũ → `giai đoạn|nhóm con` (mã L1…L8; L5, L6, L8 hệ thống tự đặt nhóm con).
  - `TEST` tình trạng phiếu → `trạng thái|mã lý do huỷ` (Huỷ cần lý do, ví dụ `Huỷ|L5M`).
  - `NHAN_VIEN` tên gọi → tên đăng nhập.
  - `PHUONG` phường cũ → phường mới: **chỉ đổi khi `nhap_tron` = Có** (phường cũ nhập trọn vào một phường mới); phường bị chia thì giữ nguyên và ghi vào `CAN_NGUOI_XEM`.
- **`KHUON_HE_THONG`** (không bắt buộc): mỗi dòng một tab, cột A tên tab (`03_LOP`…), các cột sau là tiêu đề của file mẫu tải từ màn Nhập dữ liệu. Có tab này thì «Soát khuôn» so khuôn script với khuôn hệ thống.

## Dùng
1. **Soát khuôn** (mục 2): tab `KET_QUA_SOAT` ghi từng cơ sở, nhóm, tab nguồn: ĐỦ, THIẾU TIÊU ĐỀ (bắt buộc), KHÔNG CÓ TAB, KHÔNG MỞ ĐƯỢC FILE; và chỗ khuôn script lệch khuôn hệ thống. Sửa `COT_NGUON` đến khi không còn dòng bắt buộc thiếu.
2. **Gom và làm sạch** (mục 3): ghi các tab `00_NGUOIDUNG`, `03_LOP`, `01_PHUHUYNH`, `02_HOCSINH`, `04_GHIDANH`, `09_SODU`, `05_COHOI`, `06_PHIEUTEST`, `DOI_SOAT`, `CAN_NGUOI_XEM` (ghi đè lần trước).
3. Xem `CAN_NGUOI_XEM`: `muc` = **Sửa** (để nguyên thì hệ thống báo Lỗi/Hoãn dòng đó) hoặc **Lưu ý** (vẫn nạp được). Sửa ở **Sheet nguồn** hoặc `QUY_DOI`, rồi chạy lại mục 3.
4. **Xuất file nạp** (mục 4): tạo bảng tính mới `HMT_FILE_NAP_<ngày giờ>` cùng thư mục, chỉ gồm các tab nạp và `DOI_SOAT` (không có `CAN_NGUOI_XEM`, cấu hình). Tải về .xlsx rồi nạp ở màn Nhập dữ liệu › Nạp cả bộ.

File nguồn, bảng tính chuẩn bị và file xuất chứa dữ liệu thật: chỉ để trên Drive của anh, không gửi qua chat, không đưa lên staging.

## Làm sạch tự động
SĐT (bỏ ký tự lạ, +84/84 → 0, 9 số thêm 0, ô hai số tách thành số thứ hai); ngày về `yyyy-mm-dd` (ô ngày, `dd/mm/yyyy`, `d/m/yy`; ô chỉ ngày/tháng lấy năm từ tên tab); ngày sinh chỉ năm vẫn giữ (Lưu ý); tiền nghìn đồng → đồng (bỏ dấu ngăn nghìn); tên cơ sở → mã; lịch học về dạng `Thứ 7 (14h30-17h00); CN (08h00-10h00)`; giờ test `17h30` → `17:30`; điểm `7,5đ` → 7.5 (ô bị Sheet đổi thành ngày → ngày.tháng, Lưu ý); mã giáo viên, mã nhân viên lấy phần trước «-»; khối từ mã lớp; phân loại «Cơ bản/Nâng cao» → CB/NC; phường cũ → mới khi nhập trọn.

## Luật gom (theo hàm nạp sau 811–817 và quyết định 08/12)
- Người dùng: **không xuất Admin** (16:43 câu 8); nhiều cơ sở: Lưu ý (cơ sở đầu là chính).
- Lớp: lớp hai buổi (ô Lớp gộp hai dòng) nối hai lịch; lớp đóng **vẫn xuất** để hệ thống ghi nhận lớp đóng (không nạp lớp, ghi danh còn giờ vào Chờ xếp lớp); mã lớp cũ trùng giữa hai cơ sở: Sửa.
- Phụ huynh: một SĐT một phụ huynh; tên trống → «PH của <tên học sinh>».
- Học sinh: cùng SĐT + tên không dấu + ngày sinh là một em; mã cũ `M-Tên-1234`, thiếu số đuôi → `SĐT|tên không dấu|ngày sinh`.
- Ghi danh: mỗi dòng thông tin học sinh là một ghi danh; giờ còn lại phải bằng dự kiến − đã học; Đang học, Bảo lưu cần ngày vào lớp; hai ghi danh cùng em cùng lớp cần cột mã ghi danh cũ (`khoa` ma_ghi_danh).
- **Học phí còn dư** (`hoc_phi_con_du_dong`, bắt buộc, anh chốt 23:49): lấy cột «Học Phí còn dư» của file học phí, **không gộp vào tiền thu thừa** (khác bản 03/11). Em chỉ một ghi danh còn giờ: gán thẳng; nhiều ghi danh còn giờ: để trống, Sửa (chia tay, script không tự chia); em không có ở file học phí: để trống, Sửa.
- Số dư: «Còn phải TT» dương là công nợ, âm là tiền thu thừa (đồng); dòng 0 không xuất.
- Cơ hội: một SĐT một cơ hội; cùng SĐT nhiều tháng giữ dòng mới nhất, gộp danh sách em (tối đa 5); ngày chỉ có số ngày lấy tháng-năm từ tên tab «Lead MKT T9-2026».
- Phiếu test: mã cũ `SĐT|ngày|tên không dấu`; Hoàn thành không điểm → Chờ GV chấm; không có cơ hội hoặc hồ sơ học sinh cùng SĐT và tên: Lưu ý (hệ thống Hoãn).
- `DOI_SOAT` theo khuôn hệ thống (mig 816), đếm như hệ thống sau khi nạp: lớp đóng không tính; ghi danh của lớp đóng không tính Đang học; phiếu test tính khi có cơ hội.

## Kiểm thử
`scripts/apps-script/chuan-bi-nap/chuan-bi-nap.test.ts` (Vitest, bảng tính giả, dữ liệu giả): từng hàm làm sạch và một lượt gom đủ 8 tab + `DOI_SOAT` + `CAN_NGUOI_XEM`. Chưa chạy trên Sheet thật: anh chạy Soát khuôn trước rồi báo lại chỗ thiếu tiêu đề.
