# Khuôn mẫu và công cụ gom CS4: đã sửa ngày 14/12/2026 và chỗ còn thiếu

Nguồn: lần chạy thật trên staging của Agent Migrate (CS4 Phase 1). Quy trình từng bước: `quy-trinh-nap-cs4-hoan-chinh.md`. Chỉ có số đếm, không tên, SĐT, id file.

## A. Đã sửa trong ngày (đã vào `main`)
| # | Vấn đề gặp ở file thật | Đã sửa thế nào | PR |
|---|---|---|---|
| 1 | Dòng đầu dữ liệu không phải dòng 2 (Hẹn test, Thông tin HS, Đang học có dòng ghi chú) | Cột `dong_du_lieu` trong `COT_NGUON` (mặc định dòng 3 cho các nhóm đó); `COT_NGUON` cũ phải xoá rồi dựng lại | #1301 |
| 2 | Tab MKT có cột `Valid` | Luật `VALID_FALSE`: dòng Valid = FALSE không tạo cơ hội, ghi `BO_QUA` lý do `VALID_FALSE`. 12/12 tab MKT của CS4 không có cột Valid nên luật không loại dòng nào | #1299 |
| 3 | Nguồn «Chuyển ngang» chưa có quy đổi | Quy đổi mẫu → Marketing / Transfer / Sibling Transfer | #1303 |
| 4 | Loại SĐT học sinh: «3. Đang học» nằm ở file Học phí, không ở file Các lớp; một nhóm chỉ đọc được MỘT file | Nhóm mới `SDT_HOC_SINH_DANG_HOC` (file Học phí, tab «3. Đang học», dữ liệu từ dòng 3, «SĐT(1)», «SĐT(2)»); `SDT_HOC_SINH` chỉ còn «1. Thông tin HS» của file Các lớp; `Gom.gs` gộp hai tập SĐT. Bài kiểm: SĐT chỉ có ở Đang học vẫn bị loại | #1342 |
| 5 | Tiêu đề SĐT học sinh thật là «SDT(1) - Mã», khuôn chỉ tìm «SDT(1);SĐT;SDT» | Thêm «SDT(1) - Mã» vào tiêu đề của nhóm | #1342 |
| 6 | Tình trạng gốc trống mà cơ hội ra giai đoạn trống: không có dòng cần xem (3 cơ hội) | Ghi `CAN_NGUOI_XEM` mức Sửa «Tình trạng gốc trống: cơ hội chưa có giai đoạn» (hoặc «quy đổi để trống») | #1342 |
| 7 | Cơ hội có dòng mới nhất là Hẹn test chỉ có `XUAT_PHIEU_TEST` trong `TRUY_VET`, nên đối soát «`XUAT_CO_HOI` = số dòng `05_COHOI`» lệch (309 so với 607) | Giữ cách ghi `TRUY_VET` (hợp đồng với đối soát); thêm chỉ số `so_co_hoi_dai_dien_la_dong_hen_test` (298); công thức đúng: `05_COHOI` = `XUAT_CO_HOI` + chỉ số này = số SĐT khác nhau | #1342 |
| 8 | 104/316 phiếu test không có tên con; hàm nạp bắt buộc tên | Tra chéo: dòng Hẹn test thiếu tên lấy tên ở dòng MKT cùng SĐT (mới nhất theo ngày); nhiều tên khác nhau → Lưu ý; cả hai thiếu → KHÔNG xuất phiếu, `TRUY_VET` ghi «thiếu tên con ở Hẹn test và MKT» (`BO_QUA`, hoặc `GOP_VAO` nếu là đại diện của cơ hội để cơ hội vẫn có dòng mang kỳ vọng). Kết quả CS4: cứu 1 phiếu, bỏ 107 phiếu (316 → 213) | #1342 |
| 9 | 1 phiếu thiếu khối: nạp sẽ lỗi `HMT_NAP_KHOI_SAI` mà không có dòng CAN (R3) | Phiếu vẫn xuất, ghi `CAN_NGUOI_XEM` mức Sửa (cột `khoi`) khi khối trống hoặc ngoài 1–12 | #1358 |
| 10 | Phiếu có tình trạng gốc trống: nạp sẽ lỗi `HMT_NAP_TINH_TRANG_SAI` (R6; 7 phiếu sau tra chéo) | Luật Chat chốt: có điểm → «Hoàn thành», không điểm → «Nháp»; cả hai ghi `CAN_NGUOI_XEM` mức Sửa (cột `trang_thai_phieu`) | #1358 |
| 11 | Xoá thử của công cụ dọn hỏng ở khoá ngoại: tệp bài test trong `stored_file` trỏ vào phiếu test (2 dòng) | Mở rộng phạm vi dọn sang `stored_file` (migration riêng, mức CAO, đã giao Code C) | #1362 |

