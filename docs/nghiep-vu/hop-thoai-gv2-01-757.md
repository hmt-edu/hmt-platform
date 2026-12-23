# Hai hộp thoại GV2-01: ticket sửa sau Hoàn thành và Báo vận hành (migration 757)

Nguồn: canvas GV2 v10 (khung `GV2-01_hop_thoai_ticket`, `GV2-01_hop_thoai_bao_van_hanh`, bản laptop và điện thoại), thư Chat 30/11/2026 15:50 (B-30-20), 16:00 (chốt luật Báo vận hành) và 16:05 (anh Trường chốt: không giao riêng một đội). Code E dựng giao diện.

## 1. «Gửi ticket sửa nhận xét hoặc điểm danh» (buổi đã Hoàn thành)

- Ô «Loại sửa»: hai nhóm con có `edit_target` (Sửa nhận xét `GV_11_02`, Sửa điểm danh `GV_11_01`) lấy từ máy chủ, giao diện không viết cứng mã.
- Ô «Lý do»: danh mục mở `SESSION_EDIT_REASON` (Admin thêm, đổi tên, thứ tự, Ngừng ở màn Danh mục), dùng chung cho hai loại sửa. Hộp thoại bắt buộc ở giao diện; DB không bắt buộc vì form tạo ticket GV-14 (migration 755, Code C) cũng gửi được nhóm con sửa sau Hoàn thành mà chưa có ô này.
- Ô «Nội dung cần sửa»: mô tả ticket; vẫn chụp vào `session_edit_request.reason` và nhật ký sửa như migration 729.

| Hàm | Ai gọi | Làm gì | Lỗi |
|---|---|---|---|
| `app.teacher_session_edit_options(buổi)` | Giáo viên, trợ giảng của buổi (R-GV-08) | Trả `{categories: [{code, name, edit_target}], reasons: [{code, name}], students: [{id, name, status_code, open_targets}]}`. `open_targets`: loại sửa em đang có yêu cầu mở (mỗi em mỗi loại chỉ một). Buổi phải Hoàn thành (R-V2-21). | `HMT_KHONG_TIM_THAY`, `HMT_KHONG_CO_QUYEN`, `HMT_BUOI_CHUA_DONE`, phân hệ Aftersale chưa bật |
| `app.teacher_create_ticket(dữ liệu)` (chép bản 755, thêm) | Như cũ | Nhóm con có `edit_target` nhận `reason_code` (có gửi thì phải đang dùng trong `SESSION_EDIT_REASON`); lưu vào `session_edit_request.reason_code`. Các luật khác giữ nguyên. | thêm `HMT_DANH_MUC_KHONG_CO` (lý do không có hoặc đã Ngừng) |
| `app.session_edit_requests(buổi)` (thêm) | Như cũ | Trả thêm `reason_code`, `reason_name`, `reason` (mô tả). Yêu cầu tạo trước 757 có `reason_code` trống. | Như cũ |

## 2. «Báo vận hành» (buổi Nháp, tới giờ học, danh sách chưa chốt)

Tái dùng ticket giáo viên, không thêm bảng. Luật Chat chốt 30/11 16:00:

1. Nhóm con mới `GV_10_07` «Báo vận hành» (nhóm Buổi học), tính chất Cần hỗ trợ, mức Cao. KHÔNG gán đội (anh Trường chốt 16:05): ticket ở trạng thái Mới, chưa có đội; CSKH, Quản lý cơ sở thấy theo phạm vi Ticket · Xem cơ sở của buổi, Admin thấy mọi cơ sở; ai nhận thì giao cho mình bằng `app.assign_ticket` với đội của mình (cơ chế có sẵn, không thêm đội mới). Ai cũng chốt được danh sách buổi.
2. Hiện ở Hỗ trợ (ticket của giáo viên) và màn Ticket. «Việc của tôi» làm sau, khi Chat giao thẻ.
3. Hạn xử lý = lúc gửi + tham số `ops_report_resolve_hours` (mặc định 1 giờ, QT-09, ghi đè theo cơ sở của buổi). Hạn phản hồi không muộn hơn hạn xử lý.
4. Chống trùng: mỗi buổi một báo vận hành đang mở (Mới, Đã giao, Đang xử lý, Chờ thông tin); gửi lần hai trả báo đã có (`existing = true`). Báo đã xử lý, đóng hoặc huỷ thì gửi được báo mới. Chỉ mục duy nhất `ticket_ops_report_open_uidx` giữ luật khi hai lần bấm cùng lúc.

Ticket gắn buổi bằng cột `app.ticket.session_id` (migration 755 của Code C thêm cho ô «Buổi»; 757 chỉ thêm chỉ mục duy nhất chống trùng). Nội dung điền sẵn «Đã tới giờ học, danh sách học sinh chưa chốt», thêm dòng «Ghi chú thêm: …» nếu giáo viên ghi. Tiêu đề «Báo vận hành · <mã lớp> · Buổi <số>».

| Hàm | Ai gọi | Làm gì | Lỗi |
|---|---|---|---|
| `app.teacher_report_session_ops(buổi, ghi chú thêm)` | Giáo viên, trợ giảng của buổi (R-GV-08) | Buổi Nháp và đã tới giờ học thì tạo ticket như trên; trả `{id, code, existing}`. | `HMT_KHONG_TIM_THAY`, `HMT_KHONG_CO_QUYEN`, `HMT_BUOI_DA_CHOT` (buổi không còn Nháp), `HMT_CHUA_TOI_GIO_HOC`, `HMT_TICKET_NHOM_SAI` (Admin đã Ngừng nhóm con), phân hệ Aftersale chưa bật |
| `app.teacher_ticket_options()` (thêm) | Như cũ | Ẩn thêm nhóm con `GV_10_07` khỏi form GV-14. | Như cũ |

Giới hạn đã biết: đổi loại, mức độ hoặc nhóm con của ticket báo vận hành ở màn Ticket thì hạn tính lại theo bảng loại × mức độ (`app.ticket_resolve_hours` không đọc tham số theo cơ sở).

Kiểm thử: `supabase/tests/database/726_cong_gv_nhan_xet_lop_xuat_ticket_sua.test.sql` mục (e), (f); `156_aftersale_lat_dau.test.sql` (12 nhóm con Cần hỗ trợ).

`app.teacher_create_ticket` từ chối nhóm con `GV_10_07` (`HMT_TICKET_NHOM_SAI`): «Báo vận hành» chỉ gửi qua `app.teacher_report_session_ops` để giữ luật giáo viên của buổi, buổi Nháp, tới giờ học, hạn theo tham số và chống trùng (Ra soát, Tester 30/11 22:55).
