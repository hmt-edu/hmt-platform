# ĐỌC TRƯỚC

**Canvas:** HMT Cổng Giáo viên v2 (GV2-01 đến GV2-08)
**Mã canvas:** `4GvGcaxjs44DSPFyuoehft` — https://claude.ai/artifact/4GvGcaxjs44DSPFyuoehft
**Phiên bản:** bản đăng 30/11/2026 (v7). GV2-01 nhập lần đầu ở #914 (bản `1795977465-fe81`).
**Ngày:** 30/11/2026
**Trạng thái:** GV2-01 đến GV2-08 đã duyệt và đăng (46 khung). 3 khung hộp thoại GV2-01 (`hop_thoai_*`) chưa đăng, chưa nhập.

## Lưu ý quan trọng (đọc trước khi code)
- **Mọi số trong khung là số minh hoạ** (điểm, giờ, tên học sinh, mã lớp, ngày, 3/4/3 của buổi Kiểm tra, tỉ lệ): không chép vào code hay test.
- **Nhãn «Đã xuất báo cáo lớp» là TRUNG TÍNH** (xám, biểu tượng tải xuống), không phải success. Bảng nhãn cũ ghi success là sai (xem `GHI_CHU_CHO_CODE.md` mục 1).
- **R-GV-26 Chuyên cần** = (Có mặt + Đi muộn) ÷ số buổi đã điểm danh; vắng có phép và không phép đều ở mẫu số (`GHI_CHU_CHO_CODE.md` mục 2).
- **Quy ước ghi buổi:** mọi chỗ hiện tên buổi kèm thứ và ngày: «Buổi 20 · T2 30/11»; chip giờ «T2 30/11 · 18:00–19:30» (mục 3).
- Tên 9 tiêu chí và mô tả 5 mức là chữ mẫu theo migration 103, Admin sửa được.
- Canvas và luật (BA, `docs/spec/04`) khác nhau chỗ nào thì làm theo luật; ghi chỗ vênh vào PR.

## Danh sách khung (46)

### GV2-01 Buổi dạy (13)
11 khung giữ bản nhập ở #914; `done_dung_han`, `buoi_kiem_tra` thay bằng bản đăng 30/11 v7.

| Mã khung (= tên file .dc.html) | Màn | Mô tả |
|---|---|---|
| `GV2-01_nhap` | Buổi dạy · Nháp | Chưa có danh sách học sinh; nhập trước nội dung và BTVN, điểm danh và nhận xét còn khoá. |
| `GV2-01_chua_chot_ds` | Buổi dạy · Tới giờ mà chưa chốt danh sách | Nhãn đỏ «Chưa chốt danh sách», nút cam «Báo vận hành», chưa điểm danh được. |
| `GV2-01_dang_dien_ra` | Buổi dạy · Đã chốt, đang diễn ra | Điểm danh, BTVN; có «Lệch điểm danh» (chip Vận hành vàng, chữ «Lệch»); nhận xét mở sau giờ dạy. |
| `GV2-01_con_thieu` | Buổi dạy · Hết giờ, còn thiếu nhận xét | Đã chốt, còn 2 em thiếu nhận xét; dải cảnh báo có nút nhảy tới em còn thiếu. |
| `GV2-01_qua_han` | Buổi dạy · Quá hạn | Quá hạn hoàn tất 1 giờ 05; thẻ Hạn hoàn tất đỏ; còn thiếu nhận xét và BTVN. |
| `GV2-01_done_chua_xuat` | Buổi dạy · Done, chưa xuất báo cáo lớp | Done đúng hạn; thẻ «Báo cáo lớp: Chưa xuất»; nút chính cam «Xuất báo cáo lớp». |
| `GV2-01_ngan_keo` | Ngăn kéo nhận xét một em | Chấm 9 tiêu chí theo 5 mức, radar 3 trục, BTVN trạng thái + điểm, lời nhắn phụ huynh. |
| `GV2-01_ngan_keo_thieu_o` | Ngăn kéo nhận xét · thiếu ô | Banner lỗi và viền lỗi ở các tiêu chí chưa chọn mức. |
| `GV2-01_cham_theo_cot` | Chấm theo cột | Hàng nhóm, tiêu đề cột rút gọn + tooltip, thanh điền ô trống, lọc «Chỉ em còn thiếu», thanh mô tả mức. |
| `GV2-01_xac_nhan_vang` | Hộp xác nhận Có mặt → Vắng | Giữ dữ liệu nhưng không tính vào báo cáo và điểm TB; đổi lại Có mặt thì hiện lại (R-V2-36). |
| `GV2-01_dien_thoai` | Điện thoại 390 · Điểm danh | Thẻ từng em, lưới 4 nút cao 56px, thanh lưu dưới, tab bar 5 mục; chú giải gập thành nút «?». |
| `GV2-01_done_dung_han` | Buổi dạy · Done đúng hạn, đã xuất báo cáo lớp | bản đăng 30/11 v7 |
| `GV2-01_buoi_kiem_tra` | Buổi Kiểm tra | bản đăng 30/11 v7 |