## B. Cấu hình phải sửa tay ở máy chạy (không có trong mã) và nên đưa vào khuôn
- `ten_goi` của cơ sở phải liệt kê mọi cách ghi cơ sở trong nguồn (ví dụ «HMT4;HMT4-HĐ»); khuôn nên cảnh báo khi cột Cơ sở có giá trị chưa thuộc cơ sở nào.
- `QUY_DOI` mẫu của bộ giả còn nằm lại trong máy chạy (tên giả, tình trạng giả): phải xoá khi điền thật, nếu không khớp nhầm.
- Bảng người dùng (`CONFIG_USER`) dựng từ file nhân sự: chỉ đọc 7 cột (họ tên, trạng thái, phòng, ban, chức danh, mã nhân sự, có email hay không), không đọc CCCD, tài khoản ngân hàng, BHXH, lương, ngày sinh. Vai theo chức danh; email dùng địa chỉ quy ước staging, không đưa email cá nhân thật vào staging.

## C. Còn thiếu (thấy khi chạy; để Phase 2 không vấp lại)
1. **Đếm nhãn chưa quy đổi.** Để lập bảng `QUY_DOI` phải chạy hàm đếm tạm trong máy chạy (đếm tình trạng, nguồn, người phụ trách khác nhau trong nguồn, theo cơ sở), rồi gỡ hàm. Nên có mục menu chính thức «Đếm nhãn trong nguồn» chỉ ghi nhãn và số đếm ra tab tạm.
2. **Mỗi nhóm cột một file.** Cùng một loại thông tin ở hai file phải tách hai nhóm (như mục A4). Phase 2 có thể gặp lại ở nhóm khác (ví dụ tiền, ghi danh); nên cho phép một nhóm khai nhiều dòng file thay vì nhân nhóm.
3. **Cột Valid ở tab riêng.** Tab «Valid» riêng của file MKT thật chưa được công cụ đọc; 12/12 tab MKT của CS4 không có cột Valid, nên hiện không loại dòng nào. Cần chốt có đọc tab này không.
4. **Tên giáo viên chấm.** Phase 1 không có tài khoản giáo viên: `gv_cham` để trống và hàm nạp chỉ cảnh báo (133 phiếu có tên giáo viên dạng chữ trước tra chéo). Phase 2 phải có bảng quy đổi tên giáo viên → tài khoản và gán cơ sở (file nhân sự không ghi giáo viên ở cơ sở nào).
5. **Cứu thêm tên con.** Agent Migrate đo: lấy tên ở dòng Hẹn test khác cùng SĐT cứu thêm khoảng 4 phiếu. Chưa làm; xem có đáng không (chiều ngược cho cơ hội đã làm sẵn: danh sách em của cơ hội gom tên từ mọi dòng cùng SĐT).
6. **365/607 cơ hội không có tên em ở cả hai file.** Ghi `CAN_NGUOI_XEM` mức Lưu ý, không chặn nạp; vận hành cần danh sách này sau nạp để bổ sung.
7. **Nhãn gốc gần nghĩa nhưng khác ký tự** (ví dụ «Đã test, follow thêm» và «Đã Test - Follow thêm» chỉ khác dấu phẩy và gạch) phải có từng dòng riêng trong `QUY_DOI`. Nên có bước cảnh báo nhãn «giống nhau sau chuẩn hoá» để người điền đủ dòng.
8. **Lớp 3 đối soát mẫu học sinh** chưa làm: Phase 1 không có học sinh, tiền, giờ. Cần khi có phase học sinh.
9. **File nạp.** Nút «Xuất file nạp» cần quyền Drive mà manifest không cấp, nên phải tạo bảng tính mới bằng tay (Bước 9). Cần chốt: cấp thêm quyền cho riêng máy chạy, hay làm nút ghi ra bảng tính mới chỉ với quyền bảng tính (chưa kiểm cách nào khả thi).
10. **Phạm vi dọn.** Lỗi ở mục A11 cho thấy công cụ dọn chỉ biết bảng liệt kê; một bảng mới có khoá ngoại trỏ vào bảng trong phạm vi sẽ làm vướng lại. Nên có bài kiểm pgTAP quét mọi khoá ngoại trỏ vào bảng thuộc phạm vi dọn mà bảng nguồn chưa nằm trong phạm vi.
11. **Mẫu bảng `HMT_DANH_MUC`** (Sheet mẫu danh mục): bản trong repo không phải bản Chat dùng; Chat tự thêm «Transfer», «Sibling Transfer». Cần đồng bộ lại để lần sau không phải thêm tay.
12. **Hai tên gọi trùng người.** Người phụ trách ghi bằng tên gọi, có tên trùng nhiều người trong file nhân sự (3 người, chỉ 1 người ở văn phòng cơ sở và đang làm). Quy đổi `NHAN_VIEN` chỉ nên tự khớp khi duy nhất ở cơ sở và còn làm; còn lại để người chốt (hiện đang là «*» về quản lý cơ sở).

Số trong tài liệu này là số của lần chạy, dùng để hình dung, không chép vào code hay kiểm thử.
