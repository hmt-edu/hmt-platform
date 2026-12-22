-- Migration 975 (Soi UX 22/12, KH-L1 dòng 2): danh sách Học sinh, Phụ huynh trả cờ `waiting_class` khi có ghi danh Chờ xếp lớp.
-- Luật: R-CRM-28 («Đang học tại» tính từ lớp đang học), R-GD-05 (Chờ xếp lớp = chưa có dòng xếp lớp đang mở). Dữ liệu giả.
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
insert into u (key) values ('admin'), ('cskh1'), ('cskh5'), ('gv5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@k975.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@k975.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key = 'cskh1' then 'CS1' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case when key = 'admin' then 'ADMIN' when key like 'cskh%' then 'CSKH' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
grant execute on all functions in schema pg_temp to public;

-- Phụ huynh giả: A (CS1, con chỉ có ghi danh Chờ xếp lớp), B (CS1, con Đang học).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values
  ('PHK975A', 'Phụ huynh giả 975 A', '0900975001', pg_temp.cs('CS1')), ('PHK975B', 'Phụ huynh giả 975 B', '0900975002', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id) values
  ('HSK975A', (select id from app.parent where code = 'PHK975A'), 'Em giả 975 A', 2012, pg_temp.cs('CS1')),
  ('HSK975B', (select id from app.parent where code = 'PHK975B'), 'Em giả 975 B', 2012, pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, delivery_mode_code, status_code, purchased_hours, gifted_hours)
  select 'GDK975' || right(st.code, 1), st.id, st.parent_id, st.branch_id, 'TOAN', 'OFF',
         case when st.code = 'HSK975A' then 'CHO_XEP_LOP' else 'DANG_HOC' end, 24, 0
    from app.student st where st.code in ('HSK975A', 'HSK975B')$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
create temp table hs as select r from jsonb_array_elements(app.list_students(jsonb_build_object('search', 'gia 975')) -> 'rows') r;
create temp table ph as select r from jsonb_array_elements(app.list_parents(jsonb_build_object('search', 'gia 975')) -> 'rows') r;
-- Học sinh.
select is((select (r ->> 'waiting_class')::boolean from hs where r ->> 'code' = 'HSK975A'), true,
          'Đúng: em chỉ có ghi danh Chờ xếp lớp có cờ waiting_class (ô Đang học tại, Lớp ghi «Chờ xếp lớp»)');
select is((select r -> 'studying_at' from hs where r ->> 'code' = 'HSK975A'), '[]'::jsonb, 'Em chờ xếp lớp: Đang học tại vẫn trống (R-CRM-28, tính từ lớp)');
select is((select (r ->> 'waiting_class')::boolean from hs where r ->> 'code' = 'HSK975B'), false, 'Chặn: em Đang học không có cờ chờ xếp lớp');
select is((select r ->> 'status' from hs where r ->> 'code' = 'HSK975A'), 'DANG_HOC', 'Tình trạng không đổi ở mig 975 (chờ Chat/anh chốt)');
-- Phụ huynh.
select is((select (r ->> 'waiting_class')::boolean from ph where r ->> 'code' = 'PHK975A'), true, 'Đúng: phụ huynh có con chờ xếp lớp có cờ waiting_class');
select is((select (r ->> 'waiting_class')::boolean from ph where r ->> 'code' = 'PHK975B'), false, 'Chặn: phụ huynh có con Đang học, không chờ xếp lớp, không có cờ');
-- Quyền giữ như cũ.
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is(pg_temp.err($$select app.list_parents('{}')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không xem danh sách phụ huynh');
reset role;
set local role anon;
select is(pg_temp.err($$select app.list_students('{}')$$), '42501', 'Chặn: khách chưa đăng nhập không gọi được list_students');
reset role;

select * from finish();
rollback;
