-- TC-02 sửa phiếu thu nợ đầu kỳ Nháp (save_receipt → save_opening_debt_receipt, migration 252): các trường hợp BỊ CHẶN chưa có bài (R-V2-15; quyền, người lập, trạng thái, công tắc, dữ liệu sai). Dữ liệu giả.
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
insert into u (key) values ('cskh'), ('cskh_b'), ('cskh_cs2'), ('gv');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p718.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p718.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('cskh', 'CS1'), ('cskh_b', 'CS1'), ('cskh_cs2', 'CS2'), ('gv', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('cskh', 'CSKH'), ('cskh_b', 'CSKH'), ('cskh_cs2', 'CSKH'), ('gv', 'TEACHER')) as v (key, role) on v.key = u.key;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAN_HANG', id, true from app.branch where code in ('CS1', 'CS2')
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH718', 'Phụ huynh giả 718', '0900718001', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HS718', id, 'Em nợ đầu kỳ 718', 2012, branch_id from app.parent where code = 'PH718'$$);
select pg_temp.sudo($$insert into app.customer_balance_entry (parent_id, student_id, branch_id, entry_type, amount, entry_date, source_ref)
  select s.parent_id, s.id, s.branch_id, 'DAU_KY_CONG_NO', -3000000, current_date, 'TEST-718' from app.student s where s.code = 'HS718'$$);
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'opening_debt_receipt_enabled'$$);
create function pg_temp.pid() returns uuid language sql stable security definer as $$ select id from app.parent where code = 'PH718' $$;
create function pg_temp.sid() returns uuid language sql stable security definer as $$ select id from app.student where code = 'HS718' $$;
create temp table rid (v uuid);
grant all on rid to public;
create function pg_temp.dat(p_over jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_object('amount', 1000000, 'payment_method_code', 'TIEN_MAT') || p_over $$;
-- Sửa phiếu với dữ liệu ghi đè, trả mã lỗi (null = được).
create function pg_temp.sua(p_over jsonb default '{}') returns text language sql as $$
  select pg_temp.err(format('select app.save_receipt(%L, %L::jsonb)', (select v from rid), pg_temp.dat(p_over))) $$;
create function pg_temp.snap() returns text language sql stable security definer as $$
  select concat_ws('|', amount, payment_method_code, paid_on, collect_branch_id, receiver_id, status_code, coalesce(note, ''))
    from app.receipt where id = (select v from rid) $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims((select id from u where key = 'cskh'), 'aal1');
insert into rid select (app.create_opening_debt_receipt(pg_temp.pid(), pg_temp.dat(jsonb_build_object('student_id', pg_temp.sid()))) ->> 'id')::uuid;
create temp table goc as select pg_temp.snap() as s;
grant select on goc to public;

-- ---- Ai được sửa ----
select pg_temp.claims((select id from u where key = 'cskh_b'), 'aal1');
select is(pg_temp.sua('{"amount": 2000000}'), 'HMT_KHONG_PHAI_NGUOI_LAP', 'Người khác cùng cơ sở, cùng vai: không sửa được phiếu nợ đầu kỳ của người lập');
select pg_temp.claims((select id from u where key = 'cskh_cs2'), 'aal1');
select is(pg_temp.sua('{"amount": 2000000}'), 'HMT_KHONG_CO_QUYEN', 'CSKH cơ sở khác: không sửa được');
select pg_temp.claims((select id from u where key = 'gv'), 'aal1');
select is(pg_temp.sua('{"amount": 2000000}'), 'HMT_KHONG_CO_QUYEN', 'Giáo viên không có quyền tạo phiếu thu: không sửa được');
select pg_temp.claims((select id from u where key = 'cskh'), 'aal1');

-- ---- Dữ liệu sai ----
select is(pg_temp.sua('{"amount": 0}'), 'HMT_SO_TIEN_SAI', 'Số tiền 0: bị chặn');
select is(pg_temp.sua('{"amount": -1}'), 'HMT_SO_TIEN_SAI', 'Số tiền âm: bị chặn');
select is(pg_temp.sua('{"amount": "abc"}'), 'HMT_SO_TIEN_SAI', 'Số tiền không phải số: bị chặn');
select is(pg_temp.sua('{"amount": 1000.5}'), 'HMT_SO_TIEN_SAI', 'Số tiền lẻ dưới một đồng: bị chặn');
select is(pg_temp.sua('{"amount": null}'), 'HMT_SO_TIEN_SAI', 'Thiếu số tiền: bị chặn');
select is(pg_temp.sua('{"payment_method_code": ""}'), 'HMT_THIEU_HINH_THUC', 'Thiếu hình thức thanh toán: bị chặn');
select is(pg_temp.sua('{"payment_method_code": "KHONG_CO"}'), 'HMT_DANH_MUC_KHONG_CO', 'Hình thức không có trong danh mục: bị chặn');
select is(pg_temp.sua(jsonb_build_object('paid_on', app.vn_today() + 1)), 'HMT_NGAY_THU_SAI', 'Ngày thu tương lai: bị chặn');
select is(pg_temp.sua(jsonb_build_object('collect_branch_id', gen_random_uuid())), 'HMT_CO_SO_SAI', 'Cơ sở thu không tồn tại: bị chặn');
select is(pg_temp.sua(jsonb_build_object('receiver_id', gen_random_uuid())), 'HMT_NGUOI_NHAN_SAI', 'Người nhận không phải nhân sự: bị chặn');
select is(pg_temp.snap(), (select s from goc), 'Sau mọi lần bị chặn, phiếu giữ nguyên');

-- ---- Gọi thẳng hàm con với mã phiếu lạ ----
select is(pg_temp.err($$select app.save_opening_debt_receipt(gen_random_uuid(), pg_temp.dat())$$), 'HMT_KHONG_TIM_THAY', 'Phiếu không tồn tại: báo không tìm thấy');

-- ---- Công tắc thu nợ đầu kỳ tắt sau khi đã lập Nháp ----
select pg_temp.sudo($$update app.setting_def set value = 'false' where key = 'opening_debt_receipt_enabled'$$);
select is(pg_temp.sua('{"amount": 2000000}'), 'HMT_TINH_NANG_TAT', 'Công tắc tắt: không sửa được phiếu Nháp đã lập');
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'opening_debt_receipt_enabled'$$);
select is(pg_temp.sua('{"amount": 2000000}'), null, 'Bật lại: người lập sửa được (đối chứng)');

-- ---- Đã gửi Kế toán thì khoá ----
select is(app.submit_receipt((select v from rid)) ->> 'status', 'CHO_KE_TOAN', 'Gửi kế toán');
select is(pg_temp.sua('{"amount": 500000}'), 'HMT_SAI_TRANG_THAI', 'Phiếu đã gửi: không sửa được, kể cả người lập');
select is((select amount from app.receipt where id = (select v from rid)), 2000000::bigint, 'Số tiền giữ nguyên sau khi bị chặn');

select * from finish();
rollback;
