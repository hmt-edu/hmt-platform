-- A-30-15 X2b (migration 745): hàm đọc Chi tiết lớp của cổng Giáo viên. Phần dựng chép từ bài 739. Dữ liệu giả.
-- Luật: R-GV-04, R-GV-08, R-GV-12, R-GV-13, R-GV-22, R-GV-26.
-- Em c vắng buổi 2, 3; em b Không làm BTVN hai bài; điểm nhận xét em a giảm ở buổi 3.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
create function pg_temp.rev_avg(p uuid) returns numeric language sql security definer as $$ select app.review_average(p) $$;
create function pg_temp.rc_count(p text, p_like text default null) returns integer language sql security definer as $$ select count(*)::int from app.review_criteria_for_subject(p) where p_like is null or code like p_like $$;

-- Migration 577: hàm trợ giúp không cấp cho authenticated; bài kiểm gọi qua hàm bọc chạy bằng quyền chủ (pg_temp).
create function pg_temp.session_pending_reason(p uuid) returns text language sql security definer as $$ select app.session_pending_reason(p) $$;
grant execute on function pg_temp.session_pending_reason(uuid) to public;

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('noone');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('noone', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Q-198: đặt rõ nhánh Bật (không dựa vào mặc định): Done cần nhận xét, điểm.
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'session_done_requires_review'$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
-- Thứ Hai 4 tuần trước (buổi quá khứ để Done được) và thứ Hai 2 tuần sau (buổi tương lai).
-- Thứ Hai đầu tiên của tháng trước (ba buổi hằng tuần và buổi +21 ngày đều nằm trong tháng trước, đã qua).
create function pg_temp.past() returns date language sql stable as $$
  select (date_trunc('week', (date_trunc('month', current_date) - interval '1 month')::date + 6))::date $$;
create function pg_temp.pm() returns date language sql stable as $$ select (date_trunc('month', current_date) - interval '1 month')::date $$;
create function pg_temp.fut() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.mkclass(p_key text, p_type text, p_first date, p_total integer, p_teacher text default 'gv1') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', p_type, 'level_code', case when p_type = 'LR' then null else 'A' end, 'max_students', 0, 'start_date', p_first,
    'total_sessions', p_total,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
-- Buổi thứ n (theo ngày) của lớp.
create function pg_temp.s(p_key text, p_n integer) returns uuid language sql stable security definer as $$
  select id from app.class_session where class_id = pg_temp.c(p_key) and session_no = p_n and status_code not in ('HUY_KHONG_PHI', 'DA_THAY') $$;
create temp table en (key text primary key, id uuid);
grant all on en to public;
create function pg_temp.e(p_key text) returns uuid language sql stable as $$ select id from en where key = p_key $$;
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSC3005' || p_n $$;
-- Ghi danh giả; p_old = true thì lùi ngày tạo 60 ngày (tắt tạm trigger điền cột chuẩn) để vào được danh sách buổi quá khứ (R-GIO-02).
create function pg_temp.mke(p_key text, p_n integer, p_old boolean, p_hours numeric) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDC' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  if p_old then
    alter table app.enrollment disable trigger enrollment_fill_standard;
    update app.enrollment set created_at = now() - interval '60 days' where id = v_id;
    alter table app.enrollment enable trigger enrollment_fill_standard;
  end if;
  insert into en values (p_key, v_id);
  if p_hours <> 0 then
    perform app.add_opening_hours(v_id, p_hours, 'DOT-D1C');
  end if;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;

-- ---------- Hồ sơ giả ----------
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHC3008', 'Phụ huynh giả GV207', '0900738001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSC3005' || n, (select id from app.parent where code = 'PHC3008'), 'Em giả GV207 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 3) n$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
-- Lớp p: gv1 dạy 3 buổi; lớp q: gv2 dạy, gv1 trợ giảng, 1 buổi (không em nào).
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 3);
select pg_temp.mkclass('q', 'CB', pg_temp.past() + 21, 1, 'gv2');
select pg_temp.sudo($$update app.class_session set assistant_id = pg_temp.uid('gv1') where class_id = pg_temp.c('q')$$);
select pg_temp.sudo($$select pg_temp.mke('a', 1, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('b', 2, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('c', 3, true, 10)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('a'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('b'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('c'), pg_temp.c('p'), pg_temp.past());
select app.close_session(pg_temp.s('p', 1));
select app.close_session(pg_temp.s('p', 2));
select app.close_session(pg_temp.s('p', 3));

-- Giờ bắt đầu, kết thúc của buổi (giờ Việt Nam).
create function pg_temp.st0(p uuid) returns timestamptz language sql stable security definer as $$
  select ((session_date + start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') from app.class_session where id = p $$;
create function pg_temp.en0(p uuid) returns timestamptz language sql stable security definer as $$
  select ((session_date + end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') from app.class_session where id = p $$;
grant execute on all functions in schema pg_temp to public;

-- Điểm danh: buổi 1 hai em có mặt, em c vắng; buổi 2, 3 đủ ba em.
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = case when session_id = pg_temp.s('p', 1) and student_id = pg_temp.st(3)
                        then 'VANG_KHONG_PHEP' else 'CO_MAT' end where session_id in (pg_temp.s('p', 1), pg_temp.s('p', 2), pg_temp.s('p', 3))$$);
-- Buổi 1 giao BTVN (buổi 2 phải chấm); kết quả BTVN của bài buổi 1: a Đã chấm 4, b Không làm, c Không áp dụng (R-GV-12).
select pg_temp.sudo($$insert into app.session_content (session_id, branch_id, homework_text) values (pg_temp.s('p', 1), pg_temp.cs('CS1'), 'Bài 1 đến 5')$$);
select pg_temp.sudo($$insert into app.homework_result (session_id, branch_id, student_id, status_code, score, graded_session_id) values
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.st(1), 'DA_CHAM', 4, pg_temp.s('p', 2)),
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.st(2), 'KHONG_LAM', null, pg_temp.s('p', 2)),
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.st(3), 'KHONG_AP_DUNG', null, pg_temp.s('p', 2))$$);
-- Nhận xét buổi 1: em a mọi tiêu chí đang bật mức 4.
select pg_temp.sudo($$insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select pg_temp.s('p', 1), pg_temp.cs('CS1'), rc.id, rc.group_code, rc.name, rc.sort_order from app.review_criteria_for_subject('TOAN') rc
  on conflict (session_id, criterion_id) do nothing$$);
select pg_temp.sudo($$insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select rc.session_id, rc.branch_id, rc.id, sa.id, 'DA_DANH_GIA', 4 from app.session_review_criterion rc
    join app.session_attendance sa on sa.session_id = rc.session_id and sa.student_id = pg_temp.st(1)
   where rc.session_id = pg_temp.s('p', 1) and rc.enabled
  on conflict (session_criterion_id, attendance_id) do update set state = 'DA_DANH_GIA', score = 4$$);
-- Done và giờ xong từng khâu (đặt thẳng, hàm đang kiểm chỉ đọc).
--   Buổi 1: điểm danh +5 phút (đúng hạn), nhận xét +1 giờ sau kết thúc (đúng hạn), xuất báo cáo lớp +20 giờ (trễ, hạn 12 giờ).
--   Buổi 2: điểm danh +30 phút (trễ), chưa nhận xét, chưa xuất (quá hạn), BTVN chấm +1 giờ (đúng hạn); buổi trễ 3,5 giờ.
--   Buổi 3: đúng hạn mọi khâu, xuất +2 giờ. Buổi q1: không em nào, điểm danh đúng hạn.
select pg_temp.sudo($$update app.class_session set status_code = 'DONE', completion_stamped_at = now(), completion_late = false, completion_late_hours = 0
                       where id in (pg_temp.s('p', 1), pg_temp.s('p', 3), pg_temp.s('q', 1))$$);
select pg_temp.sudo($$update app.class_session set status_code = 'DONE', completion_stamped_at = now(), completion_late = true, completion_late_hours = 3.5
                       where id = pg_temp.s('p', 2)$$);
select pg_temp.sudo($$update app.class_session set closed_at = null,
                            attendance_done_at = pg_temp.st0(id) + case when id = pg_temp.s('p', 2) then interval '30 minutes' else interval '5 minutes' end,
                            review_done_at = case when id = pg_temp.s('p', 2) then null else pg_temp.en0(id) + interval '1 hour' end,
                            homework_done_at = case when id = pg_temp.s('p', 2) then pg_temp.en0(id) + interval '1 hour' end
                       where id in (pg_temp.s('p', 1), pg_temp.s('p', 2), pg_temp.s('p', 3), pg_temp.s('q', 1))$$);
select pg_temp.sudo($$insert into app.session_class_report_export (session_id, branch_id, exported_by, exported_at) values
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.uid('gv1'), pg_temp.en0(pg_temp.s('p', 1)) + interval '20 hours'),
  (pg_temp.s('p', 3), pg_temp.cs('CS1'), pg_temp.uid('gv1'), pg_temp.en0(pg_temp.s('p', 3)) + interval '2 hours')$$);
-- Đặt rõ tham số hạn (không dựa vào mặc định): điểm danh 15 phút, hoàn tất 8 giờ, xuất báo cáo lớp 12 giờ.
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true);
  update app.setting_def set value = case key when 'teacher_attendance_due_minutes' then '15' when 'teacher_session_complete_hours' then '8' else '12' end
   where key in ('teacher_attendance_due_minutes', 'teacher_session_complete_hours', 'teacher_parent_send_due_hours');
  select set_config('hmt.migration', '', true)$$);

create function pg_temp.sum(p_class uuid default null) returns jsonb language sql as $$ select app.teacher_report_summary(pg_temp.pm(), p_class, null) $$;
create function pg_temp.ses(p_limit integer default null, p_offset integer default 0) returns jsonb language sql as $$
  select app.teacher_report_sessions(pg_temp.pm(), null, null, p_limit, p_offset) $$;
create function pg_temp.row_of(p uuid) returns jsonb language sql as $$
  select x from jsonb_array_elements(app.teacher_report_sessions(pg_temp.pm(), null, null, 50, 0) -> 'rows') x where (x ->> 'session_id')::uuid = p $$;
create function pg_temp.cls() returns jsonb language sql as $$ select app.teacher_report_classes(pg_temp.pm(), null, null, null, 0) $$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Thêm dữ liệu cho «cần chú ý» ----------
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = case when student_id = pg_temp.st(3) then 'VANG_CO_PHEP' else 'CO_MAT' end
                       where session_id in (pg_temp.s('p', 2), pg_temp.s('p', 3))$$);
