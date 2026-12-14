# Nạp CS4 Phase 1: kiểm trước khi nạp và đối soát ba lớp

Dành cho Agent Migrate. Không dán tên, SĐT, id file thật vào chat, log, repo; chỉ báo số đếm và mã lý do. Biên bản điền theo mẫu `docs/van-hanh/mau/A-1314-BIEN-BAN.md`.

## 1. Chuẩn bị (một lần)
1. File máy chạy có đủ 5 tệp mã bản MỚI NHẤT trên main (DocNguon, Gom, Khuon, LamSach, Menu). Dán lại cả 5, không dán thiếu tệp.
2. Tab `COT_NGUON` bản cũ: XOÁ rồi chạy «Tạo tab cấu hình» để có cột `dong_du_lieu` (Hẹn test, Thông tin HS, Đang học = 3). Kiểm: cột K có số 3 ở nhóm PHIEU_TEST, SDT_HOC_SINH và SDT_HOC_SINH_DANG_HOC; còn dòng `CO_HOI_MKT | valid`.
3. `CAU_HINH_CO_SO` dòng CS4: bật = Có; file_cac_lop, file_hen_test, file_mkt và file_hoc_phi (để đọc tab «3. Đang học») điền; phase = 1; tu_ngay = 2026-01-01; quan_ly = tên đăng nhập quản lý; ten_goi = các cách Sheet cũ ghi cơ sở. (file_nguoi_dung để trống ở Phase 1.)
4. `QUY_DOI` có: NGUON (mẫu + «Chuyển ngang»), NHAN_VIEN (tên cũ → tên đăng nhập; người nghỉ → `*`), CO_HOI (tình trạng cũ → giai đoạn), TEST (nếu cần).

## 2. Chạy
1. «Soát khuôn»: mọi dòng THIẾU «(bắt buộc)» phải bằng 0 trước khi gom. «thiếu tiêu đề (không bắt buộc)» chấp nhận (mon, hinh_thuc, cap_de ở tab Hẹn test).
2. «Gom và làm sạch». Không bấm «Xuất file nạp» trong máy chạy (cần quyền Drive).

## 3. Đối soát 3 lớp
- Lớp 1 — nguồn ↔ TRUY_VET: với mỗi tab nguồn đã đọc, số dòng TRUY_VET của tab = số dòng có dữ liệu của tab đó (không tính tiêu đề, dòng ghi chú/trống). Tab ngoài mẫu (Báo cáo, Chi tiết, Lead Workshop, Ebook, Học miễn phí, tháng 2025) phải KHÔNG có dòng nào.
- Lớp 2 — TRUY_VET ↔ tab xuất: số dòng `05_COHOI` = số `XUAT_CO_HOI` + `so_co_hoi_dai_dien_la_dong_hen_test` (cơ hội có dòng mới nhất là Hẹn test chỉ ghi `XUAT_PHIEU_TEST`, nên đếm riêng `XUAT_CO_HOI` thấp hơn là ĐÚNG); số `XUAT_PHIEU_TEST` = số dòng `06_PHIEUTEST` (cộng dòng gộp «cùng em cùng ngày»); mỗi `GOP_VAO` trỏ về một SĐT có dòng xuất; `BO_QUA` đều có lý do (trước tu_ngay, đã là học sinh, không SĐT hợp lệ, cơ sở khác/ONLINE, VALID_FALSE).
- Lớp 3 — tab xuất ↔ `DOI_SOAT` / `DOI_SOAT_PHASE1`: so_co_hoi = số dòng 05_COHOI; tổng `so_co_hoi_nguoi:*` = so_co_hoi; `so_sdt_khac_nhau` = số SĐT khác nhau ở các dòng xuất; `so_dong_VALID_FALSE` = số dòng BO_QUA lý do VALID_FALSE. Sau khi nạp lên staging: đếm cơ hội/phiếu test của CS4 trên hệ thống phải bằng DOI_SOAT (qua màn Nhập dữ liệu, không đọc dữ liệu thật ra log).

## 4. Chỗ dễ sai
- COT_NGUON cũ chưa xoá → dòng ghi chú dưới tiêu đề bị đọc như dữ liệu (SĐT «Điền đủ» thành lỗi).
- SĐT mất số 0 (9 số) đã tự thêm 0; SĐT khác 10 số sau chuẩn → `không có SĐT hợp lệ`: xem số lượng, nhiều bất thường thì báo.
- Nguồn lạ chưa có quy đổi → nguồn để trống + CAN_NGUOI_XEM (không phải lỗi): gom số lượng theo chữ nguồn gốc, báo anh bổ sung QUY_DOI.
- Tình trạng «Đã test» không đoán giai đoạn (vào CAN_NGUOI_XEM).
- Valid = FALSE không tạo cơ hội. Valid ở tab riêng (chưa rõ) thì công cụ chưa đọc: báo Chat.
- Dòng MKT cơ sở khác/ONLINE không gán tự động.
- Dừng nếu: THIẾU bắt buộc ≠ 0, lớp 1 lệch, hoặc BO_QUA «không có SĐT hợp lệ» quá nhiều so với tổng.

## 5. Chạy script đối soát ba lớp (`scripts/doi-soat/ba-lop-cli.ts`)
Script chỉ ĐỌC file đã xuất, không gọi mạng, không giữ khoá. Các bước trên máy anh sau khi nạp lên staging:
1. Gọi `app.import_reconcile` với các dòng tab `DOI_SOAT` (màn Nhập dữ liệu › Nạp cả bộ đã gọi sẵn); lưu kết quả JSON (`{rows:[…]}`) ra file.
2. Gọi `app.import_export_check` (mig 870) cho `CO_HOI` và `PHIEU_TEST` của CS4 với cùng một muối; lưu JSON.
3. Đặt muối vào biến môi trường (không gõ vào dòng lệnh): `export HMT_DOI_SOAT_SALT=…`
4. `node scripts/doi-soat/ba-lop-cli.ts --doi-soat ketqua-reconcile.json --truy-vet <file xlsx hoặc csv có tab TRUY_VET> --co-hoi co-hoi.json --phieu-test phieu-test.json --mau 20 --ra <thư mục>`
5. Đọc bảng in ra và file `BA_LOP.txt`: lớp 1 (đếm bản ghi, KHỚP/LỆCH/SAI), lớp 2 (tiền, giờ; Phase 1 «không áp dụng»), lớp 3 (mẫu 20 bản ghi, từng trường), kèm số chỗ lệch toàn bộ. Thoát 0 là đạt; 1 là lệch (xem `BANG_LECH.csv` của `so-sanh.ts` để biết chi tiết từng dòng); 2 là thiếu tham số.
6. Mẫu cố định theo muối nên chạy lại ra cùng mẫu. Từ Phase có học sinh, lớp 3 mở rộng sang mẫu học sinh (chưa làm; Phase 1 không có học sinh, tiền, giờ).
