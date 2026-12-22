# Rà soát R-GV-13 toàn cổng Giáo viên (C-30-30, 30/11/2026)

Luật: R-GV-13 (giáo viên, trợ giảng không thấy số điện thoại, học phí, thông tin phụ huynh), R-DD-05 (giáo viên thấy trạng thái phía vận hành, không thấy cột Liên hệ phụ huynh), R-GV-25 (ticket).

Bài kiểm: `supabase/tests/database/763_r_gv_13_ra_soat_cong_giao_vien.test.sql`. Dữ liệu giả có chuỗi dấu ở họ tên, hai số điện thoại, email, địa chỉ phụ huynh và ghi chú vận hành; một khiếu nại gắn phụ huynh giao cho giáo viên. Bài đăng nhập bằng giáo viên (`TEACHER`) và trợ giảng (`TA`), gọi từng hàm, kiểm kết quả không chứa chuỗi dấu nào. Thêm hàm đọc mới cho cổng Giáo viên thì thêm một dòng vào `pg_temp.calls()` của bài này.

## 1. Ma trận quyền

Vai `TEACHER` và `TA` không có quyền Xem ở các phân hệ: Phụ huynh, Lead, Phiếu thu, Đơn hàng, Báo giá, Cấu hình bán hàng, Quản trị. Các bảng có cột tiền hoặc thông tin phụ huynh (`parent`, `lead`, `receipt`, `money_in`, `sales_order*`, `quotation*`, `refund_request`, `payment_voucher`, `enrollment_stop`, `package_price`, `payment_term_installment`, `customer_balance_entry`) đều có chính sách đọc dựa vào các quyền này, nên đọc thẳng qua API không ra dòng nào.

Bảng giáo viên được đọc (học sinh, ghi danh, lớp, buổi, điểm danh, ticket…) chỉ có cột mã (`parent_id`, `sender_user_id`), không tra ngược được vì bảng phụ huynh bị chặn.

## 2. Hàm đọc của cổng Giáo viên (đã gọi bằng giáo viên và trợ giảng, không lộ)

`session_overview`, `teacher_attendance_sheet`, `teacher_session_students`, `review_grading_sheet`, `homework_grading_sheet`, `teacher_my_late_homework`, `review_exported_students`, `parent_message_hint`, `session_export_data`, `teacher_class_overview`, `teacher_class_progress`, `teacher_class_homework`, `teacher_class_review_trend`, `teacher_class_student_stats`, `teacher_student_profile`, `teacher_class_tickets`, `teacher_ticket_detail`, `teacher_ticket_options`, `teacher_my_classes`, `teacher_my_sessions`, `teacher_my_hours`, `teacher_my_pending_tests`, `teacher_reminders`, `teacher_report_summary`, `teacher_report_classes`, `teacher_report_sessions`, `teacher_report_students`, `lms_giveable_sessions`, `lms_list_assignments`.

Hàm ghi của cổng (`save_*`, `teacher_create_ticket`, `teacher_reply_ticket`, `lms_*` ghi…) chỉ trả mã, trạng thái, số dòng; không đọc thông tin phụ huynh. Họ tên người gửi ticket gắn phụ huynh đã che với giáo viên ở `app.ticket_row` (migration 744).

## 3. Quyền đọc cột của `app.session_attendance` (migration 763)

Migration 763 cấp quyền đọc bảng điểm danh cho `authenticated` theo cột, không gồm cột phía vận hành `ops_note`, `contact_reason_catalog`, `contact_reason_code` (R-DD-05: giáo viên không thấy cột Liên hệ phụ huynh). Giao diện không đọc thẳng bảng này: CRM và cổng Giáo viên đọc qua hàm `security definer`, không đổi. Giáo viên vẫn thấy trạng thái phía vận hành (`ops_status_code`).

**Khi thêm cột mới vào `app.session_attendance`:** cấp quyền đọc cột đó cho `authenticated` nếu được phép đọc.

Bài 685, 702 trước đây đọc thẳng các cột vận hành bằng vai `authenticated`; nay đọc qua hàm `pg_temp` tạo bằng chủ DB.

## 5. «Lớp của tôi» tìm theo mã cũ (migration 1014, 23/12/2026)

- `app.teacher_my_classes` (cổng Giáo viên) tìm theo `search_text` của lớp. Lớp riêng có mã cũ «LR-SĐT|họ tên|ngày sinh-môn», nên giáo viên gõ SĐT phụ huynh là ra lớp. Nay tìm theo mã lớp và tên lớp (môn + khối), không theo `search_text`.
- `session_list`, `session_group_counts`, `session_pending_list`, `session_pending_group_counts`, `attendance_board` mở đầu bằng `app.session_read_scope()`. Hàm này chặn phạm vi khác TOAN_HE_THONG, CO_SO, nên giáo viên, trợ giảng (mặc định DUOC_PHAN_CONG) không gọi được. Không sửa các hàm đó.
- Bài kiểm: `supabase/tests/database/1014_gv_lop_cua_toi_khong_do_ma_cu.test.sql` (vai giáo viên và Sale).
