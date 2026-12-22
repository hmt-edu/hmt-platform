-- Migration 987 (soi UX Kế toán 22/12): (1) Số dư khách hàng lọc Nợ/Thừa và trả tổng nợ, tổng thừa (KT-04);
-- (3) gợi ý phụ huynh còn nợ đầu kỳ cho hộp Thu nợ đầu kỳ (KT-06, R-V2-15). Phần (2) người khớp đối soát kiểm ở 478. Dữ liệu giả.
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
insert into u (key) values ('cskh'), ('ke'), ('cskh5'), ('gv');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p987.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p987.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('cskh', 'CS1'), ('ke', 'CS1'), ('cskh5', 'CS5'), ('gv', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('cskh', 'CSKH'), ('ke', 'ACCOUNTANT'), ('cskh5', 'CSKH'), ('gv', 'TEACHER')) as v (key, role) on v.key = u.key;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on function pg_temp.uid(text) to public;

-- Ba phụ huynh giả ở CS1 (mã riêng P987*): A nợ đầu kỳ 3.000.000, B thu thừa 500.000, C nợ 1.000.000 nhưng đã có phiếu chờ thu đủ (coi như hết nợ còn lại).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) select v.c, v.n, v.p, (select id from app.branch where code = 'CS1')
  from (values ('P987A', 'Phụ huynh nợ 987', '0900987001'), ('P987B', 'Phụ huynh thừa 987', '0900987002'), ('P987C', 'Phụ huynh hết nợ 987', '0900987003')) v (c, n, p)$$);
select pg_temp.sudo($$insert into app.customer_balance_entry (parent_id, branch_id, entry_type, amount, entry_date, source_ref)
  select p.id, p.branch_id, v.t, v.a, current_date, 'TEST-987' from app.parent p
    join (values ('P987A', 'DAU_KY_CONG_NO', -3000000), ('P987B', 'DAU_KY_THU_THUA', 500000), ('P987C', 'DAU_KY_CONG_NO', -1000000)) v (c, t, a) on v.c = p.code$$);
-- C đã thu đủ: một dòng Thu nợ đầu kỳ (dương) trong sổ.
select pg_temp.sudo($$insert into app.customer_balance_entry (parent_id, branch_id, entry_type, amount, entry_date, source_ref)
  select p.id, p.branch_id, 'THU_NO_DAU_KY', 1000000, current_date, 'TEST-987' from app.parent p where p.code = 'P987C'$$);

-- ================= (1) Số dư: lọc Nợ/Thừa, tổng hai phía =================
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select is((select count(*)::int from jsonb_array_elements(app.list_customer_balances('{"q": "987", "sign": "NO"}') -> 'rows') r where r ->> 'parent_code' = 'P987A'), 1,
  'KT-04 (987): lọc Nợ có phụ huynh số dư âm');
select is((select count(*)::int from jsonb_array_elements(app.list_customer_balances('{"q": "987", "sign": "NO"}') -> 'rows') r where (r ->> 'balance')::bigint >= 0), 0,
  'KT-04 (987): lọc Nợ không có số dư dương hay bằng 0');
select is((app.list_customer_balances('{"q": "987", "sign": "THUA"}') ->> 'total')::int, 1, 'KT-04 (987): lọc Thừa ra 1 phụ huynh');
select is((app.list_customer_balances('{"q": "987"}') ->> 'sum_debt')::bigint, 3000000::bigint, 'KT-04 (987): tổng nợ ghi số dương 3.000.000 (C đã thu đủ thì số dư 0)');
select is((app.list_customer_balances('{"q": "987"}') ->> 'sum_credit')::bigint, 500000::bigint, 'KT-04 (987): tổng thừa 500.000');
select is((app.list_customer_balances('{"q": "987", "sign": "THUA"}') ->> 'sum_debt')::bigint, 3000000::bigint, 'KT-04 (987): tổng hai phía không đổi theo lọc Nợ/Thừa');
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select is(pg_temp.err($$select app.list_customer_balances('{}')$$), 'HMT_KHONG_CO_QUYEN', 'KT-04 (987) chặn: giáo viên không xem số dư');

-- ================= (3) Gợi ý phụ huynh còn nợ đầu kỳ =================
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is((select jsonb_agg(r ->> 'code' order by r ->> 'code') from jsonb_array_elements(app.list_opening_debt_parents('987') -> 'rows') r), '["P987A"]'::jsonb,
  'KT-06 (987): chỉ gợi ý phụ huynh còn nợ (không gợi ý phụ huynh thừa, phụ huynh đã thu đủ)');
select is((select (r ->> 'remaining')::bigint from jsonb_array_elements(app.list_opening_debt_parents('987') -> 'rows') r where r ->> 'code' = 'P987A'), 3000000::bigint,
  'KT-06 (987): kèm số nợ còn lại');
select is(jsonb_array_length(app.list_opening_debt_parents('0900987001') -> 'rows'), 1, 'KT-06 (987): tìm được theo số điện thoại');
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select is(jsonb_array_length(app.list_opening_debt_parents('987') -> 'rows'), 0, 'KT-06 (987) chặn: CSKH cơ sở khác không thấy phụ huynh CS1');
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select is(pg_temp.err($$select app.list_opening_debt_parents('987')$$), 'HMT_KHONG_CO_QUYEN', 'KT-06 (987) chặn: không có quyền tạo phiếu thu');

select * from finish();
rollback;
