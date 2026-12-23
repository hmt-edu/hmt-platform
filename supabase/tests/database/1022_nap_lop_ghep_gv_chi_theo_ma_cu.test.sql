-- Migration 1022: nạp Lớp chỉ ghép giáo viên theo mã nhân viên cũ (legacy_staff_code); không đoán theo staff_code mới; hai người cùng mã thì không gắn.
-- Dữ liệu giả. Dựng như bài 812.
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
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1'), ('gv2'), ('gv3'), ('gv4');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email, encrypted_password) select id, 'authenticated', 'authenticated', key || '@nap1022.hoamatoan.invalid', 'băm-giả' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1022.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
-- gv1: mang mã cũ riêng. gv2: KHÔNG có mã cũ, mã nhân sự mới GV91022 (cùng số với ma_gv cũ «91022» của lớp). gv3, gv4: cùng một mã cũ.
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'GVCU-1022' where id = pg_temp.uid('gv1')$$);
select pg_temp.sudo($$update app.user_account set staff_code = 'GV91022' where id = pg_temp.uid('gv2')$$);
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'GVCU-TRUNG' where id in (pg_temp.uid('gv3'), pg_temp.uid('gv4'))$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp chung', 'mon', 'Toán', 'khoi', '4', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
    'ngay_khai_giang', '2026-07-18', 'tinh_trang', 'Đang chạy', 'co_so', 'CS1', 'phan_loai', 'CB', 'trinh_do', 'A', 'so_buoi', '4', 'nam_hoc', '2627') || p_over $$;
grant execute on function pg_temp.lop(integer, text, jsonb) to public;
create temp table lr (j jsonb);
grant all on lr to public;
insert into lr select app.import_training_records('LOP', jsonb_build_array(
  pg_temp.lop(2, 'L1022-MA', '{"ma_gv":"GVCU-1022"}'),
  pg_temp.lop(3, 'L1022-DOAN', '{"ma_gv":"91022"}'),
  pg_temp.lop(4, 'L1022-TRUNG', '{"ma_gv":"GVCU-TRUNG"}')), true, 'lop.csv');
create function pg_temp.gv(p_ref text) returns integer language sql as $$
  select count(distinct s.teacher_id)::int from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = p_ref and s.teacher_id is not null $$;
grant execute on all functions in schema pg_temp to public;

select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from lr), '3/0', 'Dựng: cả ba lớp nạp được');
select is((select count(*)::int from app.class_session s join app.class c on c.id = s.class_id
            where c.legacy_ref = 'L1022-MA' and s.teacher_id = pg_temp.uid('gv1')) > 0, true,
          'Đúng: một tài khoản mang mã nhân viên cũ thì gắn giáo viên đó');
select is(pg_temp.gv('L1022-DOAN'), 0, 'Chặn: không đoán giáo viên theo mã nhân sự mới (GV + ma_gv)');
select ok(pg_temp.line((select j from lr), 3, 'warnings') like '%Chưa ghép được giáo viên%', 'Không ghép được thì cảnh báo như cũ');
select is(pg_temp.gv('L1022-TRUNG'), 0, 'Chặn: hai tài khoản cùng mã nhân viên cũ thì không gắn ai');
select ok(pg_temp.line((select j from lr), 4, 'warnings') like '%Có nhiều tài khoản cùng mã giáo viên cũ%', 'Hai người cùng mã thì cảnh báo riêng');

select * from finish();
rollback;
