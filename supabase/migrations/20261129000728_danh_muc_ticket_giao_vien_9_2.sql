-- C-29-02 (Code C, 29/11/2026, anh OK BA Cổng GV 29/11 mục 9, chốt 11: duyệt R-V2-28): nạp lại danh mục ticket giáo viên theo mục 9.2.
-- Luật: AS-05 (tính chất Cần hỗ trợ/Phản ánh và mức độ gắn sẵn theo nhóm con, giáo viên không chọn), AS-06 (không xoá, chỉ Ngừng; mã không đổi),
-- AS-08 (mức độ mặc định), R-V2-23, R-V2-28. Admin vẫn sửa tên, thứ tự, mức độ, Ngừng ở màn cấu hình (app.save_ticket_category).
-- Làm gì:
--   1. Cột edit_target của nhóm con: nhóm con «Sửa điểm danh», «Sửa nhận xét» mở luồng sửa sau Done (migration 729). Luật lõi: không sửa ở màn cấu hình.
--   2. Nhóm mới: Buổi học (6 nhóm con), Sửa sau Done (2), Công việc của tôi (3).
--   3. Giữ mã cũ khi nghĩa trùng (ticket cũ vẫn trỏ đúng): nhóm Học sinh (đổi tên 3 nhóm con, thêm «Nhờ liên hệ phụ huynh»), nhóm Cơ sở vật chất (đổi tên, thêm «Tài liệu, đề»).
--   4. Ngừng nhóm, nhóm con cũ không còn trong mục 9.2 (không xoá; ticket cũ giữ nguyên nhóm). «Yêu cầu buổi», «Đổi giáo viên một buổi» cũ gộp vào nhóm Buổi học.
-- Số và tên là dữ liệu cấu hình nạp ban đầu, không phải luật viết cứng trong hàm.
select set_config('hmt.migration', 'on', false);

-- 1. Nhóm con mở luồng sửa sau Done. NHAN_XET: sửa nhận xét 9 tiêu chí của một em; DIEM_DANH: sửa điểm danh của một em.
alter table app.ticket_category add column edit_target text check (edit_target in ('NHAN_XET', 'DIEM_DANH'));
alter table app.ticket_category add constraint ticket_category_edit_target_chk check (edit_target is null or (kind = 'SUBGROUP' and ticket_type = 'GV'));
comment on column app.ticket_category.edit_target is 'Nhóm con ticket giáo viên mở luồng sửa sau Done (BA Cổng GV 7.6): NHAN_XET hoặc DIEM_DANH. Luật lõi, đặt bằng migration.';

