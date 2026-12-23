-- Migration 1036: nạp Lớp gắn CSKH phụ trách (ma_cskh) theo mã nhân viên cũ hoặc tên đăng nhập; đúng một tài khoản khớp mới gắn, không đoán.
-- Dữ liệu giả. Dựng như bài 1022.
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
insert into u (key) values ('admin'), ('cs1'), ('cs2'), ('cs3'), ('cs4'), ('cs5'), ('cs6');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email, encrypted_password) select id, 'authenticated', 'authenticated', key || '@nap1036.hoamatoan.invalid', 'băm-giả' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1036.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
-- cs1: mã nhân viên cũ riêng. cs2: tên đăng nhập riêng. cs3, cs4: cùng mã cũ. cs5 mang mã cũ «CHEO1036», cs6 có tên đăng nhập «cheo1036».
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'CSKHCU-1036' where id = pg_temp.uid('cs1')$$);
select pg_temp.sudo($$update app.user_account set username = 'cskh.ten1036' where id = pg_temp.uid('cs2')$$);
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'CSKHCU-TRUNG' where id in (pg_temp.uid('cs3'), pg_temp.uid('cs4'))$$);
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'CHEO1036' where id = pg_temp.uid('cs5')$$);
select pg_temp.sudo($$update app.user_account set username = 'cheo1036' where id = pg_temp.uid('cs6')$$);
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
  pg_temp.lop(2, 'L1036-MA', '{"ma_cskh":"CSKHCU-1036"}'),
  pg_temp.lop(3, 'L1036-TEN', '{"ma_cskh":"CSKH.Ten1036"}'),
  pg_temp.lop(4, 'L1036-TRUNG', '{"ma_cskh":"CSKHCU-TRUNG"}'),
  pg_temp.lop(5, 'L1036-CHEO', '{"ma_cskh":"CHEO1036"}'),
  pg_temp.lop(6, 'L1036-KHONG', '{"ma_cskh":"KHONG-AI-1036"}'),
  pg_temp.lop(7, 'L1036-TRONG')), true, 'lop.csv');
create function pg_temp.ck(p_ref text) returns uuid language sql security definer as $$ select cskh_id from app.class where legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from lr), '6/0', 'Dựng: cả sáu lớp nạp được');
select is(pg_temp.ck('L1036-MA'), pg_temp.uid('cs1'), 'Đúng: một tài khoản mang mã nhân viên cũ thì gắn CSKH đó');
select is(pg_temp.ck('L1036-TEN'), pg_temp.uid('cs2'), 'Đúng: khớp tên đăng nhập (không phân biệt hoa thường) thì gắn');
select is(pg_temp.ck('L1036-TRUNG'), null, 'Chặn: hai tài khoản cùng mã cũ thì không gắn ai');
select ok(pg_temp.line((select j from lr), 4, 'warnings') like '%Có nhiều tài khoản cùng mã CSKH%', 'Hai người cùng mã thì cảnh báo');
select is(pg_temp.ck('L1036-CHEO'), null, 'Chặn: mã cũ của người này trùng tên đăng nhập người khác thì không gắn ai');
select ok(pg_temp.line((select j from lr), 5, 'warnings') like '%Có nhiều tài khoản cùng mã CSKH%', 'Khớp chéo hai người thì cảnh báo');
select is(pg_temp.ck('L1036-KHONG'), null, 'Không ai khớp thì để trống');
select ok(pg_temp.line((select j from lr), 6, 'warnings') like '%Chưa ghép được CSKH phụ trách%', 'Không ai khớp thì cảnh báo');
select is(pg_temp.ck('L1036-TRONG'), null, 'Cột trống thì không gắn');
select ok(coalesce(pg_temp.line((select j from lr), 7, 'warnings'), '') not like '%CSKH%', 'Cột trống thì không cảnh báo CSKH');

-- Chặn: người dùng không gọi thẳng hàm phụ ghép tài khoản.
select is(pg_temp.err($$select app.import_staff_matches('CSKHCU-1036')$$), '42501', 'Người dùng không gọi thẳng app.import_staff_matches');

select * from finish();
rollback;
