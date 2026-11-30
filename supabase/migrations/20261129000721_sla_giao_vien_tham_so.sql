-- Migration 721 (Code B, 29/11/2026, B-29-01): tham số SLA giáo viên (BA Cổng Giáo viên bản 1 mục 3, anh Trường OK 29/11 21:25).
-- Năm tham số mới ở QT-09 Cài đặt tham số, nhóm «SLA giáo viên» (module SLA_GIAO_VIEN, hợp đồng với Code D, D-29-01), có ghi đè theo cơ sở,
-- sửa qua app.set_setting nên có nhật ký như mọi tham số. Giữ nguyên teacher_session_complete_hours (8 giờ, R-GV-05).
-- Hai tham số nhắc (teacher_attendance_remind_minutes, teacher_complete_remind_hours) mới khai báo, chưa có nơi đọc: chuông nhắc làm ở PR sau.
-- teacher_late_homework_due: BA ghi «buổi kế»; lưu dạng SỐ BUỔI (1 = hạn hoàn tất của buổi kế tiếp) để giữ luật «chữ là chữ, số là số».
-- Khai báo tham số chỉ qua migration (trigger tg_setting_def_rules đòi cờ hmt.migration).
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('teacher_attendance_due_minutes', 'Hạn giáo viên điểm danh', 'INT', 'phút', 0, 120, '15', true, 'SLA_GIAO_VIEN', null,
   'Sau giờ bắt đầu buổi (hoặc sau lúc chốt danh sách nếu chốt muộn) bao nhiêu phút mà giáo viên chưa điểm danh đủ thì buổi gắn nhãn «Chưa điểm danh».'),
  ('teacher_attendance_remind_minutes', 'Nhắc giáo viên điểm danh', 'INT', 'phút', 0, 120, '10', true, 'SLA_GIAO_VIEN', null,
   'Sau giờ bắt đầu buổi bao nhiêu phút thì nhắc giáo viên điểm danh nếu chưa điểm danh đủ. Nên nhỏ hơn hạn điểm danh.'),
  ('teacher_complete_remind_hours', 'Nhắc giáo viên trước hạn hoàn tất', 'INT', 'giờ', 0, 72, '2', true, 'SLA_GIAO_VIEN', null,
   'Trước hạn hoàn tất buổi bao nhiêu giờ thì nhắc giáo viên còn thiếu nhận xét, nội dung hoặc chấm BTVN.'),
  ('teacher_parent_send_due_hours', 'Hạn gửi phiếu nhận xét cho phụ huynh', 'INT', 'giờ', 1, 168, '12', true, 'SLA_GIAO_VIEN', null,
   'Sau giờ kết thúc buổi bao nhiêu giờ mà chưa xuất phiếu cho đủ các em có mặt thì buổi gắn nhãn «Chưa gửi PH».'),
  ('teacher_late_homework_due', 'Hạn cập nhật bài Nộp sau', 'INT', 'buổi', 1, 5, '1', true, 'SLA_GIAO_VIEN', null,
   'Bài BTVN Nộp sau phải được cập nhật trước hạn hoàn tất của buổi thứ mấy sau buổi chấm (1 = buổi kế tiếp).')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);
