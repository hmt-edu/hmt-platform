# QT-14 Ngày nghỉ lễ (migration 181)

Luật: R-LOP-12 (ngày nghỉ áp cho mọi cơ sở hoặc từng cơ sở; thêm ngày nghỉ sau khi đã sinh buổi thì xem trước các buổi bị ảnh hưởng rồi dời), R-LOP-09 (ngày nghỉ dùng để tính ngày kết thúc lớp, `app.is_holiday`).
Quyền: module `HOLIDAY` có sẵn trong ma trận quyền (Admin toàn hệ thống: Tạo, Sửa, Huỷ, Xem; Trưởng cơ sở trong cơ sở mình: Tạo, Sửa, Huỷ, Xem; CSKH, Sale: Xem). Ngày nghỉ chung (mọi cơ sở) chỉ người có quyền ở phạm vi toàn hệ thống (Admin).

| Hàm | Ai | Việc |
| --- | --- | --- |
| `save_holiday(id, ngày, tên, cơ sở)` | HOLIDAY · Tạo (id rỗng) hoặc Sửa, trong phạm vi cơ sở | Thêm hoặc sửa. Chặn trùng (ngày, cơ sở) đang dùng (HMT_NGAY_NGHI_TRUNG); thêm đúng ngày đã Ngừng thì dùng lại dòng cũ; không đổi cơ sở (HMT_KHONG_DOI_CO_SO). Trả `affected_sessions`. |
| `set_holiday_active(id, bật)` | HOLIDAY · Huỷ (ngừng) hoặc Sửa (dùng lại) | Không xoá cứng. |
| `list_holiday_sessions(id)` | HOLIDAY · Xem; chỉ buổi của cơ sở mình (trừ toàn hệ thống) | Chỉ đọc: các buổi Nháp, Chốt lịch trùng ngày nghỉ (tối đa `list_page_size_max`). |
| `count_holiday_sessions(ngày, cơ sở)` | nội bộ | Số buổi chưa diễn ra trùng ngày. |

Giao diện: `/crm/cau-hinh/ngay-nghi` (máy tính): bảng theo năm, Thêm, Sửa, Ngừng/Dùng lại, hộp «Xem buổi bị ảnh hưởng».
**Chưa làm:** việc DỜ buổi (R-LOP-12 «rồi dời») thuộc màn Buổi học, làn Đào tạo; màn này chỉ xem. **Thiếu khuôn:** không có khung canvas riêng cho QT-14 (BAN-DO-VIEC ghi «Thiếu khung canvas»), dựng từ khuôn K10 và thành phần dùng chung, chữ lấy từ bản đồ màn hình.

## Migration 1054 (23/12/2026, Soi UX 2 khung SOI2_CH06_them): thêm khoảng ngày, nhiều cơ sở

Bảng `holiday` vẫn mỗi (ngày, cơ sở) một dòng, nên sinh buổi và `is_holiday` không đổi. Cột mới `batch_id` gộp các dòng thêm cùng lần; màn hiện một dòng «từ–đến». Tham số `holiday_range_max_days` (mặc định 31) chặn khoảng quá dài.

| Hàm | Ai | Việc |
| --- | --- | --- |
| `save_holiday_range(từ, đến, tên, các cơ sở)` | HOLIDAY · Tạo ở từng cơ sở đã chọn; danh sách rỗng = mọi cơ sở, chỉ Admin | Thêm mỗi ngày × cơ sở một dòng, chung `batch_id`, một giao dịch. Chặn khoảng ngược, quá dài (HMT_KHOANG_NGAY), trùng ngày nghỉ đang dùng (HMT_NGAY_NGHI_TRUNG, báo ngày đầu tiên trùng; không thêm ngày nào). Dòng đã Ngừng thì dùng lại. Trả `batch_id`, `rows`, `affected_sessions`. |
| `set_holiday_batch_active(lần thêm, bật)` | Như `set_holiday_active`, kiểm từng dòng | Ngừng hoặc dùng lại cả lần thêm; thiếu quyền một dòng thì không đổi dòng nào. |
| `list_holiday_batch_sessions(lần thêm)` | HOLIDAY · Xem; chỉ buổi của cơ sở mình (trừ toàn hệ thống) | Chỉ đọc: buổi Nháp, Chốt lịch trùng mọi ngày của lần thêm. |

Giao diện: nút «Thêm» mở hộp Từ ngày, Đến ngày (trống = một ngày), Tên, Áp dụng cho («Mọi cơ sở» tích sẵn, bỏ tích để chọn từng cơ sở). Sửa chỉ ở dòng thêm lẻ (một ngày); dòng gộp thì Ngừng/Dùng lại cả lần thêm.

## Migration 1062 (23/12/2026, Soi UX 2 khung SOI2_CH06_danh_sach): danh sách khuôn K03

| Hàm | Ai | Việc |
| --- | --- | --- |
| `list_holidays(bộ lọc, sắp xếp, số dòng, bỏ qua)` | HOLIDAY · Xem | Chỉ đọc. Mỗi dòng một lần thêm (chung `batch_id`) hoặc một ngày thêm lẻ: từ, đến, tên, các cơ sở (rỗng = mọi cơ sở), đang dùng, số ngày. Lọc `q` (tên), `status` (DANG_DUNG, NGUNG), `scope` ('ALL' = chỉ ngày chung; id cơ sở = ngày của cơ sở đó và ngày chung), `from`/`to` (dòng chạm khoảng); sắp `date_asc` (mặc định), `date_desc`, `name_asc`; phân trang `list_page_size_default`/`max`. |

Giao diện: khuôn K03 (tìm tên, lọc nhanh Tình trạng, Filters Áp dụng cho và Ngày nghỉ, khoảng thời gian, phân trang, sắp theo Ngày nghỉ, Tên). Không có Group By. Bỏ ô chọn Năm.
