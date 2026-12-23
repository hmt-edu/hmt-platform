-- Migration 999: Thu nợ đầu kỳ so ngày thu với ngày Việt Nam (app.vn_today), không với current_date (UTC). Dữ liệu giả, dựng như bài 251.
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
grant execute on all functions in schema pg_temp to public;
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('cskh');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p999.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p999.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'CSKH' from u;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAN_HANG', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'opening_debt_receipt_enabled'$$);
-- Phụ huynh giả ở CS1 nợ đầu kỳ 3.000.000.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH999A', 'Phụ huynh giả 999', '0900999001', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HS999A', id, 'Em giả 999', 2012, branch_id from app.parent where code = 'PH999A'$$);
select pg_temp.sudo($$insert into app.customer_balance_entry (parent_id, student_id, branch_id, entry_type, amount, entry_date, source_ref)
  select s.parent_id, s.id, s.branch_id, 'DAU_KY_CONG_NO', -3000000, app.vn_today(), 'TEST-999' from app.student s where s.code = 'HS999A'$$);
create function pg_temp.pid() returns uuid language sql stable security definer as $$ select id from app.parent where code = 'PH999A' $$;
create function pg_temp.paid_on(p_id uuid) returns date language sql stable security definer as $$ select paid_on from app.receipt where id = p_id $$;
create function pg_temp.dat(p_amount bigint, p_paid_on date) returns jsonb language sql as $$
  select jsonb_strip_nulls(jsonb_build_object('amount', p_amount, 'payment_method_code', 'TIEN_MAT', 'paid_on', p_paid_on)) $$;
create temp table rc (v jsonb);
grant all on rc to public;
grant execute on all functions in schema pg_temp to public;

-- ---- app.vn_today: giờ cố định ----
select is(app.vn_today(timestamptz '2026-12-22 17:30:00+00'), date '2026-12-23', 'Ngày VN: 00:30 giờ VN (17:30 UTC hôm trước) đã là ngày mới');
select is(app.vn_today(timestamptz '2026-12-22 16:59:00+00'), date '2026-12-22', 'Ngày VN: 23:59 giờ VN vẫn là ngày cũ');
select is(app.vn_today(timestamptz '2026-12-23 05:00:00+00'), date '2026-12-23', 'Ngày VN: giữa ngày trùng ngày UTC');

-- ---- Hai hàm không còn so với current_date (tái hiện lỗi: chặn sai từ 00:00 tới 07:00 giờ VN) ----
select is(position('current_date' in pg_get_functiondef('app.create_opening_debt_receipt(uuid, jsonb)'::regprocedure)), 0,
          'Tạo phiếu nợ đầu kỳ: không còn dùng current_date (UTC)');
select is(position('current_date' in pg_get_functiondef('app.save_opening_debt_receipt(uuid, jsonb)'::regprocedure)), 0,
          'Sửa phiếu nợ đầu kỳ: không còn dùng current_date (UTC)');

set local role authenticated;
select pg_temp.claims((select id from u where key = 'cskh'), 'aal1');

-- ---- Đúng: ngày thu là hôm nay theo ngày VN ----
insert into rc select app.create_opening_debt_receipt(pg_temp.pid(), pg_temp.dat(1000000, app.vn_today()));
select is(pg_temp.paid_on((select (v ->> 'id')::uuid from rc limit 1)), app.vn_today(), 'Tạo phiếu: ngày thu hôm nay theo ngày VN được nhận');
delete from rc;
insert into rc select app.create_opening_debt_receipt(pg_temp.pid(), pg_temp.dat(500000, null));
select is(pg_temp.paid_on((select (v ->> 'id')::uuid from rc limit 1)), app.vn_today(), 'Tạo phiếu: bỏ trống ngày thu thì lấy hôm nay theo ngày VN');
select lives_ok($$select app.save_opening_debt_receipt((select (v ->> 'id')::uuid from rc limit 1), pg_temp.dat(600000, app.vn_today()))$$,
                'Sửa phiếu: ngày thu hôm nay theo ngày VN được nhận');

-- ---- Bị chặn: ngày thu ở tương lai theo ngày VN ----
select is(pg_temp.err($$select app.create_opening_debt_receipt(pg_temp.pid(), pg_temp.dat(1000, app.vn_today() + 1))$$), 'HMT_NGAY_THU_SAI',
          'Chặn: tạo phiếu ngày thu ngày mai (theo ngày VN)');
select is(pg_temp.err($$select app.save_opening_debt_receipt((select (v ->> 'id')::uuid from rc limit 1), pg_temp.dat(600000, app.vn_today() + 1))$$), 'HMT_NGAY_THU_SAI',
          'Chặn: sửa phiếu sang ngày thu ngày mai (theo ngày VN)');
reset role;
select ok(not has_function_privilege('anon', 'app.vn_today(timestamptz)', 'execute'), 'Chặn: người chưa đăng nhập không gọi được app.vn_today');

select * from finish();
rollback;
