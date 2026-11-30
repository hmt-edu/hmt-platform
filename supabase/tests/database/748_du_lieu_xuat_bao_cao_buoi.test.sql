-- C-30-18 (migration 748): app.session_export_data, dữ liệu xuất báo cáo lớp và phiếu từng em (khung GV2-02). Phần dựng chép từ bài 745. Dữ liệu giả.
-- Luật: quyền xuất (anh chốt 30/11 12:46), R-GV-22 (nội dung xuất), R-GV-21 (nhận xét chung), R-GV-04 (em vắng không tính điểm, chỉ ghi trạng thái), R-GV-12 (BTVN buổi trước).
-- Buổi 3 của lớp p: em a có mặt (mức 2), em b đi muộn (mức 4), em c đã được chấm mức 5 rồi đổi sang Vắng có phép (không tính).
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


-- ---------- Dữ liệu buổi ----------
-- Điểm danh: buổi 1, 2 đủ ba em; buổi 3: a Có mặt, b Đi muộn, c Vắng có phép.
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = case
    when session_id = pg_temp.s('p', 3) and student_id = pg_temp.st(2) then 'DI_MUON'
    when session_id = pg_temp.s('p', 3) and student_id = pg_temp.st(3) then 'VANG_CO_PHEP' else 'CO_MAT' end
  where session_id in (pg_temp.s('p', 1), pg_temp.s('p', 2), pg_temp.s('p', 3))$$);
-- Nội dung: buổi 1, 2 giao BTVN; buổi 3 có nội dung, nhận xét chung, BTVN mới.
select pg_temp.sudo($$insert into app.session_content (session_id, branch_id, homework_text, class_comment) values
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), 'Bài 1 đến 5', null),
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), 'Bài 6 đến 8', null),
  (pg_temp.s('p', 3), pg_temp.cs('CS1'), 'Bài 9', 'Cả lớp làm tốt')$$);
select pg_temp.sudo($$insert into app.session_content_line (session_id, branch_id, sort_order, line_text) values
  (pg_temp.s('p', 3), pg_temp.cs('CS1'), 2, 'Phương pháp thế'),
  (pg_temp.s('p', 3), pg_temp.cs('CS1'), 1, 'Hệ phương trình')$$);
-- BTVN giao ở buổi 2 (chấm ở buổi 3): a Đã chấm 5, b Không làm, c chưa có dòng.
select pg_temp.sudo($$insert into app.homework_result (session_id, branch_id, student_id, status_code, score, graded_session_id) values
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), pg_temp.st(1), 'DA_CHAM', 5, pg_temp.s('p', 3)),
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), pg_temp.st(2), 'KHONG_LAM', null, pg_temp.s('p', 3))$$);
-- Tiêu chí ba buổi; điểm: a buổi 1 mức 3, buổi 2 mức 4, buổi 3 mức 2; b buổi 3 mức 4; c buổi 3 mức 5 (đã chấm rồi đổi sang Vắng).
select pg_temp.sudo($$insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select s.id, pg_temp.cs('CS1'), rc.id, rc.group_code, rc.name, rc.sort_order
    from app.review_criteria_for_subject('TOAN') rc cross join (values (pg_temp.s('p', 1)), (pg_temp.s('p', 2)), (pg_temp.s('p', 3))) as s (id)
  on conflict (session_id, criterion_id) do nothing$$);
select pg_temp.sudo($$insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select rc.session_id, rc.branch_id, rc.id, sa.id, 'DA_DANH_GIA', v.score
    from (values (1, 1, 3), (2, 1, 4), (3, 1, 2), (3, 2, 4), (3, 3, 5)) as v (n, stu, score)
    join app.session_review_criterion rc on rc.session_id = pg_temp.s('p', v.n) and rc.enabled
    join app.session_attendance sa on sa.session_id = rc.session_id and sa.student_id = pg_temp.st(v.stu)
  on conflict (session_criterion_id, attendance_id) do update set state = 'DA_DANH_GIA', score = excluded.score$$);
select pg_temp.sudo($$insert into app.session_student_review (attendance_id, session_id, branch_id, teacher_comment, improvement_note)
  select sa.id, sa.session_id, pg_temp.cs('CS1'), 'Lời nhắn em ' || st.code, 'Cần luyện thêm'
    from app.session_attendance sa join app.student st on st.id = sa.student_id where sa.session_id = pg_temp.s('p', 3)$$);
