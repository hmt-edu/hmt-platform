-- Mig 1052 (Chat 15:12 23/12/2026; Soi UX 2 khung SOI2_KT01): Khoản tiền vào trả Hình thức và Tài khoản nhận của phiếu thu; khoản đảo lấy của phiếu khoản gốc. Dữ liệu giả.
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
insert into u (key) values ('admin'), ('gv5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1052.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1052.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case when key = 'admin' then 'ADMIN' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
grant execute on all functions in schema pg_temp to public;

-- Dữ liệu giả (replica để khỏi dựng chuỗi đơn, phiếu): hai phiếu thu CS5 (chuyển khoản có tài khoản nhận; tiền mặt không có),
-- ba khoản tiền vào: một mỗi phiếu và một khoản đảo của khoản thứ nhất (không có phiếu riêng).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH1052', 'Phụ huynh giả 1052', '0900105201', (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.catalog_item (catalog_code, code, name, sort_order) values ('RECEIVING_ACCOUNT', 'TK1052', 'Tài khoản giả 1052', 99)$$);
select pg_temp.sudo($$set local session_replication_role = 'replica'$$);
select pg_temp.sudo($$insert into app.receipt (code, order_id, parent_id, branch_id, collect_branch_id, amount, payment_method_code, receiving_account_code)
  select v.c, gen_random_uuid(), (select id from app.parent where code = 'PH1052'), b.id, b.id, 100000, v.m, v.a
    from app.branch b, (values ('PT1052-1', 'CHUYEN_KHOAN', 'TK1052'), ('PT1052-2', 'TIEN_MAT', null)) v (c, m, a) where b.code = 'CS5'$$);
select pg_temp.sudo($$insert into app.money_in (code, receipt_id, order_id, parent_id, branch_id, amount)
  select v.c, (select id from app.receipt where code = v.r), (select order_id from app.receipt where code = v.r),
         (select id from app.parent where code = 'PH1052'), (select id from app.branch where code = 'CS5'), 100000
    from (values ('KTV1052-1', 'PT1052-1'), ('KTV1052-2', 'PT1052-2')) v (c, r)$$);
select pg_temp.sudo($$insert into app.money_in (code, receipt_id, order_id, parent_id, branch_id, amount, reversal_of, reason_code)
  select 'KTV1052-3', null, m.order_id, m.parent_id, m.branch_id, -100000, m.id,
         (select code from app.catalog_item where catalog_code = 'REVERSAL_REASON' order by sort_order limit 1) from app.money_in m where m.code = 'KTV1052-1'$$);
select pg_temp.sudo($$set local session_replication_role = 'origin'$$);

create function pg_temp.row1052(p_code text) returns jsonb language sql stable as
  $$ select r from jsonb_array_elements(app.list_money_in(jsonb_build_object('q', 'KTV1052')) -> 'rows') r where r ->> 'code' = p_code $$;
grant execute on function pg_temp.row1052(text) to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((app.list_money_in(jsonb_build_object('q', 'KTV1052')) ->> 'total')::int, 3, 'Khoản tiền vào: ba khoản giả, bộ lọc như cũ');
select is(pg_temp.row1052('KTV1052-1') ->> 'payment_method_name', 'Chuyển khoản', 'Hình thức lấy từ phiếu thu của khoản');
select is(pg_temp.row1052('KTV1052-1') ->> 'receiving_account_name', 'Tài khoản giả 1052', 'Tài khoản nhận lấy từ phiếu thu của khoản');
select is(pg_temp.row1052('KTV1052-2') ->> 'payment_method_code', 'TIEN_MAT', 'Phiếu tiền mặt: Hình thức Tiền mặt');
select ok(pg_temp.row1052('KTV1052-2') -> 'receiving_account_name' = 'null'::jsonb, 'Phiếu chưa ghi tài khoản nhận: để trống');
select is(pg_temp.row1052('KTV1052-3') ->> 'payment_method_name', 'Chuyển khoản', 'Khoản đảo: Hình thức lấy từ phiếu của khoản gốc');
select is(pg_temp.row1052('KTV1052-3') ->> 'receiving_account_code', 'TK1052', 'Khoản đảo: Tài khoản nhận lấy từ phiếu của khoản gốc');
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is(pg_temp.err($$select app.list_money_in('{}'::jsonb)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên vẫn không xem được sổ khoản tiền vào');

select * from finish();
rollback;