select pg_temp.sudo($$insert into app.homework_result (session_id, branch_id, student_id, status_code, score, graded_session_id) values
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), pg_temp.st(1), 'DA_CHAM', 5, pg_temp.s('p', 3)),
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), pg_temp.st(2), 'KHONG_LAM', null, pg_temp.s('p', 3))$$);
select pg_temp.sudo($$insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select s.id, pg_temp.cs('CS1'), rc.id, rc.group_code, rc.name, rc.sort_order
    from app.review_criteria_for_subject('TOAN') rc cross join (values (pg_temp.s('p', 2)), (pg_temp.s('p', 3))) as s (id)
  on conflict (session_id, criterion_id) do nothing$$);
select pg_temp.sudo($$insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select rc.session_id, rc.branch_id, rc.id, sa.id, 'DA_DANH_GIA', case when rc.session_id = pg_temp.s('p', 3) then 2 else 4 end
    from app.session_review_criterion rc
    join app.session_attendance sa on sa.session_id = rc.session_id and sa.student_id = pg_temp.st(1)
   where rc.session_id in (pg_temp.s('p', 2), pg_temp.s('p', 3)) and rc.enabled
  on conflict (session_criterion_id, attendance_id) do update set state = 'DA_DANH_GIA', score = excluded.score$$);
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true);
  update app.setting_def set value = case key when 'teacher_attention_absent_streak' then '2' when 'teacher_attention_homework_missed' then '2'
                                              when 'teacher_attention_review_drop' then '1' else '4' end
   where key in ('teacher_attention_absent_streak', 'teacher_attention_homework_missed', 'teacher_attention_review_drop', 'teacher_attention_review_window');
  select set_config('hmt.migration', '', true)$$);

