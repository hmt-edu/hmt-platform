# Kết luận so canvas ghi tay (nguồn phụ cho bảng 197 màn)

Các kết luận dưới đây trước đây được sửa tay thẳng vào `docs/ke-hoach/man-hinh-theo-trang-thai.md` (chủ yếu đợt so lại 20–23/11), nên mỗi lần chạy lại `scripts/man-hinh-theo-trang-thai.ts` là mất. Từ 08/12 chuyển về đây để script đọc.

Cách dùng: script lấy cột «Kết luận» đúng như ghi (không đoán từ chữ), so ngày với các bảng đối chiếu khác: **bảng nào mới hơn thì thắng**. Ngày «—» là không rõ ngày, mọi bảng đối chiếu có ngày đều thắng dòng đó. Kết luận chỉ được là: `Đúng`, `Gần đúng`, `Lệch → đã sửa`, `Lệch (chưa sửa)`.

Có kết luận mới (so lại canvas) thì ghi vào bảng đối chiếu của nhóm màn, hoặc sửa dòng ở đây kèm ngày; không sửa tay bảng 197 màn.

| Mã | Kết luận | Ngày | Ghi chú |
|---|---|---|---|
| CHUNG-08 | Đúng | 2026-11-23 | khớp tiêu đề, một câu chung, nút «Quay lại đăng nhập», dòng «Cần hỗ trợ đăng nhập»; không nói lý do hay thời gian khoá (S03-18) |
| TS-02 | Gần đúng | 2026-11-23 | so chữ lại (11 khung): chữ nhãn, nút, hộp khớp; phần còn lại là dữ liệu mẫu |
| TS-03 | Gần đúng | 2026-11-23 | so chữ lại (khung TS03): khớp |
| TS-04 | Đúng | 2026-11-23 | so chữ lại (khung TS04): khớp |
| TS-06 | Gần đúng | 2026-11-23 | so chữ lại (6 khung): khớp, cảnh báo «Lead này đã có N cơ hội đang dùng» dựng từ mẫu chữ |
| TS-08 | Gần đúng | 2026-11-23 | so chữ lại (24 khung): khung gộp nhóm «Liên hệ và học sinh», code tách hai nhóm; khung TS08_loi_mang chữ riêng, code báo lỗi mạng chung (lib/db.ts) |
| TS-09 | Đúng | 2026-11-23 | so chữ lại (5 khung TS09, TS09a..d): khớp bước chọn nhóm con, lý do |
| TS-10 | Đúng | 2026-11-23 | so chữ lại (3 khung): khớp |
| TS-13 | Đúng | 2026-11-23 | so chữ lại (khung TS13): khớp |
| TS-15 | Gần đúng | 2026-11-23 | so chữ lại (3 khung): khớp |
| TS-17 | Gần đúng | 2026-11-23 | so chữ lại (khung TS17): khớp |
| KH-08 | Đúng | 2026-11-23 | đúng luật và khuôn K08 (xem trước từng em, loại trừ, xác nhận, hoàn tác theo tham số, chỉ Admin); không có khung canvas |
| BH-04 | Đúng | 2026-11-23 | so khung BH02_tu_choi |
| BH-10 | Gần đúng | 2026-11-23 | khung BH05_huy thêm câu minh hoạ «Chưa thu tiền.» |
| BH-11 | Đúng | 2026-11-23 | so khung BH02_bh11 |
| TC-06 | Đúng | 2026-11-23 | so khung bản ghi TC02_huy |
| TC-12 | Đúng | 2026-11-23 | đúng luật (có In, Tải PDF); không có khung |
| TC-14 | Gần đúng | 2026-11-23 | danh sách và lịch sử đúng luật; nút «Cấn vào đơn mới» nằm ở đơn hàng (TC-16); không có khung |
| TC-15 | Lệch (chưa sửa) | 2026-11-23 | đúng nhãn (TC15, _tai, _trong, _khong_quyen); khung có nút «Xuất» ở đầu trang, màn chưa có (cần hàm xuất có nhật ký như BC-08) |
| TC-04 | Lệch (chưa sửa) | 2026-12-08 | còn thiếu cột «Xử lý»; đang sửa ở KHO-VIEC 1.9 (Code C); gộp xong thì sửa dòng này |
| TC-16 | Đúng | 2026-11-23 | đúng luật (hộp K08, tối đa theo số dư và còn phải thu); không có khung |
| CH-04 | Lệch → đã sửa | 2026-12-08 | theo code: cột «Áp dụng cho» (migration 476), nút «Lịch sử thay đổi» (migration 601), «Giá trị» và «Mức tối đa» hai cột riêng; còn vênh có chủ đích theo DB: không có kiểu «Số tiền cố định» |
| CH-05 | Đúng | 2026-11-23 | 7 khung: khớp chữ, nút, hộp Tạo bản mới/Ngừng, trạng thái trống/tải/quyền |
| CH-06 | Gần đúng | 2026-11-23 | 7 khung: khớp; lệch có chủ đích: kéo tay nắm → nút Lên/Xuống; «Nhập từ file» chỉ nút mờ (thiếu khuôn T5) |
| CH-07 | Gần đúng | 2026-11-23 | 7 khung: khớp; lệch luật: tab Câu mẫu theo R-V2-39; chưa có Ngừng/Dùng lại tiêu chí (khung không có nút) |
| BC-08 | Lệch (chưa sửa) | 2026-11-23 | 5 khung: khớp bảng, thẻ tổng, trống, tải; chưa có «Xuất CSV»; chữ trang không quyền chưa theo khung |
| BC-09 | Lệch (chưa sửa) | 2026-11-23 | 8 khung: khớp bảng, trống, tải; chưa có Chốt tháng, trạng thái Chưa chốt/Đã chốt, hộp Chốt, Xuất CSV |
| GD-02 | Gần đúng | 2026-11-20 | so lại (#412, #446) |
| LOP-02 | Gần đúng | 2026-11-21 | so lại (#407, #420, #471) |
| LOP-03 | Gần đúng | 2026-11-21 | so lại (#407) |
| LOP-04 | Gần đúng | 2026-11-21 | gộp vào LOP-03, so cùng LOP-03 |
| LOP-07 | Gần đúng | 2026-11-21 | gộp vào LOP-03, so cùng LOP-03 |
| LOP-10 | Gần đúng | 2026-11-21 | gộp vào LOP-03, so cùng LOP-03 |
| LOP-09 | Gần đúng | — | #415 |
| CS-04 | Gần đúng | — | so khung CSN03 (#264); chưa mở staging |
| CS-08 | Gần đúng | — | so khung CSN05, CSN06 (#268, #295, #390); chưa mở staging |
| CS-09 | Gần đúng | — | so khung CSN06b (#237, #295); chưa mở staging |
| GV-01 | Gần đúng | 2026-12-11 | dựng lại theo canvas «Cổng Giáo viên» 10/12 (#1234): thanh bên sáng, có chuông; menu giữ đủ 5 mục (canvas vẽ 2) |
| GV-02 | Gần đúng | 2026-12-11 | S01 Trang chủ theo canvas 10/12 (#1234): số tổng quan theo tháng, không đường xu hướng; không dòng «Buổi quá hạn» (R-V2-37) |
| GV-03 | Gần đúng | 2026-12-11 | S02, S02a–c Lịch dạy theo canvas 10/12 (#1234): thanh tìm và bộ lọc giữ khuôn danh sách chung |
| GV-04 | Gần đúng | 2026-12-11 | S03 Buổi dạy theo canvas 10/12 (#1236): không chip «Xin nghỉ» (R-DD-05); thanh bước theo canvas (#1239); có «Buổi trước», «BTVN cần chấm», tổng số buổi (#1238, #1242) |
| GV-05 | Gần đúng | 2026-12-11 | S05 Điểm danh theo canvas 10/12 (#1236): không ô «Ghi chú», không «Lưu nháp», «Làm lại» (tự lưu) |
| GV-06 | Gần đúng | 2026-12-11 | S06 Nội dung buổi theo canvas 10/12 (#1237): không trình soạn chữ (dữ liệu là các dòng); không «Đây là buổi Kiểm tra» (loại buổi do vận hành đặt); không ô «Không giao BTVN» (R-V2-35) |
| GV-07 | Gần đúng | 2026-12-11 | S07 Nhận xét theo canvas 10/12 (#1237): laptop bảng cả lớp; không «Xem mô tả tiêu chí», «Đánh dấu đã xong»; BTVN buổi trước chấm ở bước «Chấm BTVN cũ». S08 Chấm kiểm tra (#1237): laptop mỗi em một dòng |
| GV-08 | Gần đúng | 2026-12-11 | S09 Chấm BTVN theo canvas 10/12 (#1237, #1239): điểm thang 1–5 theo R-GV-11 (canvas vẽ thang 10); không «Làm lại», «Lưu nháp» (tự lưu) |
