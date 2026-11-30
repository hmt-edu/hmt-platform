# ĐỌC TRƯỚC

**Canvas:** HMT Cổng Giáo viên v2 (nhóm GV2-01 · Buổi dạy)
**Mã canvas:** `4GvGcaxjs44DSPFyuoehft` — https://claude.ai/artifact/4GvGcaxjs44DSPFyuoehft
**Phiên bản:** `1795977465-fe81`
**Ngày:** 30/11/2026
**Trạng thái:** GV2-01 đã duyệt và đăng. GV2-02 đến GV2-08 chưa vẽ.

## Danh sách khung (13)

| Mã khung (= tên file ảnh, .dc.html) | Màn | Mô tả |
|---|---|---|
| `GV2-01_nhap` | Buổi dạy · Nháp | Chưa có danh sách học sinh; nhập trước nội dung và BTVN, điểm danh và nhận xét còn khoá. |
| `GV2-01_chua_chot_ds` | Buổi dạy · Tới giờ mà chưa chốt danh sách | Nhãn đỏ «Chưa chốt danh sách», nút cam «Báo vận hành», chưa điểm danh được. |
| `GV2-01_dang_dien_ra` | Buổi dạy · Đã chốt, đang diễn ra | Điểm danh, BTVN; có «Lệch điểm danh» (chip Vận hành vàng, chữ «Lệch»); nhận xét mở sau giờ dạy. |
| `GV2-01_con_thieu` | Buổi dạy · Hết giờ, còn thiếu nhận xét | Đã chốt, còn 2 em thiếu nhận xét; dải cảnh báo có nút nhảy tới em còn thiếu. |
| `GV2-01_qua_han` | Buổi dạy · Quá hạn | Quá hạn hoàn tất 1 giờ 05; thẻ Hạn hoàn tất đỏ; còn thiếu nhận xét và BTVN. |
| `GV2-01_done_chua_xuat` | Buổi dạy · Done, chưa xuất báo cáo lớp | Done đúng hạn; thẻ «Báo cáo lớp: Chưa xuất»; nút chính cam «Xuất báo cáo lớp». |
| `GV2-01_done_dung_han` | Buổi dạy · Done, đã xuất báo cáo lớp | Thẻ «Đã xuất 22:50», tag «Đã xuất báo cáo lớp», nút phụ «Xuất lại»; cột «Đã xuất phiếu». |
| `GV2-01_ngan_keo` | Ngăn kéo nhận xét một em | Chấm 9 tiêu chí theo 5 mức, radar 3 trục, BTVN trạng thái + điểm, lời nhắn phụ huynh. |
| `GV2-01_ngan_keo_thieu_o` | Ngăn kéo nhận xét · thiếu ô | Banner lỗi và viền lỗi ở các tiêu chí chưa chọn mức. |
| `GV2-01_cham_theo_cot` | Chấm theo cột | Hàng nhóm, tiêu đề cột rút gọn + tooltip, thanh điền ô trống, lọc «Chỉ em còn thiếu», thanh mô tả mức. |
| `GV2-01_buoi_kiem_tra` | Buổi Kiểm tra | Điểm theo 3 nhóm (3/4/3, minh hoạ), thiết lập kiểm tra, điểm tổng tự tính. |
| `GV2-01_xac_nhan_vang` | Hộp xác nhận Có mặt → Vắng | Giữ dữ liệu nhưng không tính vào báo cáo và điểm TB; đổi lại Có mặt thì hiện lại (R-V2-36). |
| `GV2-01_dien_thoai` | Điện thoại 390 · Điểm danh | Thẻ từng em, lưới 4 nút cao 56px, thanh lưu dưới, tab bar 5 mục; chú giải gập thành nút «?». |

## Cách đọc
- Khung laptop rộng 1440, thanh bên thu gọn cho vừa bảng (bảng cuộn ngang nếu mở rộng). Chiều cao mỗi khung theo nội dung.
- Khung điện thoại rộng 390 (`GV2-01_dien_thoai`). Chỉ vẽ điểm danh; các màn còn lại của điện thoại làm sau khi laptop được duyệt.
- `anh/`: PNG từng khung. `khung/`: nguồn `.dc.html` từng khung, kèm `ds/hmt/` (CSS hệ thiết kế để mở khung độc lập; chạy cần `support.js` của trình Design, nên chủ yếu để đọc cấu trúc và class).

## Design System đã gắn
HMT Platform (https://claude.ai/artifact/FJx7TsZfJ3jaNwfjm5TTeu, bản `1791912510-469b`), namespace `hmt`. Khung dùng class `hmt-*` và biến CSS trong `hmt-tokens.css`.

## Lưu ý quan trọng
- **Mọi số trong khung là số minh hoạ** (điểm, giờ, tên học sinh, mã lớp, 3/4/3 của buổi Kiểm tra): không chép vào code hay test.
- Tên 9 tiêu chí và mô tả 5 mức là chữ mẫu theo migration 103, Admin sửa được.
- Canvas và luật (BA) khác nhau chỗ nào thì làm theo luật. Xem `GHI_CHU_CHO_CODE.md` mục (i).