create function pg_temp.stu(p_only boolean default false, p_limit integer default null, p_offset integer default 0) returns jsonb language sql as $$
  select app.teacher_report_students(pg_temp.pm(), null, null, p_only, p_limit, p_offset) $$;
create function pg_temp.stu_of(p_n integer) returns jsonb language sql as $$
  select x from jsonb_array_elements(pg_temp.stu(false, 50, 0) -> 'rows') x where (x ->> 'student_id')::uuid = pg_temp.st(p_n) $$;
create function pg_temp.codes(p_n integer) returns text language sql as $$
  select string_agg(a ->> 'code', ',' order by a ->> 'code') from jsonb_array_elements(pg_temp.stu_of(p_n) -> 'attention') a $$;
-- Hàm bọc chạy bằng quyền chủ (tạo ngoài vai authenticated) để gọi hàm nội bộ.
reset role;
create function pg_temp.att(p_n integer) returns jsonb language sql security definer as $$
  select app.student_attention(pg_temp.st(p_n), pg_temp.c('p'), (pg_temp.pm() + interval '1 month')::date - 1) $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;

-- ================= Chuẩn bị =================
create function pg_temp.kst(p_n integer) returns jsonb language sql as $$
  select x from jsonb_array_elements(app.teacher_class_student_stats(pg_temp.c('p')) -> 'rows') x where (x ->> 'student_id')::uuid = pg_temp.st(p_n) $$;