### GV2-02 đến GV2-08 (33)

| Mã khung (= tên file .dc.html) | Màn |
|---|---|
| `GV2-02_phieu_em` | Phiếu từng em (ảnh 1080px) |
| `GV2-02_phieu_a4_t1` | Phiếu từng em (in A4) · một trang |
| `GV2-02_bao_cao_lop` | Báo cáo lớp (nhóm Zalo) |
| `GV2-03_lich_tuan` | Lịch dạy · Lịch tuần (mặc định) |
| `GV2-03_lich_thang` | Lịch dạy · Lịch tháng |
| `GV2-03_danh_sach` | Lịch dạy · Danh sách (góc nhìn Việc còn nợ) |
| `GV2-03_kanban` | Lịch dạy · Kanban theo trạng thái |
| `GV2-03_loc_mo_rong` | Lịch dạy · Thanh lọc mở rộng |
| `GV2-04_day_du` | Trang chủ · Đủ dữ liệu |
| `GV2-04_khong_co_buoi` | Trang chủ · Hôm nay không có buổi |
| `GV2-04_xong_het_viec` | Trang chủ · Đã xong hết việc |
| `GV2-05_danh_sach_lop` | Lớp học · Danh sách lớp |
| `GV2-05_chi_tiet_lop` | Lớp học · Chi tiết lớp (smart button) |
| `GV2-05_tab_hoc_sinh` | Lớp học · Tab Học sinh |
| `GV2-05_ho_so_dashboard` | Lớp học · Hồ sơ học sinh dạng dashboard (20 buổi) |
| `GV2-05_ho_so_loc_thoi_gian` | Lớp học · Hồ sơ học sinh · Đã lọc 5 buổi gần nhất |
| `GV2-05_ho_so_rong` | Lớp học · Hồ sơ học sinh mới (trạng thái rỗng) |
| `GV2-05_ho_so_tab_chuyen_can` | Lớp học · Hồ sơ học sinh · Tab Chuyên cần |
| `GV2-05_ho_so_tab_nhan_xet` | Lớp học · Hồ sơ học sinh · Tab Nhận xét |
| `GV2-05_ho_so_tab_btvn` | Lớp học · Hồ sơ học sinh · Tab BTVN |
| `GV2-05_ho_so_tab_kiem_tra` | Lớp học · Hồ sơ học sinh · Tab Bài kiểm tra |
| `GV2-05_ho_so_tab_loi_nhan` | Lớp học · Hồ sơ học sinh · Tab Lời nhắn |
| `GV2-06_bang_ticket` | Hỗ trợ · Bảng ticket |
| `GV2-06_kanban_ticket` | Hỗ trợ · Kanban 7 trạng thái |
| `GV2-06_tao_yeu_cau` | Hỗ trợ · Tạo yêu cầu (điền sẵn) |
| `GV2-06_chi_tiet_ticket` | Hỗ trợ · Chi tiết ticket |
| `GV2-07_gio_day` | Báo cáo · Giờ dạy |
| `GV2-07_dung_han` | Báo cáo · Đúng hạn tách khâu |
| `GV2-07_lop_hoc` | Báo cáo · Lớp học |
| `GV2-07_hoc_sinh` | Báo cáo · Học sinh |
| `GV2-07_xuat_ph` | Báo cáo · Xuất báo cáo |
| `GV2-08_crm_chi_tiet_buoi` | CRM · Chi tiết buổi học (smart button Nhận xét buổi) |
| `GV2-08_crm_ds_buoi` | CRM · Danh sách buổi học (cột Nhãn) |

## Cách đọc
- Khung laptop rộng 1440; phiếu ảnh 1080, phiếu A4 794; khung điện thoại 390 (`GV2-01_dien_thoai`).
- `khung/`: nguồn `.dc.html` từng khung, kèm `ds/hmt/` (CSS hệ thiết kế) và `assets/hmt-logo-cropped.svg` (logo trong phiếu, báo cáo lớp). Mở khung cần `support.js` của trình Design, nên chủ yếu để đọc cấu trúc và class.
- `anh/`: PNG của 13 khung GV2-01 bản #914. Khung GV2-02..08 chưa có PNG (không nhập ảnh lớn); hai PNG `GV2-01_done_dung_han`, `GV2-01_buoi_kiem_tra` là bản cũ, đọc theo `.dc.html`.

## Design System đã gắn
HMT Platform (https://claude.ai/artifact/FJx7TsZfJ3jaNwfjm5TTeu, bản `1791912510-469b`), namespace `hmt`. Khung dùng class `hmt-*` và biến CSS trong `hmt-tokens.css`.