select pg_temp.sudo($$insert into app.session_class_report (session_id, branch_id, last_exported_by, last_exported_at)
  values (pg_temp.s('p', 3), pg_temp.cs('CS1'), pg_temp.uid('gv1'), now())$$);
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true);
  update app.setting_def set value = '4' where key = 'teacher_report_compare_sessions';
  select set_config('hmt.migration', '', true)$$);

create function pg_temp.x(p uuid) returns jsonb language sql as $$ select app.session_export_data(p) $$;
create function pg_temp.em(p uuid, p_n integer) returns jsonb language sql as $$
  select y from jsonb_array_elements(app.session_export_data(p) -> 'students') y where (y ->> 'student_id')::uuid = pg_temp.st(p_n) $$;
create function pg_temp.enabled_count(p uuid) returns integer language sql security definer as $$
  select count(*)::int from app.session_review_criterion where session_id = p and enabled $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- ================= Thông tin buổi (R-GV-22) =================
select is(pg_temp.x(pg_temp.s('p', 3)) -> 'session' ->> 'teacher_name', 'Giả gv1', 'Buổi: tên giáo viên');
select is(pg_temp.x(pg_temp.s('p', 3)) -> 'session' -> 'content_lines', '["Hệ phương trình", "Phương pháp thế"]'::jsonb, 'Buổi: nội dung theo thứ tự');
select is(pg_temp.x(pg_temp.s('p', 3)) -> 'session' ->> 'class_comment', 'Cả lớp làm tốt', 'Buổi: nhận xét chung cả lớp (R-GV-21)');
select is(pg_temp.x(pg_temp.s('p', 3)) -> 'session' ->> 'homework_text', 'Bài 9', 'Buổi: BTVN mới');
select is(pg_temp.x(pg_temp.s('p', 3)) -> 'session' -> 'next_session', 'null'::jsonb, 'Buổi cuối của lớp: không có buổi kế (hạn nộp trống)');
select is(pg_temp.x(pg_temp.s('p', 1)) -> 'session' -> 'next_session' ->> 'session_no', '2', 'Hạn nộp BTVN mới = buổi kế tiếp');
select is(pg_temp.x(pg_temp.s('p', 3)) -> 'attendance', '{"present": 2, "total": 3}'::jsonb, 'Sĩ số: Có mặt + Đi muộn trên danh sách buổi');
select is(jsonb_array_length(pg_temp.x(pg_temp.s('p', 3)) -> 'criteria'), pg_temp.enabled_count(pg_temp.s('p', 3)), 'Tiêu chí: đủ tiêu chí đang bật');
select is(jsonb_array_length(pg_temp.x(pg_temp.s('p', 3)) -> 'criteria' -> 0 -> 'levels'), 5, 'Tiêu chí: có mô tả 5 mức');
select is(pg_temp.x(pg_temp.s('p', 3)) -> 'prev_homework' ->> 'homework_text', 'Bài 6 đến 8', 'BTVN buổi trước: bài giao ở buổi 2');
select is(pg_temp.x(pg_temp.s('p', 1)) -> 'prev_homework', 'null'::jsonb, 'Buổi đầu lớp: không có BTVN buổi trước');
select is((pg_temp.x(pg_temp.s('p', 3)) -> 'report_exported' ->> 'export_count')::int, 1, 'Cờ Đã xuất báo cáo lớp có mặt');
select is(pg_temp.x(pg_temp.s('p', 2)) -> 'report_exported', 'null'::jsonb, 'Buổi chưa xuất: cờ trống');

-- ================= Số nhận xét (R-GV-04, cùng nguồn session_review_facts) =================
select is(pg_temp.x(pg_temp.s('p', 3)) -> 'class_review' ->> 'avg', '3.00', 'TB cả lớp: không tính điểm em đã đổi sang Vắng');
select is((select count(*)::int from jsonb_array_elements(pg_temp.x(pg_temp.s('p', 3)) -> 'class_review' -> 'groups') g where g ->> 'avg' = '3.00'),
          3, 'TB cả lớp từng nhóm: 3 nhóm, cộng ô rồi chia');
select is(pg_temp.x(pg_temp.s('p', 3)) -> 'class_review' -> 'groups' -> 0 ->> 'group_code', 'THAI_DO', 'Nhóm theo thứ tự tiêu chí');
select is(pg_temp.em(pg_temp.s('p', 3), 1) ->> 'review_avg', '2.00', 'Điểm TB nhận xét em a');
select is(pg_temp.em(pg_temp.s('p', 3), 1) -> 'group_avg' ->> 'THAI_DO', '2.00', 'TB nhóm Thái độ em a');
select is((select count(*)::int from jsonb_object_keys(pg_temp.em(pg_temp.s('p', 3), 1) -> 'scores')), pg_temp.enabled_count(pg_temp.s('p', 3)),
          'Mức từng tiêu chí của em a');