create function pg_temp.hw_of(p uuid) returns jsonb language sql as $$
  select x from jsonb_array_elements(app.teacher_class_homework(pg_temp.c('p'), 50, 0) -> 'rows') x where (x ->> 'session_id')::uuid = p $$;
create function pg_temp.tr_of(p uuid) returns jsonb language sql as $$
  select x from jsonb_array_elements(app.teacher_class_review_trend(pg_temp.c('p'), 50) -> 'rows') x where (x ->> 'session_id')::uuid = p $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true);
  update app.setting_def set value = case key when 'teacher_trend_review_window' then '1' else '0.5' end
   where key in ('teacher_trend_review_window', 'teacher_trend_review_delta');
  select set_config('hmt.migration', '', true)$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- ================= Từng em =================
select is(pg_temp.kst(1) -> 'attendance', '{"present": 3, "total": 3, "rate": 100.0}'::jsonb, 'Lớp: chuyên cần em a');
select is(pg_temp.kst(3) -> 'attendance', '{"present": 0, "total": 3, "rate": 0.0}'::jsonb, 'Lớp: chuyên cần em c');
select is(pg_temp.kst(1) -> 'homework', '{"required": 2, "done": 2, "rate": 100.0, "avg_score": 4.50}'::jsonb, 'BTVN em a (R-GV-12)');
select is(pg_temp.kst(2) -> 'homework', '{"required": 2, "done": 0, "rate": 0.0, "avg_score": null}'::jsonb, 'Không làm không tính điểm 0 (R-GV-12)');
select is(pg_temp.kst(3) -> 'homework' ->> 'required', '0', 'Không áp dụng không tính vào bài phải làm (R-GV-12)');
select is((pg_temp.kst(1) ->> 'review_avg')::numeric, 3.33, 'Điểm nhận xét TB em a (4, 4, 2)');
select is(pg_temp.kst(1) ->> 'trend', 'GIAM', 'Xu hướng (N = 1): buổi gần nhất 2 so buổi trước 4');
select is((pg_temp.kst(1) ->> 'trend_diff')::numeric, -2.0, 'Xu hướng: trả mức chênh có dấu (752)');
select is(pg_temp.kst(2) ->> 'trend', null, 'Chưa có nhận xét thì không có xu hướng');
select is(pg_temp.kst(2) ->> 'trend_diff', null, 'Không có xu hướng thì không có mức chênh (752)');

