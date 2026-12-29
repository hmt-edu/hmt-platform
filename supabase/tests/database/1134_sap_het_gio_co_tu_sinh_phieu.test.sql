-- Migration 1134 (Chat 09:37 29/12 mục 4): mỗi dòng Sắp hết giờ có «upsale_auto» = cơ sở của lớp bật tự sinh phiếu tái tục.
-- Dữ liệu giả; phần dựng chép từ bài 1068 (đổi hậu tố D1068 thành D1134), thêm lớp ở CS5.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('gv5');  -- gv5: giáo viên CS5 (808: tránh trùng giờ giáo viên)
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1134.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1134.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('gv5', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('gv5', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, (values ('VAN_HANH_LOP'), ('CHUYEN_LOP'), ('SAP_HET_GIO')) v (m) where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.mon() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
-- Lớp: p_wd thứ trong tuần (1 = Hai), p_first ngày buổi đầu, p_rep lặp mỗi N tuần, sĩ số tối đa.
create function pg_temp.mkclass(p_key text, p_branch text, p_wd integer, p_first date, p_rep integer, p_max integer, p_subject text default 'TOAN', p_teacher text default 'gv1') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs(p_branch), 'year_code', '2627', 'subject_code', p_subject, 'grade_code', 'K08',
    'class_type_code', 'CB', 'level_code', 'A', 'max_students', p_max, 'start_date', pg_temp.mon(), 'total_sessions', 4,
    'slots', jsonb_build_array(jsonb_build_object('weekday', p_wd, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', p_rep,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
end $$;
create function pg_temp.approve(p_key text) returns void language plpgsql as $$
begin
  perform app.transition_class(pg_temp.c(p_key), 'DA_TRINH');
  perform app.transition_class(pg_temp.c(p_key), 'DA_XAC_NHAN');
  perform app.transition_class(pg_temp.c(p_key), 'DA_DUYET');
end $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1134', 'Phụ huynh giả D1134', '0900211341', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1134' || n, (select id from app.parent where code = 'PHD1134'), 'Em giả D1134 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 5) n$$);
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSD1134' || p_n $$;

-- Ghi danh giả ở cơ sở p_cs: xếp lớp, giờ trong sổ.
create function pg_temp.put(p_key text, p_n integer, p_class text, p_cs text, p_hours numeric) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDU' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs(p_cs), 'TOAN')
  returning id into v_id;
  update app.enrollment set status_code = 'DA_XEP_LOP' where id = v_id;
  insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date) values (v_id, pg_temp.c(p_class), pg_temp.cs(p_cs), pg_temp.mon());
  insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours) values (v_id, pg_temp.cs(p_cs), 'CAP_MUA', p_hours);
end $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('a', 'CS1', 1, pg_temp.mon(), 1, 0);
select pg_temp.approve('a');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select pg_temp.mkclass('b', 'CS5', 1, pg_temp.mon(), 1, 0, 'TOAN', 'gv5');
select pg_temp.approve('b');
select pg_temp.sudo($$select pg_temp.put('1', 1, 'a', 'CS1', 3)$$);
select pg_temp.sudo($$select pg_temp.put('2', 2, 'b', 'CS5', 3)$$);
-- Ngưỡng upsale cao để hai em vào danh sách; CS1 BẬT tự sinh phiếu, CS5 TẮT.
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value)
  select k, pg_temp.cs(cs), v from (values ('upsale_hours_left_threshold', 'CS1', '50'), ('upsale_hours_left_threshold', 'CS5', '50'),
    ('upsale_auto_generate_enabled', 'CS1', 'true'), ('upsale_auto_generate_enabled', 'CS5', 'false')) x (k, cs, v)
  on conflict (setting_key, branch_id) do update set value = excluded.value$$);
create function pg_temp.row1134(p_n integer) returns jsonb language sql as $$
  select r from jsonb_array_elements(app.list_expiring_enrollments('{}'::jsonb, 100, 0) -> 'rows') r where (r ->> 'student_id')::uuid = pg_temp.st(p_n) $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('admin'), 'aal1');
select isnt(pg_temp.row1134(1), null, '1134: em lớp CS1 có trong danh sách');
select is(pg_temp.row1134(1) -> 'upsale_auto', 'true'::jsonb, '1134: lớp ở cơ sở bật tự sinh phiếu thì upsale_auto = true');
select is(pg_temp.row1134(2) -> 'upsale_auto', 'false'::jsonb, '1134: lớp ở cơ sở tắt tự sinh phiếu thì upsale_auto = false');
-- Trưởng cơ sở CS1 thấy đúng giá trị của cơ sở mình.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.row1134(1) -> 'upsale_auto', 'true'::jsonb, '1134: trưởng cơ sở thấy upsale_auto theo cơ sở của lớp');
-- Các khoá cũ giữ nguyên (upsale_id, enrollments của 1068).
select ok(pg_temp.row1134(1) ? 'upsale_id' and pg_temp.row1134(1) ? 'enrollments', '1134: khoá cũ của dòng giữ nguyên');
-- Chặn: quyền không đổi.
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.list_expiring_enrollments('{}'::jsonb, 100, 0)$$), 'HMT_KHONG_CO_QUYEN', '1134 chặn: giáo viên không xem được danh sách Sắp hết giờ');

select * from finish();
rollback;
