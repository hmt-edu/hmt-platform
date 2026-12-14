-- Điểm BTVN thang 10 (migration 875): cấu trúc cột, tham số, view báo cáo. Luật chấm và chặn điểm nằm ở bài 121 (save_homework_grading, update_late_homework) và 598 (lms_save_grade).
-- Luật: R-GV-11 (sửa 14/12), R-GV-12. Không dùng dữ liệu thật.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

select is((select format_type(atttypid, atttypmod) from pg_attribute where attrelid = 'app.homework_result'::regclass and attname = 'score'), 'numeric(3,1)', 'Điểm BTVN là numeric(3,1), có nửa điểm');
select is((select format_type(atttypid, atttypmod) from pg_attribute where attrelid = 'app.homework_result'::regclass and attname = 'score_legacy'), 'smallint', 'Có cột score_legacy giữ điểm gốc thang 1–5');
select is((select value_type from app.setting_def where key = 'homework_max_score'), 'NUMERIC', 'Có tham số điểm tối đa BTVN');
select is((select value_type from app.setting_def where key = 'homework_score_step'), 'NUMERIC', 'Có tham số bước điểm BTVN');
select is(app.get_setting_numeric('homework_max_score'), 10::numeric, 'Điểm tối đa mặc định 10');
select is(app.get_setting_numeric('homework_score_step'), 0.5::numeric, 'Bước điểm mặc định 0,5');
select is((select count(*) from pg_constraint where conrelid = 'app.homework_result'::regclass and conname = 'homework_result_score_check'), 1::bigint, 'Ràng buộc điểm lớn hơn 0 còn đó (bản thang 10)');
select is((select count(*) from pg_views where schemaname = 'report' and viewname = 'homework_summary'), 1::bigint, 'View báo cáo BTVN dựng lại');
select is((select reloptions::text from pg_class where oid = 'report.homework_summary'::regclass), '{security_invoker=true}', 'View báo cáo BTVN vẫn chạy theo quyền người gọi');
select is(has_table_privilege('anon', 'report.homework_summary', 'select'), false, 'Người chưa đăng nhập không đọc được view báo cáo BTVN');
select is(has_table_privilege('authenticated', 'report.homework_summary', 'select'), true, 'Người đăng nhập đọc được view báo cáo BTVN (RLS chặn theo phạm vi)');
select is(has_function_privilege('authenticated', 'app.assert_homework_entry(text, numeric)', 'execute'), false, 'Hàm kiểm điểm là nội bộ');
select is(has_function_privilege('authenticated', 'app.lms_save_grade(uuid, uuid, text, numeric, text, integer)', 'execute'), true, 'Giáo viên gọi được hàm chấm bài LMS bản numeric');
select is(has_function_privilege('authenticated', 'app.update_late_homework(uuid, uuid, text, numeric, text, integer)', 'execute'), true, 'Giáo viên gọi được hàm cập nhật Nộp sau bản numeric');

select * from finish();
rollback;