-- ================= BTVN theo buổi =================
select is((app.teacher_class_homework(pg_temp.c('p'), 50, 0) ->> 'total')::int, 2, 'Hai buổi có bài');
select is(pg_temp.hw_of(pg_temp.s('p', 1)) - array['session_id', 'session_no', 'session_date', 'homework_text'],
          '{"required": 2, "done": 1, "rate": 50.0, "avg_score": 4.00, "late_pending": 0}'::jsonb, 'BTVN buổi 1');
select is(jsonb_array_length(app.teacher_class_homework(pg_temp.c('p'), 1, 0) -> 'rows'), 1, 'Phân trang ở máy chủ');

-- ================= Đường điểm 3 nhóm =================
select is((pg_temp.tr_of(pg_temp.s('p', 1)) ->> 'THAI_DO')::numeric, 4.00, 'Buổi 1 nhóm Thái độ');
select is((pg_temp.tr_of(pg_temp.s('p', 3)) ->> 'THAI_DO')::numeric, 2.00, 'Buổi 3 nhóm Thái độ');

-- ================= Đổi Có mặt sang Vắng: điểm giữ nhưng không tính (R-GV-04) =================
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'VANG_CO_PHEP' where session_id = pg_temp.s('p', 3) and student_id = pg_temp.st(1)$$);
select is((pg_temp.kst(1) ->> 'review_avg')::numeric, 4.00, 'Vắng: TB em không tính điểm buổi đó');
select is(pg_temp.kst(1) ->> 'trend', 'NGANG', 'Vắng: xu hướng không tính buổi đó');
select is(pg_temp.tr_of(pg_temp.s('p', 3)) ->> 'THAI_DO', null, 'Vắng: đường điểm cả lớp không tính');
select is((pg_temp.cls() -> 'rows' -> 0 -> 'review_avg' ->> 'THAI_DO')::numeric, 4.00, 'Báo cáo lớp dùng cùng định nghĩa');

-- ================= Lời nhắn đã gửi (R-GV-22) =================
select pg_temp.sudo($$insert into app.session_student_review (attendance_id, session_id, branch_id, teacher_comment)
  select sa.id, sa.session_id, sa.branch_id, 'Lời nhắn giả' from app.session_attendance sa where sa.session_id = pg_temp.s('p', 1) and sa.student_id = pg_temp.st(1)
  on conflict (attendance_id) do update set teacher_comment = excluded.teacher_comment, exported = false, exported_at = null, exported_by = null$$);
create function pg_temp.prof(p uuid) returns jsonb language sql as $$
  select x from jsonb_array_elements(app.teacher_student_profile(pg_temp.c('p'), pg_temp.st(1)) -> 'sessions') x where (x ->> 'session_id')::uuid = p $$;
grant execute on all functions in schema pg_temp to public;
select is(pg_temp.prof(pg_temp.s('p', 1)) ->> 'parent_message', null, 'Chưa xuất phiếu thì không coi là đã gửi');
select app.set_review_exported(pg_temp.s('p', 1), pg_temp.st(1), true);
select is(pg_temp.prof(pg_temp.s('p', 1)) ->> 'parent_message', 'Lời nhắn giả', 'Đã xuất phiếu thì hiện lời nhắn');

