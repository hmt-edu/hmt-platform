-- Migration 763 (Code C, 30/11/2026, thẻ C-30-30: rà R-GV-13 toàn cổng Giáo viên).
-- app.session_attendance: cấp quyền đọc cho authenticated theo cột, không gồm cột phía vận hành: lý do liên hệ phụ huynh
-- (contact_reason_*) và ghi chú vận hành (ops_note). Luật: R-DD-05 (giáo viên thấy trạng thái phía vận hành, không thấy cột
-- Liên hệ phụ huynh), R-GV-13 (không hiện thông tin phụ huynh). Cách làm như migration 740 với app.ticket.
-- Giao diện không đọc thẳng bảng này: CRM và cổng
-- Giáo viên đọc qua hàm security definer (chạy bằng quyền chủ, không đổi); app.attendance_rows chạy quyền người gọi nhưng chỉ hàm
-- security definer gọi được. Không đổi RLS, không đổi dữ liệu.
-- LƯU Ý khi sửa sau: thêm cột mới vào app.session_attendance thì cấp quyền đọc cột đó cho authenticated (nếu được phép đọc).

revoke select on app.session_attendance from authenticated;
grant select (id, session_id, class_id, branch_id, student_id, enrollment_id, is_active, excluded_reason, is_trial,
              ops_status_catalog, ops_status_code, teacher_status_catalog, teacher_status_code, teacher_marked_by, teacher_marked_at,
              correction_reason_code, correction_note, created_at, created_by, updated_at, updated_by, trial_opportunity_id,
              ops_source, ops_marked_by, ops_marked_at)
  on app.session_attendance to authenticated;
