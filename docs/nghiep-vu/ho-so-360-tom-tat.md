# Thẻ tóm tắt và cờ cảnh báo đầu hồ sơ phụ huynh, học sinh (migration 695; canvas `design/hmt-canvas-a8d7/`)

Chỉ đọc, một lần gọi cho mỗi hồ sơ.

Hàng nút «Làm nhanh» (Gọi, Hẹn, Ghi chú, Tạo ticket, Báo giá tái tục) chỉ có ở hồ sơ **phụ huynh**. **anh Trường 30/11: bỏ Làm nhanh ở hồ sơ học sinh**; quyết định này thắng khung `KH05_360` của canvas a8d7. Hồ sơ học sinh vẫn có thẻ tóm tắt, cờ cảnh báo, hàng số đếm và khối «Ghi chú & hoạt động» (ghi chú, Ghi nhận liên hệ).

| Hàm | Ai gọi | Trả |
|---|---|---|
| `app.get_parent_summary(phụ huynh)` | Phụ huynh · Xem, phạm vi Toàn hệ thống hoặc Cơ sở (R-CRM-26) | Con đang học, ô tiền, ticket mở và quá hạn, lần liên hệ cuối (tính cả các con), dữ liệu cờ, phiếu tái tục đang mở |
| `app.get_student_summary(học sinh)` | Học sinh · Xem, đúng phạm vi của `get_student_record` | Lớp đang học, buổi kế tiếp, giờ còn lại, chuyên cần, điểm gần nhất, CSKH, ticket, liên hệ, dữ liệu cờ |

Quyền trong thẻ:
- Tổng đã đóng, Số dư: xem được phiếu thu ở cơ sở của phụ huynh. Còn nợ: xem được đơn hàng. Không có quyền thì ô trả rỗng, giao diện ghi «Ẩn».
- Số dư và nợ đầu kỳ chỉ cộng dòng sổ số dư ở cơ sở người xem được.
- Số ngày nợ quá hạn (không kèm tiền) chỉ tính từ đơn người xem được; không xem được đơn thì không có cờ (khác khung `KH02_360_an_tien`, làm theo quyền, Chat chốt 27/11).
- Liên hệ chỉ tính ghi chú người gọi đọc được. Người phạm vi «được phân công» (giáo viên) không nhận CSKH, ticket, liên hệ (R-GV-13).

Cờ:
| Cờ | Điều kiện |
|---|---|
| Nợ quá hạn | Có đợt thanh toán của đơn đã duyệt quá ngày hạn mà chưa đủ tiền |
| Ticket quá hạn | Ticket mở quá hạn xử lý, không đang tạm dừng |
| Sắp hết giờ | Hết giờ hoặc sắp hết giờ theo `app.expiring_enrollment_rows` (R-GD-07, kể cả công tắc `SAP_HET_GIO`) |
| Lâu chưa liên hệ | Từ `contact_stale_days` ngày; chưa liên hệ lần nào thì đếm từ ngày tạo hồ sơ |
| Vắng liên tiếp | Từ `absence_streak_sessions` buổi gần nhất đều vắng |
| Thiếu nhận xét | Buổi em có mặt bị Hoàn thành khi còn thiếu (cờ R-GIO-12) trong `attendance_rate_window_days` ngày |

## Tab Lịch hẹn, Tái tục (migration 696)

| Hàm | Ai gọi | Trả |
|---|---|---|
| `app.list_record_appointments(lọc parent_id hoặc student_id)` | Lịch hẹn · Xem (Toàn hệ thống hoặc Cơ sở mình) | Phụ huynh: lịch gắn thẳng, gắn con, gắn cơ hội và lead của cơ hội, gắn phiếu kiểm tra của con. Học sinh: gắn thẳng và gắn phiếu kiểm tra của em |
| `app.list_record_upsale(lọc parent_id hoặc student_id)` | Tái tục · Xem | Phiếu tái tục, phiếu đang mở đứng trước, kèm số buổi vắng trong cửa sổ cờ rủi ro |

Tab «Tài khoản» của phụ huynh dùng lại hàm của QT-17, chỉ quản trị viên.

## Mức gắn bó (migration 700, R-CRM-44)

| Hàm | Làm gì |
|---|---|
| `app.get_student_summary(học sinh)` | Thẻ tóm tắt cũ cộng `overdue_days` và `engagement` {level, score, reasons} |
| `app.student_overdue_days(học sinh)` (hàm trong) | Số ngày quá hạn của đơn đã duyệt có dòng của em, chỉ đơn người gọi xem được |
| `app.student_engagement(thẻ, ngày quá hạn, cơ sở)` (hàm trong) | Cộng điểm cờ đang bật, xếp mức theo hai ngưỡng |

- Chỉ học sinh Đang học; người chỉ có phạm vi «được phân công» không nhận.
- Đơn có nhiều con thì nợ quá hạn của đơn tính cho từng em có dòng trong đơn.

## Tab Tổng quan (D-30-07, anh Trường 30/11, Chat chọn cách B)

Hai cột, mỗi khối có tiêu đề; vùng nội dung hẹp thì một cột. Khung `a8d7` chỉ có một tiêu đề cho mỗi hồ sơ: chia khối là chỗ lệch khung có chủ ý. Không thêm trường.

| Hồ sơ | Cột trái | Cột phải |
|---|---|---|
| Học sinh | Thông tin cá nhân; Phụ huynh và liên hệ; Hệ thống | Học tập tại HMT; Tài khoản app học sinh |
| Phụ huynh | Liên hệ; Địa chỉ | Tại HMT; Hệ thống |

Chế độ xem ẩn dòng trống, cuối khối ghi «Chưa có: …» kèm nút «Hiện dòng trống». Chế độ Sửa hiện đủ. Riêng hai tab này thay quy ước 26/11 «trường trống vẫn hiện nhãn»; các màn bản ghi khác giữ quy ước đó.

**Nguồn tạo và người sửa cuối** (khối «Hệ thống» của cả hai hồ sơ, D-30-10, migration 746): hàm `app.get_record_origin`, quyền đúng bằng quyền xem hồ sơ đó; về nhân sự chỉ trả tên hiển thị. Không bảng nào lưu nguồn tạo, nên suy ra theo thứ tự: có mã cũ (hoặc phụ huynh do nạp Cơ hội tạo) → «Nhập từ dữ liệu cũ»; phụ huynh có giờ tạo trùng khít cơ hội → cơ hội; học sinh trùng giờ tạo với phiếu kiểm tra → phiếu test, rồi buổi học thử, rồi giờ duyệt đơn hàng. Trùng khít vì hai bản ghi sinh trong cùng một giao dịch. Không khớp thì «—», không đoán. Hồ sơ gộp lấy theo bản giữ lại.
