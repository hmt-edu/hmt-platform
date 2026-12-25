-- Mig 1107: lượt nạp ghi giữ khoá loại + cơ sở tới hết giao dịch (chặn hai lượt song song tạo trùng mã cũ); xem trước không khoá;
-- nạp lại lớp trùng mã cũ cùng cơ sở là TRUNG. Dữ liệu giả. Dựng như bài 1080.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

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
-- Khoá tư vấn của chính phiên đang giữ ứng với loại + cơ sở (cùng công thức app.import_lock).
create function pg_temp.giu_khoa(p_kind text, p_branch text) returns boolean language sql security definer as $$
  select exists (select from pg_locks l
                  where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted
                    and ((l.classid::bigint << 32) | l.objid::bigint) = hashtextextended('hmt_import:' || p_kind || ':' || p_branch, 0)) $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1107.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1107.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);

create temp table lr (k text primary key, j jsonb);
grant all on lr to public;
create function pg_temp.lop(p_n integer, p_ref text) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp riêng', 'mon', 'Toán', 'khoi', '6', 'lich_hoc', '',
    'ngay_khai_giang', '2026-07-18', 'tinh_trang', 'Đang chạy', 'co_so', 'CS1', 'phan_loai', 'CB', 'so_buoi', '10', 'nam_hoc', '2627') $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- K3: xem trước không khoá.
insert into lr select 'XEM', app.import_training_records('LOP', jsonb_build_array(pg_temp.lop(2, 'L1107-A')), false, 'lop.csv');
select ok(not pg_temp.giu_khoa('LOP', 'CS1'), 'Xem trước (không ghi): không giữ khoá nạp');

-- K1, K2: lượt ghi giữ khoá loại + cơ sở tới hết giao dịch.
insert into lr select 'GHI1', app.import_training_records('LOP', jsonb_build_array(pg_temp.lop(2, 'L1107-A')), true, 'lop.csv');
select is((select pg_temp.line(j, 2, 'status') from lr where k = 'GHI1'), 'HOP_LE', 'Dựng: lượt nạp đầu tạo lớp');
select ok(pg_temp.giu_khoa('LOP', 'CS1'), 'Đúng: lượt nạp ghi giữ khoá loại LOP, cơ sở CS1 tới hết giao dịch');
select ok(not pg_temp.giu_khoa('LOP', 'CS2'), 'Khoá theo cơ sở: không giữ khoá cơ sở khác');
select ok(not pg_temp.giu_khoa('HOC_SINH', 'CS1'), 'Khoá theo loại: không giữ khoá loại khác');

-- Trùng mã cũ cùng cơ sở: lượt thứ hai (sau khi lượt đầu xong) là TRUNG, không tạo lớp thứ hai.
insert into lr select 'GHI2', app.import_training_records('LOP', jsonb_build_array(pg_temp.lop(2, 'L1107-A')), true, 'lop.csv');
select is((select pg_temp.line(j, 2, 'status') from lr where k = 'GHI2'), 'TRUNG', 'Chặn: nạp lại lớp trùng mã cũ cùng cơ sở là TRUNG');
reset role;
select is((select count(*)::int from app.class where legacy_ref = 'L1107-A'), 1, 'Chặn: chỉ một lớp mang mã cũ đó');

-- Đường nạp Phụ huynh (app.import_records) cũng giữ khoá.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into lr select 'PH', app.import_records('PHU_HUYNH',
  '[{"row":2,"ma_cu":"PH1107-1","ho_ten":"Phụ huynh giả 1107","sdt":"0900110701","co_so":"CS1"}]'::jsonb, true, 'ph.csv');
select ok(pg_temp.giu_khoa('PHU_HUYNH', 'CS1'), 'Đúng: nạp Phụ huynh (import_records) cũng giữ khoá loại + cơ sở');
reset role;

select * from finish();
rollback;