select is(pg_temp.em(pg_temp.s('p', 3), 2) ->> 'attendance_code', 'DI_MUON', 'Em đi muộn vẫn có phiếu');
select is(pg_temp.em(pg_temp.s('p', 3), 2) ->> 'review_avg', '4.00', 'Em đi muộn: điểm được tính');
select is(pg_temp.em(pg_temp.s('p', 3), 3) ->> 'present', 'false', 'Em vắng: chỉ ghi trạng thái');
select is(pg_temp.em(pg_temp.s('p', 3), 3) ->> 'attendance_name', (select name from app.catalog_item where catalog_code = 'ATTENDANCE_STATUS' and code = 'VANG_CO_PHEP'),
          'Em vắng: tên trạng thái');
select ok(pg_temp.em(pg_temp.s('p', 3), 3) -> 'scores' = 'null'::jsonb and pg_temp.em(pg_temp.s('p', 3), 3) -> 'review_avg' = 'null'::jsonb
          and pg_temp.em(pg_temp.s('p', 3), 3) -> 'comment' = 'null'::jsonb, 'Em vắng: không in điểm, không in lời nhắn dù đã chấm (R-GV-04)');
select is(pg_temp.em(pg_temp.s('p', 3), 1) ->> 'comment', 'Lời nhắn em HSC30051', 'Lời nhắn phụ huynh của em có mặt');

-- ================= So với N buổi trước =================
select is(pg_temp.em(pg_temp.s('p', 3), 1) ->> 'prev_avg', '3.50', 'So với buổi trước: TB của buổi 1 (3) và buổi 2 (4)');
select is(pg_temp.em(pg_temp.s('p', 3), 1) ->> 'prev_count', '2', 'So với buổi trước: số buổi có nhận xét');
select is(pg_temp.em(pg_temp.s('p', 3), 1) -> 'prev_group_avg' ->> 'THAI_DO', '3.50', 'Radar: TB nhóm của các buổi trước');
select is(pg_temp.em(pg_temp.s('p', 3), 2) -> 'prev_group_avg', '{}'::jsonb, 'Radar: em chưa có nhận xét trước thì trống');
select is(pg_temp.em(pg_temp.s('p', 3), 2) ->> 'prev_count', '0', 'Em chưa có nhận xét trước: 0 buổi');
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true);
  update app.setting_def set value = '1' where key = 'teacher_report_compare_sessions';
  select set_config('hmt.migration', '', true)$$);
select is(pg_temp.em(pg_temp.s('p', 3), 1) ->> 'prev_avg', '4.00', 'Tham số số buổi so sánh = 1: chỉ buổi 2');
select is(pg_temp.em(pg_temp.s('p', 3), 1) -> 'prev_group_avg' ->> 'VAN_DUNG', '4.00', 'Radar: cùng số buổi so sánh');
select is(pg_temp.x(pg_temp.s('p', 3)) ->> 'trend_window', '1', 'Trả số buổi so sánh theo tham số riêng của phiếu (C-30-22)');
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true);
  update app.setting_def set value = '1' where key = 'teacher_trend_review_window';
  update app.setting_def set value = '4' where key = 'teacher_report_compare_sessions';
  select set_config('hmt.migration', '', true)$$);
select is(pg_temp.em(pg_temp.s('p', 3), 1) ->> 'prev_avg', '3.50', 'Phiếu không đọc tham số xu hướng của Chi tiết lớp');

-- ================= BTVN buổi trước của từng em (R-GV-12) =================
select is((pg_temp.em(pg_temp.s('p', 3), 1) -> 'prev_homework') - 'status_name', '{"status_code": "DA_CHAM", "score": 5}'::jsonb, 'BTVN buổi trước em a: Đã chấm 5');
select is(pg_temp.em(pg_temp.s('p', 3), 2) -> 'prev_homework' ->> 'status_code', 'KHONG_LAM', 'BTVN buổi trước em b: Không làm');
select is(pg_temp.em(pg_temp.s('p', 3), 3) -> 'prev_homework', 'null'::jsonb, 'Chưa có kết quả BTVN: trống');

