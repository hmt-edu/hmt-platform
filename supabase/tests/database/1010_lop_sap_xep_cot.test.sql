-- Mig 1010 (Soi UX Đào tạo dòng 11): danh sách Lớp sắp theo Môn, Cơ sở, Sĩ số, Khai giảng ở máy chủ. Dựng theo test 614b; dữ liệu giả.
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
create function pg_temp.sid(p_code text) returns uuid language sql stable security definer as $$ select id from app.student where code = p_code $$;
create function pg_temp.cid(p_code text) returns uuid language sql stable security definer as $$ select id from app.class where code = p_code $$;
create function pg_temp.tid(p_code text) returns uuid language sql stable security definer as $$ select id from app.upsale_ticket where code = p_code $$;
create function pg_temp.stage(p_code text) returns text language sql stable security definer as $$ select stage_code from app.upsale_ticket where code = p_code $$;
create function pg_temp.evs(p_code text) returns text language sql stable security definer as $$
  select string_agg(event_type, ',' order by seq) from app.upsale_ticket_event where ticket_id = pg_temp.tid(p_code) $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh1'), ('cskh5'), ('bm1'), ('ke1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p999.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p999.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('cskh1', 'CS1'), ('cskh5', 'CS5'), ('bm1', 'CS1'), ('ke1', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('cskh1', 'CSKH'), ('cskh5', 'CSKH'), ('bm1', 'BRANCH_MANAGER'), ('ke1', 'ACCOUNTANT')) as v (key, role) on v.key = u.key;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAN_HANG', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);

-- Ba lớp CS1: Toán (khai giảng hôm nay, 2 em), Đại số (khai giảng 10 ngày trước, 0 em), Hình học (khai giảng sau 10 ngày, 1 em). Mã lớp theo thứ tự X999A..C.
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
  select v.code, b.id, '2627', v.subj, 'K09', 'CB', 'A', current_date + v.d, 10 from app.branch b,
    (values ('X999A', 'TOAN', 0), ('X999B', 'DAI', -10), ('X999C', 'HINH', 10)) v (code, subj, d) where b.code = 'CS1'$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH999', 'Phụ huynh giả 999', '0900999001', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select s.code, p.id, s.name, 2012, p.branch_id from app.parent p, (values ('HS999A', 'Em A'), ('HS999B', 'Em B'), ('HS999C', 'Em C')) s (code, name) where p.code = 'PH999'$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, status_code)
  select 'GD999' || right(s.code, 1), s.id, s.parent_id, s.branch_id, 'DANG_HOC' from app.student s where s.code like 'HS999_'$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  select e.id, c.id, c.branch_id, current_date from app.enrollment e join app.class c on c.code = case when e.code = 'GD999C' then 'X999C' else 'X999A' end
   where e.code like 'GD999_'$$);
create function pg_temp.first(p_sort text) returns text language sql stable as $$
  select app.list_classes('{"search": "x999"}'::jsonb, p_sort) -> 'rows' -> 0 ->> 'code' $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is((app.list_classes('{"search": "x999"}'::jsonb) ->> 'total')::int, 3, '1010: ba lớp mẫu');
select is(pg_temp.first('code_asc'), 'X999A', '1010: mặc định theo mã tăng');
select is(pg_temp.first('code_desc'), 'X999C', '1010: mã giảm dần');
select is(pg_temp.first('subject_asc'), 'X999B', '1010: Môn tăng dần theo tên (Đại số trước)');
select is(pg_temp.first('subject_desc'), 'X999A', '1010: Môn giảm dần (Toán trước)');
select is(pg_temp.first('size_desc'), 'X999A', '1010: Sĩ số giảm dần (2 em trước)');
select is(pg_temp.first('size_asc'), 'X999B', '1010: Sĩ số tăng dần (0 em trước)');
select is(pg_temp.first('start_asc'), 'X999B', '1010: Khai giảng tăng dần');
select is(pg_temp.first('start_desc'), 'X999C', '1010: Khai giảng giảm dần');
select is(app.list_classes('{"search": "x999"}'::jsonb, 'size_desc') -> 'rows' -> 1 ->> 'code', 'X999C', '1010: thứ tự dòng trong trang đúng thứ tự sắp');
select is(app.list_classes('{"search": "x999"}'::jsonb, 'size_desc', 1, 1) -> 'rows' -> 0 ->> 'code', 'X999C', '1010: phân trang sau khi sắp (trang 2)');
select is(pg_temp.first('la_qua'), 'X999A', '1010: giá trị sắp lạ về mặc định theo mã');
-- Quyền giữ nguyên bản 865.
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select is((app.list_classes('{"search": "x999"}'::jsonb, 'size_desc') ->> 'total')::int, 0, '1010 chặn: cơ sở khác không thấy lớp CS1');
reset role;

select * from finish();
rollback;
