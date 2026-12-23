-- Mig 1025 (Chat 09:16): cổng Giáo viên tính trạng thái lớp bằng chung app.class_operating_status với CRM. Dựng lớp như bài 1014; dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('bm1'), ('gv1'), ('sales1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1025.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1025.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('bm1', 'BRANCH_MANAGER'), ('gv1', 'TEACHER'), ('sales1', 'SALES')) v(key, role) on v.key = u.key;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.d() returns date language sql stable as $$ select app.vn_today() + 7 $$;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) values ('VAN_HANH_LOP', pg_temp.cs('CS1'), true)
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Dựng lớp bằng một người (mig 973): cho phép tự duyệt.
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'class_self_approval_allowed'$$);
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
create temp table cl as
select (app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
          'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', pg_temp.d(), 'total_sessions', 2,
          'slots', jsonb_build_array(jsonb_build_object('weekday', extract(isodow from pg_temp.d())::int, 'start_time', '18:00', 'end_time', '19:30',
                                                        'repeat_weeks', 1, 'first_date', pg_temp.d(), 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid as id;
grant select on cl to public;
select app.transition_class((select id from cl), 'DA_TRINH');
select app.transition_class((select id from cl), 'DA_XAC_NHAN');
select app.transition_class((select id from cl), 'DA_DUYET');
reset role;
-- Lớp mới đã tới ngày khai giảng (3 ngày trước), có buổi đúng ngày khai giảng nhưng chưa dạy (chưa Done).
update app.class set start_date = app.vn_today() - 3 where id = (select id from cl);
-- Mã cũ lớp riêng (số giả) để kiểm vẫn giữ vá 1014.
update app.class set legacy_ref = 'LR-0900102501|Em giả 1025|2014-01-02-TOAN' where id = (select id from cl);
insert into app.class_session (class_id, branch_id, session_date, start_time, end_time)
select id, branch_id, app.vn_today() - 3, '18:00', '19:30' from app.class where id = (select id from cl);
create function pg_temp.gv_state() returns text language sql as $$
  select r ->> 'state' from jsonb_array_elements(app.teacher_my_classes(p_include_ended => true) -> 'rows') r where r ->> 'class_id' = (select id::text from cl) $$;
create function pg_temp.crm_state() returns text language sql stable security definer as $$ select app.class_operating_status((select id from cl)) $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.crm_state(), 'CHUA_KHAI_GIANG', 'Dựng: CRM tính lớp chưa dạy buổi nào là Chưa khai giảng');
select is(pg_temp.gv_state(), 'CHUA_KHAI_GIANG', '1025: Lớp của tôi cùng trạng thái CRM (đã qua ngày khai giảng, chưa dạy: Chưa khai giảng)');
select is(app.teacher_class_overview((select id from cl)) -> 'class' ->> 'state', 'CHUA_KHAI_GIANG', '1025: Chi tiết lớp cùng trạng thái CRM');
select is((app.teacher_classes_overview() ->> 'active')::int, 0, '1025: ô lớp đang học không đếm lớp chưa dạy');
select is((app.teacher_my_classes(p_state => 'DANG_HOC') -> 'rows') @> jsonb_build_array(jsonb_build_object('class_id', (select id from cl))), false,
          '1025 chặn: lọc Đang học không ra lớp chưa dạy');

reset role;
-- Lớp có buổi đã học ở hệ thống cũ: Đang học ở cả hai.
update app.class set legacy_sessions_done = 2 where id = (select id from cl);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.gv_state(), 'DANG_HOC', '1025: lớp đã học (hệ thống cũ) là Đang học ở Lớp của tôi');
select is(app.teacher_class_overview((select id from cl)) -> 'class' ->> 'state', 'DANG_HOC', '1025: Chi tiết lớp Đang học');
select is((app.teacher_classes_overview() ->> 'active')::int, 1, '1025: ô lớp đang học đếm lớp đã học');
select is(pg_temp.err($$select app.teacher_my_classes(p_search => '0900102501')$$), null, '1025: tìm vẫn chạy (giữ vá 1014)');
select is(jsonb_array_length(app.teacher_my_classes(p_search => '0900102501') -> 'rows'), 0, '1025 chặn: giữ vá 1014, không dò SĐT qua mã cũ');

select * from finish();
rollback;
