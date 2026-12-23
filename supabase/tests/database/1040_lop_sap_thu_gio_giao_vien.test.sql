-- Mig 1040 (Soi UX Đào tạo dòng 11): danh sách Lớp sắp theo Thứ, Giờ học, Giáo viên ở máy chủ; lớp chưa có khung giờ xuống cuối. Dữ liệu giả.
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('bm1'), ('cskh5'), ('gva'), ('gvb');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1040.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, v.name, u.key || '@p1040.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('bm1', 'Giả bm1', 'CS1'), ('cskh5', 'Giả cskh5', 'CS5'), ('gva', 'An Giả', 'CS1'), ('gvb', 'Bình Giả', 'CS1')) as v (key, name, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('bm1', 'BRANCH_MANAGER'), ('cskh5', 'CSKH'), ('gva', 'TEACHER'), ('gvb', 'TEACHER')) as v (key, role) on v.key = u.key;

-- Lớp X104A: Thứ 4 08:00 (gv Bình). X104B: Thứ 2 18:00 và Thứ 6 07:00 (gv An). X104C: chưa có khung giờ.
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
  select v.code, b.id, '2627', 'TOAN', 'K09', 'CB', 'A', current_date, 10 from app.branch b,
    (values ('X104A'), ('X104B'), ('X104C')) v (code) where b.code = 'CS1'$$);
select pg_temp.sudo($$insert into app.class_slot (class_id, branch_id, weekday, start_time, end_time, repeat_weeks, first_date, teacher_id)
  select c.id, c.branch_id, v.wd, v.st::time, v.en::time, 1, date_trunc('week', current_date)::date + v.wd - 1, (select id from pg_temp.u where key = v.gv)
    from app.class c join (values ('X104A', 3, '08:00', '09:30', 'gvb'), ('X104B', 1, '18:00', '19:30', 'gva'), ('X104B', 5, '07:00', '08:30', 'gva'))
         v (code, wd, st, en, gv) on v.code = c.code$$);
create function pg_temp.order_of(p_sort text) returns text language sql stable as $$
  select string_agg(r ->> 'code', ',' order by o) from jsonb_array_elements(app.list_classes('{"search": "x104"}'::jsonb, p_sort) -> 'rows')
         with ordinality as t (r, o) $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.order_of('weekday_asc'), 'X104B,X104A,X104C', '1040: Thứ tăng dần theo thứ sớm nhất (Thứ 2 trước Thứ 4), lớp chưa có lịch cuối');
select is(pg_temp.order_of('weekday_desc'), 'X104A,X104B,X104C', '1040: Thứ giảm dần, lớp chưa có lịch vẫn cuối');
select is(pg_temp.order_of('time_asc'), 'X104B,X104A,X104C', '1040: Giờ học tăng dần theo giờ bắt đầu sớm nhất (07:00 trước 08:00)');
select is(pg_temp.order_of('time_desc'), 'X104A,X104B,X104C', '1040: Giờ học giảm dần, lớp chưa có lịch cuối');
select is(pg_temp.order_of('teacher_asc'), 'X104B,X104A,X104C', '1040: Giáo viên tăng dần theo tên (An trước Bình), lớp chưa có giáo viên cuối');
select is(pg_temp.order_of('teacher_desc'), 'X104A,X104B,X104C', '1040: Giáo viên giảm dần');
select is(pg_temp.order_of('code_asc'), 'X104A,X104B,X104C', '1040: sắp cũ theo mã giữ nguyên');
select is(app.list_classes('{"search": "x104"}'::jsonb, 'weekday_asc', 1, 1) -> 'rows' -> 0 ->> 'code', 'X104A', '1040: phân trang sau khi sắp (trang 2)');
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select is((app.list_classes('{"search": "x104"}'::jsonb, 'weekday_asc') ->> 'total')::int, 0, '1040 chặn: cơ sở khác không thấy lớp CS1');
reset role;

select * from finish();
rollback;
