# CH-04 Chính sách chiết khấu và quà tặng (không migration)

Trang `/crm/cau-hinh/chiet-khau` (máy tính), canvas 9933 khung `CH04_chinh`, `CH04_loi`. Luật R-TIEN-29 (chiết khấu: % hoặc giờ tặng, cộng dồn, có trần), R-TIEN-30 (quà tặng giá 0 đ, không vào trần), R-TIEN-14 (Ngừng thì không hiện ở chỗ chọn mới, đơn cũ giữ giá trị đã chụp, không xoá), R-TIEN-36.
Hai tab Chiết khấu và Quà tặng; bảng (tên, kiểu hoặc loại quà, mức tối đa, hiệu lực, nhóm gói, cơ sở, cần duyệt, trạng thái), hộp Thêm và Sửa, Ngừng và Dùng lại. Đọc `app.discount_policy`, `app.gift_policy` (kèm gói quà), danh mục `PACKAGE_TYPE`; ghi qua `app.save_discount_policy`, `app.save_gift_policy`, `app.set_config_active` (quyền Cấu hình bán hàng, DB kiểm).
Mã chính sách sinh từ tên; sửa không đổi mã. Trạng thái theo ngày giờ Việt Nam: Đang áp dụng, Chưa tới hạn, Hết hạn, Ngừng.
Chính sách «Ưu đãi linh hoạt» (hệ thống, R-V2-45) hiện nhãn Hệ thống, không có nút Sửa, Ngừng; hạn mức đổi ở Tham số nghiệp vụ.

**Chỗ vênh canvas (làm theo luật và DB, ghi ở PR):**
- DB chỉ có kiểu % và Giờ tặng; không có kiểu «Số tiền cố định» như khung (R-TIEN-29: % hoặc giờ tặng).
- Khung có hai ô «Giá trị» và «Mức tối đa»; DB chỉ có `max_value` kèm cờ «Áp đúng mức» (`fixed_value`): màn dùng một ô Mức tối đa và ô tích «Áp đúng mức này (nhân viên không nhập)» cho kiểu %.
- Khung có «Áp dụng cho (Báo giá, Đơn, Phiếu thu)»; DB không có cột này nên không hiện.
- Khung bắt «Chọn ít nhất một nhóm gói»; DB cho để trống là mọi nhóm. Màn theo khung (bắt chọn).
- Số trong khung (tên, giá trị, nhóm gói) là số mẫu, không dùng.
**Chưa làm:** nút «Lịch sử thay đổi» (Nhật ký QT-11 chưa dựng): không hiện nút. Bài e2e chưa phủ hộp Thêm quà tặng (bài đã phủ hộp Thêm chiết khấu và các hàm DB đã có pgTAP từ P5a).

## Bổ sung: «Điều kiện áp dụng» bằng chữ (migration 984, Chat 22:14 22/12, Soi UX Bán hàng BH-L3 dòng 7)
- `app.discount_policy.condition_note`: chữ tự do, tối đa 300 ký tự, null là không có.
- `app.save_discount_policy` (bản 676): nhận khoá `condition_note`. Chữ rỗng lưu null, không gửi khoá thì giữ chữ cũ, quá 300 ký tự báo `HMT_MO_TA_DIEU_KIEN_DAI`.
- `app.list_applicable_discount_policies` (bản 476): trả thêm `condition_note`.
- Màn CH-04: hộp Thêm, Sửa chiết khấu có ô «Điều kiện áp dụng». Hộp chọn ưu đãi ở Báo giá, Đơn hiện «Điều kiện: …» dưới tên chính sách.
- Không kiểm tự động, không chặn chọn; cách tính giá không đổi.
- Kiểm thử: `supabase/tests/database/984_uu_dai_mo_ta_dieu_kien.test.sql`.
