# Rà soát R-GV-13 toàn cổng Giáo viên (C-30-30, 30/11/2026)

Luật: R-GV-13 (giáo viên, trợ giảng không thấy số điện thoại, học phí, thông tin phụ huynh), R-DD-05 (giáo viên thấy trạng thái phía vận hành, không thấy cột Liên hệ phụ huynh), R-GV-25 (ticket).

Bài kiểm: `supabase/tests/database/763_r_gv_13_ra_soat_cong_giao_vien.test.sql`. Dữ liệu giả có chuỗi dấu ở họ tên, hai số điện thoại, email, địa chỉ phụ huynh và ghi chú vận hành; một khiếu nại gắn phụ huynh giao cho giáo viên. Bài đăng nhập bằng giáo viên (`TEACHER`) và trợ giảng (`TA`), gọi từng hàm, kiểm kết quả không chứa chuỗi dấu nào. Thêm hàm đọc mới cho cổng Giáo viên thì thêm một dòng vào `pg_temp.calls()` của bài này.

## 1. Ma trận quyền

Vai `TEACHER` và `TA` không có quyền Xem ở các phân hệ: Phụ huynh, Lead, Phiếu thu, Đơn hàng, Báo giá, Cấu hình bán hàng, Quản trị. Các bảng có cột tiền hoặc thông tin phụ huynh (`parent`, `lead`, `receipt`, `money_in`, `sales_order*`, `quotation*`, `refund_request`, `payment_voucher`, `enrollment_stop`, `package_price`, `payment_term_installment`, `customer_balance_entry`) đều có chính sách đọc dựa vào các quyền này, nên đọc thẳng qua API không ra dòng nào.

Bảng giáo viên được đọc (học sinh, ghi danh, lớp, buổi, điểm danh, ticket…) chỉ có cột mã (`parent_id`, `sender_user_id`), không tra ngược được vì bảng phụ huynh bị chặn.

## 2. Hàm đọc của cổng Giáo viên (đã gọi bằng giáo viên và trợ giảng, không lộ)

`session_overview`, `teacher_attendance_sheet`, `teacher_session_students`, `review_grading_sheet`, `homework_grading_sheet`, `teacher_my_late_homework`, `review_exported_students`, `parent_message_hint`, `session_export_data`, `teacher_class_overview`, `teacher_class_progress`, `teacher_class_homework`, `teacher_class_review_trend`, `teacher_class_student_stats`, `teacher_student_profile`, `teacher_class_tickets`, `teacher_ticket_detail`, `teacher_ticket_options`, `teacher_my_classes`, `teacher_my_sessions`, `teacher_sessions_by_student` (1133: chỉ trả mã buổi), `teacher_my_hours`, `teacher_my_pending_tests`, `teacher_reminders`, `teacher_report_summary`, `teacher_report_classes`, `teacher_report_sessions`, `teacher_report_students`, `lms_giveable_sessions`, `lms_list_assignments`.

Hàm ghi của cổng (`save_*`, `teacher_create_ticket`, `teacher_reply_ticket`, `lms_*` ghi…) chỉ trả mã, trạng thái, số dòng; không đọc thông tin phụ huynh. Họ tên người gửi ticket gắn phụ huynh đã che với giáo viên ở `app.ticket_row` (migration 744).

## 3. Quyền đọc cột của `app.session_attendance` (migration 763)

Migration 763 cấp quyền đọc bảng điểm danh cho `authenticated` theo cột, không gồm cột phía vận hành `ops_note`, `contact_reason_catalog`, `contact_reason_code` (R-DD-05: giáo viên không thấy cột Liên hệ phụ huynh). Giao diện không đọc thẳng bảng này: CRM và cổng Giáo viên đọc qua hàm `security definer`, không đổi. Giáo viên vẫn thấy trạng thái phía vận hành (`ops_status_code`).

**Khi thêm cột mới vào `app.session_attendance`:** cấp quyền đọc cột đó cho `authenticated` nếu được phép đọc.

Bài 685, 702 trước đây đọc thẳng các cột vận hành bằng vai `authenticated`; nay đọc qua hàm `pg_temp` tạo bằng chủ DB.

## 4. Mã cũ chứa SĐT phụ huynh (migration 1011, 23/12/2026)

Mã cũ (`legacy_ref`) nạp từ Sheet có dữ liệu cá nhân: học sinh «SĐT|họ tên|ngày sinh», lớp riêng «LR-SĐT|họ tên|ngày sinh-môn», ghi danh ghép mã học sinh và mã lớp. Mục 1 ở trên vì thế chưa đủ: cột mã cũ của bảng học sinh, lớp, ghi danh cũng lộ SĐT.

- `app.legacy_ref_safe(text)`: cắt mã cũ theo đúng luật `maCuHienThi` (`src/lib/maCu.ts`). Mã thật (một từ ngắn, không «|», không dãy 8 số liền, không ngày) giữ nguyên; lớp riêng chỉ giữ «LR»; còn lại null. Hàm nội bộ, không cấp cho người dùng.
- Phạm vi `DUOC_PHAN_CONG` (giáo viên, trợ giảng):
  - `list_students`, `get_student_record`, `list_classes`, `get_class_record` trả mã cũ đã cắt;
  - `list_students`, `student_group_counts` tìm theo mã, tên, trường của học sinh, không theo `search_text` (có mã cũ);
  - `list_classes`, `class_group_counts` tìm theo mã lớp.
  - Phạm vi khác không đổi.