-- ================= Quyền, dữ liệu cấm (R-GV-08, R-GV-13) =================
select ok(app.teacher_class_student_stats(pg_temp.c('p'))::text !~* 'phone|0900738001|Phụ huynh giả|tuition|hours_left', 'Không có SĐT, phụ huynh, học phí, giờ còn');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select app.teacher_class_student_stats(pg_temp.c('p'))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên lớp khác (số liệu em)');
select is(pg_temp.err($$select app.teacher_class_homework(pg_temp.c('p'), 50, 0)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên lớp khác (BTVN)');
select is(pg_temp.err($$select app.teacher_class_review_trend(pg_temp.c('p'), 50)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên lớp khác (đường điểm)');
select is(has_function_privilege('authenticated', 'app.session_student_facts(uuid[])', 'execute'), false, 'Chặn: hàm số liệu thô không cấp cho người dùng');
select is(has_function_privilege('authenticated', 'app.session_review_facts(uuid[])', 'execute'), false, 'Chặn: hàm điểm thô không cấp cho người dùng');

-- ================= Số cả lớp cùng công thức, khoảng lọc (R-GV-26) =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(app.teacher_class_student_stats(pg_temp.c('p')) -> 'class' -> 'attendance', '{"present": 5, "total": 9, "rate": 55.6}'::jsonb,
          'Cả lớp: vắng có phép và không phép nằm ở mẫu số');
select is(app.teacher_class_student_stats(pg_temp.c('p'), (select session_date from app.class_session where id = pg_temp.s('p', 2)),
            (select session_date from app.class_session where id = pg_temp.s('p', 2))) -> 'class' -> 'attendance' ->> 'total', '3',
          'Lọc theo khoảng ngày');
select is((select count(*)::int from jsonb_array_elements(app.teacher_class_review_trend(pg_temp.c('p'), 2) -> 'rows')), 2, 'Đường điểm: chỉ lấy số buổi yêu cầu');
select is(app.teacher_class_review_trend(pg_temp.c('p'), 2) -> 'rows' -> 1 ->> 'session_id', pg_temp.s('p', 3)::text, 'Đường điểm: các buổi gần nhất, cũ trước');

-- ================= Danh sách lớp của tôi, đầu trang lớp =================
create function pg_temp.mine(p_ended boolean default false) returns jsonb language sql as $$
  select x from jsonb_array_elements(app.teacher_my_classes(p_ended, 50, 0) -> 'rows') x where (x ->> 'class_id')::uuid = pg_temp.c('p') $$;
grant execute on function pg_temp.mine(boolean) to public;
select is(pg_temp.mine() ->> 'my_role', 'GIAO_VIEN', 'Lớp của tôi: vai giáo viên theo khung giờ');
select is(pg_temp.mine() ->> 'student_count', '3', 'Lớp của tôi: sĩ số');
select is(pg_temp.mine() ->> 'done_sessions', '3', 'Lớp của tôi: số buổi Done');
select is(pg_temp.mine() -> 'attendance', '{"present": 5, "total": 9, "rate": 55.6}'::jsonb, 'Lớp của tôi: chuyên cần cùng định nghĩa');
select is((app.teacher_my_classes(false, 50, 0) ->> 'total')::int, 2, 'Lớp của tôi: gồm lớp làm trợ giảng');
-- ===== 845 (Ra soát V4): vai «Dạy thay» chỉ khi khung giờ có giáo viên khác mình =====
select is((select x ->> 'my_role' from jsonb_array_elements(app.teacher_my_classes(false, 50, 0) -> 'rows') x where (x ->> 'class_id')::uuid = pg_temp.c('q')),
          'TRO_GIANG', '845: gv1 chỉ là trợ giảng của buổi lớp q: vai Trợ giảng');
select pg_temp.sudo($$set local session_replication_role = 'replica';
  update app.class_session set teacher_id = pg_temp.uid('gv2') where id = pg_temp.s('p', 2);
  set local session_replication_role = 'origin'$$);
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.mine() ->> 'my_role', 'DAY_THAY', '845: gv2 dạy thay một buổi, khung giờ lớp p có gv1: vai Dạy thay');
select pg_temp.sudo($$set local session_replication_role = 'replica';
  update app.class_slot set teacher_id = null where class_id = pg_temp.c('p');
  set local session_replication_role = 'origin'$$);
select is(pg_temp.mine() ->> 'my_role', 'GIAO_VIEN', '845 (V4): khung giờ không có giáo viên nào thì gv2 dạy buổi là giáo viên của lớp, KHÔNG phải Dạy thay');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.mine() ->> 'my_role', 'GIAO_VIEN', '845: khung giờ không có giáo viên, gv1 dạy các buổi còn lại: Giáo viên');
select pg_temp.sudo($$set local session_replication_role = 'replica';
  update app.class_slot set teacher_id = pg_temp.uid('gv1') where class_id = pg_temp.c('p');
  update app.class_session set teacher_id = pg_temp.uid('gv1') where id = pg_temp.s('p', 2);
  set local session_replication_role = 'origin'$$);
select is(pg_temp.mine() ->> 'my_role', 'GIAO_VIEN', '845: khôi phục khung giờ có gv1: vai Giáo viên như cũ');
select pg_temp.sudo($$update app.class set status_code = 'DA_DONG', curriculum_ref = 'Khung giả' where id = pg_temp.c('p')$$);
select is(pg_temp.mine(), null, 'Mặc định ẩn lớp đã kết thúc');
select is(pg_temp.mine(true) ->> 'state', 'DA_KET_THUC', 'Chọn xem thì thấy lớp đã kết thúc');
select is(app.teacher_class_overview(pg_temp.c('p')) -> 'class' ->> 'curriculum_ref', 'Khung giả', 'Đầu trang lớp: giáo trình');
select ok(app.teacher_class_overview(pg_temp.c('p')) -> 'class' ->> 'grade_name' is not null
          and app.teacher_class_overview(pg_temp.c('p')) -> 'class' ->> 'branch_name' is not null
          and app.teacher_class_overview(pg_temp.c('p')) -> 'class' ->> 'subject_name' is not null, 'Đầu trang lớp: khối, cơ sở, giữ khoá cũ');
select ok(pg_temp.prof(pg_temp.s('p', 1)) ->> 'exported_at' is not null, 'Hồ sơ: có giờ xuất phiếu');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select app.teacher_my_classes()$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: người không có quyền xem lớp');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.mine(true), null, 'Chặn: giáo viên khác không thấy lớp trong danh sách');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- ================= Học thử, em bị loại khỏi danh sách =================
-- Học thử: không vào chuyên cần; BTVN giữ như báo cáo (738). Em bị loại khỏi danh sách buổi giao: bài không tính.
select pg_temp.sudo($$update app.session_attendance set is_trial = true where session_id = pg_temp.s('p', 1) and student_id = pg_temp.st(2)$$);
select is(app.teacher_class_student_stats(pg_temp.c('p')) -> 'class' -> 'attendance' ->> 'total', '8', 'Học thử không vào chuyên cần');
select is(pg_temp.hw_of(pg_temp.s('p', 1)) ->> 'required', '2', 'Học thử: BTVN tính như báo cáo lớp');
select pg_temp.sudo($$update app.session_attendance set is_active = false where session_id = pg_temp.s('p', 1) and student_id = pg_temp.st(2)$$);
select is(pg_temp.hw_of(pg_temp.s('p', 1)) ->> 'required', '1', 'Em bị loại khỏi danh sách buổi giao: bài không tính');
select pg_temp.sudo($$update app.homework_result set status_code = 'NOP_SAU', score = null where session_id = pg_temp.s('p', 1) and student_id = pg_temp.st(1)$$);
select is(pg_temp.hw_of(pg_temp.s('p', 1)) - array['session_id', 'session_no', 'session_date', 'homework_text'],
          '{"required": 0, "done": 0, "rate": null, "avg_score": null, "late_pending": 1}'::jsonb, 'Nộp sau đang treo: đếm riêng, chưa vào tỷ lệ');

select * from finish();
rollback;