-- 2. Nhóm mới theo mục 9.2 (thứ tự hiện trên form tạo ticket: Buổi học, Sửa sau Done, Học sinh, Cơ sở vật chất và học liệu, Công việc của tôi).
insert into app.ticket_category (code, name, kind, parent_code, ticket_type, nature_code, default_priority, sort_order, requires_student, requires_class, edit_target) values
  ('GV_10', 'Buổi học', 'GROUP', null, 'GV', null, null, 10, false, false, null),
  ('GV_10_01', 'Xin buổi củng cố', 'SUBGROUP', 'GV_10', 'GV', 'HO_TRO', 'THUONG', 10, false, false, null),
  ('GV_10_02', 'Xin buổi bổ trợ', 'SUBGROUP', 'GV_10', 'GV', 'HO_TRO', 'THUONG', 20, false, false, null),
  ('GV_10_03', 'Xin buổi học bù', 'SUBGROUP', 'GV_10', 'GV', 'HO_TRO', 'THUONG', 30, false, false, null),
  ('GV_10_04', 'Nhờ dạy thay, đổi giáo viên một buổi', 'SUBGROUP', 'GV_10', 'GV', 'HO_TRO', 'THUONG', 40, false, false, null),
  ('GV_10_05', 'Xin nghỉ', 'SUBGROUP', 'GV_10', 'GV', 'HO_TRO', 'THUONG', 50, false, false, null),
  ('GV_10_06', 'Đổi giờ, đổi phòng', 'SUBGROUP', 'GV_10', 'GV', 'HO_TRO', 'THUONG', 60, false, false, null),
  ('GV_11', 'Sửa sau Done', 'GROUP', null, 'GV', null, null, 20, false, false, null),
  ('GV_11_01', 'Sửa điểm danh', 'SUBGROUP', 'GV_11', 'GV', 'HO_TRO', 'THUONG', 10, true, true, 'DIEM_DANH'),
  ('GV_11_02', 'Sửa nhận xét', 'SUBGROUP', 'GV_11', 'GV', 'HO_TRO', 'THUONG', 20, true, true, 'NHAN_XET'),
  ('GV_01_10', 'Nhờ liên hệ phụ huynh', 'SUBGROUP', 'GV_01', 'GV', 'PHAN_ANH', 'THUONG', 10, false, false, null),
  ('GV_06_02', 'Tài liệu, đề', 'SUBGROUP', 'GV_06', 'GV', 'PHAN_ANH', 'THUONG', 20, false, false, null),
  ('GV_12', 'Công việc của tôi', 'GROUP', null, 'GV', null, null, 50, false, false, null),
  ('GV_12_01', 'Giờ dạy, thù lao giờ', 'SUBGROUP', 'GV_12', 'GV', 'HO_TRO', 'THUONG', 10, false, false, null),
  ('GV_12_02', 'Tài khoản', 'SUBGROUP', 'GV_12', 'GV', 'HO_TRO', 'THUONG', 20, false, false, null),
  ('GV_12_03', 'Việc khác', 'SUBGROUP', 'GV_12', 'GV', 'HO_TRO', 'THUONG', 30, false, false, null);

-- 3. Giữ mã cũ, đổi tên, tính chất, thứ tự theo mục 9.2. Nhóm Học sinh là Phản ánh; «An toàn, sức khoẻ» mức Khẩn.
update app.ticket_category set sort_order = 30 where code = 'GV_01';
update app.ticket_category set name = 'Học kém', nature_code = 'PHAN_ANH', default_priority = 'THUONG', sort_order = 20 where code = 'GV_01_01';
update app.ticket_category set name = 'Nghỉ nhiều', nature_code = 'PHAN_ANH', default_priority = 'THUONG', sort_order = 30 where code = 'GV_01_05';
update app.ticket_category set name = 'Đề nghị chuyển lớp, đổi trình độ', nature_code = 'PHAN_ANH', default_priority = 'THUONG', sort_order = 40 where code = 'GV_01_04';
update app.ticket_category set name = 'An toàn, sức khoẻ', nature_code = 'PHAN_ANH', default_priority = 'KHAN', sort_order = 50 where code = 'GV_01_08';
update app.ticket_category set name = 'Cơ sở vật chất, học liệu', sort_order = 40 where code = 'GV_06';
update app.ticket_category set name = 'Phòng, máy chiếu, mạng', nature_code = 'PHAN_ANH', default_priority = 'THUONG', sort_order = 10 where code = 'GV_06_01';

-- 4. Ngừng nhóm con, nhóm cũ không còn trong mục 9.2 (AS-06: không xoá).
update app.ticket_category set is_active = false
 where ticket_type = 'GV' and code in ('GV_01_02', 'GV_01_03', 'GV_01_06', 'GV_01_07', 'GV_01_09');
update app.ticket_category set is_active = false
 where ticket_type = 'GV' and (code in ('GV_02', 'GV_03', 'GV_04', 'GV_05', 'GV_07', 'GV_08', 'GV_09')
                              or parent_code in ('GV_02', 'GV_03', 'GV_04', 'GV_05', 'GV_07', 'GV_08', 'GV_09'));

select set_config('hmt.migration', '', false);
