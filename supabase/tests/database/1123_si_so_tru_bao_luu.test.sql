-- Mig 1123 (Q-205, Chat 14:38): sĩ số lớp không tính em Bảo lưu, số em bảo lưu ghi riêng; chỗ còn lại vẫn giữ chỗ cho em bảo lưu. Dựng lớp như bài 1025; dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1123.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1123.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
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
reset role;
-- Lớp đặt sĩ số tối đa 10, có 3 em: 2 đang học, 1 bảo lưu.
update app.class set max_students = 10 where id = (select id from cl);
select set_config('hmt.migration', 'on', true);
insert into app.parent (code, full_name, phone, branch_id) values ('PH1123', 'Phụ huynh giả 1123', '0900112301', pg_temp.cs('CS1'));
insert into app.student (code, parent_id, full_name, birth_year, branch_id)
select s.code, p.id, s.name, 2012, p.branch_id from app.parent p, (values ('HS1123A', 'Em A'), ('HS1123B', 'Em B'), ('HS1123C', 'Em C')) s (code, name)
 where p.code = 'PH1123';
insert into app.enrollment (code, student_id, parent_id, branch_id, status_code)
select 'GD1123' || right(s.code, 1), s.id, s.parent_id, s.branch_id, case when s.code = 'HS1123C' then 'BAO_LUU' else 'DANG_HOC' end
  from app.student s where s.code like 'HS1123_';
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
select e.id, (select id from cl), e.branch_id, pg_temp.d() from app.enrollment e where e.code like 'GD1123_';
select set_config('hmt.migration', '', true);
create function pg_temp.crm_row() returns jsonb language sql as $$
  select r from jsonb_array_elements(app.list_classes(jsonb_build_object('search', (select code from app.class where id = (select id from cl)))) -> 'rows') r
   where r ->> 'id' = (select id::text from cl) $$;
create function pg_temp.gv_row() returns jsonb language sql as $$
  select r from jsonb_array_elements(app.teacher_my_classes(p_include_ended => true) -> 'rows') r where r ->> 'class_id' = (select id::text from cl) $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is((pg_temp.crm_row() ->> 'enrolled')::int, 2, '1123: danh sách Lớp, sĩ số không tính em Bảo lưu');
select is((pg_temp.crm_row() ->> 'on_hold')::int, 1, '1123: danh sách Lớp, số em bảo lưu trả riêng');
select is((pg_temp.crm_row() ->> 'seats_left')::int, 7, '1123 giữ: chỗ còn lại vẫn giữ chỗ cho em bảo lưu (10 - 3)');
select is((select count(*)::int from jsonb_array_elements(app.list_classes(jsonb_build_object('search', (select code from app.class where id = (select id from cl))),
             'size_desc') -> 'rows') r where r ->> 'id' = (select id::text from cl)), 1, '1123: sắp theo Sĩ số vẫn chạy sau khi vá');

select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is((pg_temp.gv_row() ->> 'student_count')::int, 2, '1123: cổng Giáo viên, sĩ số không tính em Bảo lưu');
select is((pg_temp.gv_row() ->> 'on_hold_count')::int, 1, '1123: cổng Giáo viên, số em bảo lưu trả riêng');
select is((app.teacher_classes_overview() ->> 'students')::int, 2, '1123: tổng quan Lớp của tôi, ô Học sinh không tính em Bảo lưu');
reset role;

-- Em bảo lưu quay lại học thì vào lại sĩ số.
select set_config('hmt.migration', 'on', true);
update app.enrollment set status_code = 'DANG_HOC' where code = 'GD1123C';
select set_config('hmt.migration', '', true);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is((pg_temp.crm_row() ->> 'enrolled')::int, 3, '1123: em hết bảo lưu, học lại thì tính vào sĩ số');
select is((pg_temp.crm_row() ->> 'on_hold')::int, 0, '1123: không còn em bảo lưu thì số bảo lưu là 0');
reset role;

select * from finish();
rollback;