-- ================= Tiêu chí tắt, học thử =================
select pg_temp.sudo($$update app.session_review_criterion set enabled = false
  where id = (select id from app.session_review_criterion where session_id = pg_temp.s('p', 3) order by sort_order limit 1)$$);
select is(jsonb_array_length(pg_temp.x(pg_temp.s('p', 3)) -> 'criteria'), pg_temp.enabled_count(pg_temp.s('p', 3)), 'Tiêu chí tắt không in');
select is((select count(*)::int from jsonb_object_keys(pg_temp.em(pg_temp.s('p', 3), 1) -> 'scores')), pg_temp.enabled_count(pg_temp.s('p', 3)),
          'Mức của tiêu chí tắt không in');
select pg_temp.sudo($$update app.session_attendance set is_trial = true where session_id = pg_temp.s('p', 3) and student_id = pg_temp.st(2)$$);
select is(pg_temp.em(pg_temp.s('p', 3), 2) ->> 'is_trial', 'true', 'Em học thử có trong báo cáo, đánh dấu học thử');
select is(pg_temp.x(pg_temp.s('p', 3)) -> 'attendance', '{"present": 2, "total": 3}'::jsonb, 'Sĩ số gồm em học thử');
select pg_temp.sudo($$update app.session_attendance set is_active = false where session_id = pg_temp.s('p', 3) and student_id = pg_temp.st(2)$$);
select is(pg_temp.em(pg_temp.s('p', 3), 2), null, 'Em bị loại khỏi danh sách buổi: không có trong báo cáo');

-- ================= Quyền =================
-- Anh chốt 30/11 12:46: CSKH, Quản lý cơ sở, Admin xuất thay giáo viên; vai khác bị chặn (đọc dữ liệu và cả hai cờ xuất).
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select ok(pg_temp.x(pg_temp.s('p', 3)) ? 'students', 'Quản lý cơ sở đọc được dữ liệu xuất');
select is((app.mark_class_report_exported(pg_temp.s('p', 3)) ->> 'export_count')::int, 2, 'Quản lý cơ sở ghi được cờ báo cáo lớp');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select ok(pg_temp.x(pg_temp.s('p', 3)) ? 'students', 'CSKH đọc được dữ liệu xuất');
select is((app.mark_class_report_exported(pg_temp.s('p', 3)) ->> 'exported_by')::uuid, pg_temp.uid('cskh1'), 'CSKH xuất thay: cờ ghi tên CSKH');
select is(pg_temp.err($$select app.set_review_exported(pg_temp.s('p', 3), pg_temp.st(1), true)$$), null, 'CSKH đặt được dấu Đã xuất phiếu em');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select ok(pg_temp.x(pg_temp.s('p', 3)) ? 'students', 'Admin đọc được dữ liệu xuất');
select is(pg_temp.err($$select app.mark_class_report_exported(pg_temp.s('p', 3))$$), null, 'Admin ghi được cờ báo cáo lớp');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.set_review_exported(pg_temp.s('p', 3), pg_temp.st(1), true)$$), null, 'Giáo viên của buổi đặt được dấu Đã xuất phiếu em');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select app.session_export_data(pg_temp.s('p', 3))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: Sales (có Điểm danh · Xem) không đọc dữ liệu xuất');
select is(pg_temp.err($$select app.mark_class_report_exported(pg_temp.s('p', 3))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: Sales không ghi cờ báo cáo lớp');
select is(pg_temp.err($$select app.set_review_exported(pg_temp.s('p', 3), pg_temp.st(1), true)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: Sales không đặt dấu Đã xuất phiếu em');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.err($$select app.session_export_data(pg_temp.s('p', 3))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: quản lý cơ sở khác');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select app.session_export_data(pg_temp.s('p', 3))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không dạy buổi');
select is(pg_temp.err($$select app.session_export_data(gen_random_uuid())$$), 'HMT_KHONG_TIM_THAY', 'Chặn: buổi không tồn tại');
select is(pg_temp.err($$select app.session_export_students(pg_temp.s('p', 3), null, 4)$$), '42501', 'Chặn: hàm con nội bộ không gọi thẳng được');
select is(pg_temp.err($$select app.assert_session_export_access(pg_temp.s('p', 3))$$), '42501', 'Chặn: hàm kiểm quyền nội bộ không gọi thẳng được');
reset role;
set local role anon;
select is(pg_temp.err($$select app.session_export_data(gen_random_uuid())$$), '42501', 'Chặn: chưa đăng nhập');

select * from finish();
rollback;