- `absent_today_list`, `absent_today_group_counts`, `enrollment_queue` không mở cho `DUOC_PHAN_CONG` nên không sửa.
- Tìm chung `search_records` chạy bằng quyền người gọi. Nhánh học sinh nối bảng phụ huynh (giáo viên bị RLS chặn) nên không ra; nhánh lớp có thể khớp lớp riêng của mình theo SĐT nhưng chỉ trả mã lớp.
- **Còn hở, chưa sửa:** đọc thẳng `app.student`, `app.class`, `app.enrollment` qua API vẫn ra `legacy_ref`, `search_text` của em, lớp được phân công. Không thu quyền cột được vì `search_records`, `legacy_hours_reconciliation` và nhiều hàm chạy bằng quyền người gọi đọc các cột này; cần PR riêng (chuyển các hàm đó sang `security definer` rồi mới thu quyền cột).
- Bài kiểm: `supabase/tests/database/1011_giao_vien_khong_thay_ma_cu.test.sql`.
- Cách sửa: migration sửa thẳng trên thân hàm đang chạy (`pg_get_functiondef`). Mỗi chỗ thay phải khớp đúng một lần, không thì dừng. Như vậy giữ được bản của migration khác (981, 1010).

## 5. «Lớp của tôi» tìm theo mã cũ (migration 1014, 23/12/2026)

- `app.teacher_my_classes` (cổng Giáo viên) tìm theo `search_text` của lớp. Lớp riêng có mã cũ «LR-SĐT|họ tên|ngày sinh-môn», nên giáo viên gõ SĐT phụ huynh là ra lớp. Nay tìm theo mã lớp và tên lớp (môn + khối), không theo `search_text`.
- `session_list`, `session_group_counts`, `session_pending_list`, `session_pending_group_counts`, `attendance_board` mở đầu bằng `app.session_read_scope()`. Hàm này chặn phạm vi khác TOAN_HE_THONG, CO_SO, nên giáo viên, trợ giảng (mặc định DUOC_PHAN_CONG) không gọi được. Không sửa các hàm đó.
- Bài kiểm: `supabase/tests/database/1014_gv_lop_cua_toi_khong_do_ma_cu.test.sql` (vai giáo viên và Sale).

## 6. Hồ sơ ghi danh trả nguyên mã cũ (migration 1030, 23/12/2026)
- Lỗi: `app.enrollment_record` (bản 980) trả nguyên `legacy_ref` của ghi danh: mã cũ học sinh «SĐT|họ tên|ngày sinh» ghép mã lớp. Giao diện chỉ hiện phần mã (`maCuHienThi`), nhưng API vẫn trả nguyên chuỗi cho vai xem ghi danh.
- Sửa: trả `app.legacy_ref_safe(e.legacy_ref)` cho mọi vai (giáo viên vốn không gọi được hàm này). Giao diện không đổi vì `maCuHienThi(legacy_ref_safe(x)) = maCuHienThi(x)`. Giá trị trong DB giữ nguyên (khoá nạp lại).
- Dò mọi hàm `app.*` còn trả `legacy_ref` (dò tĩnh bản định nghĩa cuối của từng hàm, cộng các bản vá 1011):
  - Đã che cho giáo viên ở mig 1011: `list_students`, `get_student_record`, `list_classes`, `get_class_record`. Vai nhân viên vẫn nhận nguyên chuỗi; ô sửa mã cũ của lớp cần chuỗi gốc.
  - Trả cả dòng bằng `to_jsonb(...)` nên có `legacy_ref` (mã cũ là SĐT hoặc mã của Sheet): `get_lead`, `get_opportunity`, `get_order`, `get_quotation`, `get_student_test`. Chưa xác minh từng vai gọi được; ghi để Chat chọn có che như 1030 không.
  - Hàm phụ trả cả dòng bảng có `legacy_ref` (kiểu `app.<bảng>` hoặc `setof`): `appointment_for_update`, `assert_quotation_helper_access`, `assert_review_writable`, `assert_session_access`, `assert_session_export_access`, `opp_latest_test`, `previous_session`, `student_test_filtered`, `test_for_update`. Cả chín hàm là security definer. Dò tĩnh không thấy lệnh thu quyền riêng (mặc định Supabase cấp cho `authenticated`), nhưng có migration thu quyền theo vòng lặp tên hàm nên cần kiểm trên DB đang chạy (`has_function_privilege('authenticated', …)`). Hàm nào người dùng gọi được mà không tự kiểm phạm vi thì lộ cả dòng, không chỉ `legacy_ref`.
- Kiểm thử: `1030_ho_so_ghi_danh_khong_ra_ma_cu.test.sql`.

## 7. Thu quyền gọi thẳng chín hàm phụ trả cả dòng (migration 1031, 23/12/2026)
- Chín hàm ở mục 6 (nhóm 3) thu execute của public, anon, authenticated trên mọi chữ ký (lặp theo `pg_proc`). Vài hàm đã thu từ trước (mig 121, 748, 773, 863, 893, 55, 60); thu lại không hại.
- Đường gọi nội bộ giữ nguyên: mọi hàm gọi chúng là security definer, trừ `app.session_previous` (invoker, đã thu quyền người dùng ở mig 825, chỉ `app.session_overview` gọi). Giao diện, Edge Function, e2e không gọi thẳng.
- Kiểm thử: `1031_thu_quyen_ham_phu_tra_ca_dong.test.sql` (has_function_privilege từng hàm, hàm gọi vẫn mở cho người dùng); luồng thật ở các bài sẵn có: lịch hẹn 017, 033; báo giá 046, 050; phiếu test 022, 031, 773; buổi học 102, 104, 109, 649, 748.
