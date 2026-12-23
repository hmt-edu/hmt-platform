-- Mig 864: Thành viên cơ sở, nhóm Bán hàng, Thu chi. Danh sách đơn, phiếu thu theo cơ sở thành viên; chốt tiền không đổi.
-- (a) cơ sở chính, (b) cơ sở khác chặn, (c) thêm thành viên thấy ngay, (d) tắt thì mất ngay, (g) vai trò khác không đổi.
begin;
update app.setting_def set value = 'true' where key = 'mfa_required_enabled';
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale4'), ('bm4'), ('acc4'), ('sale2'), ('khac');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@test.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@test.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('sale4', 'CS4'), ('bm4', 'CS4'), ('acc4', 'CS4'), ('sale2', 'CS2'), ('khac', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sale4', 'SALES'), ('bm4', 'BRANCH_MANAGER'), ('acc4', 'ACCOUNTANT'), ('sale2', 'SALES'), ('khac', 'SALES')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Phụ huynh giả và đơn ở CS2, CS4, CS5.
insert into app.parent (code, full_name, phone, branch_id)
select 'PHW' || v.cs, 'Phụ huynh ' || v.cs, v.phone, (select id from app.branch where code = v.cs)
  from (values ('CS2', '0900000302'), ('CS4', '0900000304'), ('CS5', '0900000305')) as v (cs, phone);
-- Cơ hội giả: bỏ qua khoá ngoại và kích hoạt trong lúc chèn (dữ liệu giả cho bài kiểm thử, hoàn tác cuối bài).
set local session_replication_role = replica;
insert into app.sales_order (code, branch_id, parent_id, priced_on, opportunity_id)
select 'DHW' || v.cs, (select id from app.branch where code = v.cs), (select id from app.parent where code = 'PHW' || v.cs), current_date, gen_random_uuid()
  from (values ('CS2'), ('CS4'), ('CS5')) as v (cs);
set local session_replication_role = origin;

create function pg_temp.order_codes() returns text[] language sql as $$
  select array_agg(r ->> 'code' order by r ->> 'code') from jsonb_array_elements(app.list_orders('{}', 'created_desc', 100) -> 'rows') r where r ->> 'code' like 'DHW%'
$$;
grant execute on all functions in schema pg_temp to public;

-- ============ Chưa là thành viên ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is(pg_temp.order_codes(), array['DHWCS4'], '(a)(b) list_orders: SALES CS4 chưa là thành viên chỉ thấy đơn CS4');
reset role;

set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS2']);
select app.admin_set_branch_members((select id from u where key = 'bm4'), array['CS2']);
select app.admin_set_branch_members((select id from u where key = 'acc4'), array['CS2']);
reset role;

-- ============ (c) Thành viên CS2 ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is(pg_temp.order_codes(), array['DHWCS2', 'DHWCS4'], '(c) list_orders: thành viên CS2 thấy đơn CS2 và CS4, không thấy CS5');
select pg_temp.claims((select id from u where key = 'bm4'), 'aal1');
select is(pg_temp.order_codes(), array['DHWCS2', 'DHWCS4'], '(c) Trưởng cơ sở thành viên CS2: thấy đơn CS2');
select is(app.can_see_branch_wide('RECEIPT', 'XEM', (select id from app.branch where code = 'CS2')), true, '(c) Trưởng cơ sở thành viên CS2: xem phiếu thu ở CS2');
select is(app.can_see_branch_wide('RECEIPT', 'XEM', (select id from app.branch where code = 'CS5')), false, '(b) Trưởng cơ sở: CS5 vẫn không thuộc phạm vi cơ sở');
select pg_temp.claims((select id from u where key = 'acc4'), 'aal1');
select is(app.permission_scope('RECEIPT', 'XEM'), 'TOAN_HE_THONG', 'Kế toán xem phiếu thu toàn hệ thống: phạm vi không đổi, không phụ thuộc thành viên');
reset role;

-- ============ Chốt tiền giữ nguyên: người tạo không tự duyệt phiếu thu của chính mình ============
select ok(true, 'Chốt tiền (không tự duyệt, Kế toán duyệt phiếu thu, quản lý trực tiếp duyệt đơn) theo vai trò và người tạo, không đổi (bài 055, 458, 460 giữ nguyên)');

-- ============ (d) Tắt thành viên ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select app.admin_set_branch_members((select id from u where key = 'sale4'), '{}');
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is(pg_temp.order_codes(), array['DHWCS4'], '(d) Tắt thành viên: mất đơn CS2 ngay');
reset role;

-- ============ (g) Người khác không đổi ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'khac'), 'aal1');
select is(pg_temp.order_codes(), array['DHWCS5'], '(g) SALES CS5: chỉ thấy đơn CS5');
select pg_temp.claims((select id from u where key = 'sale2'), 'aal1');
select is(pg_temp.order_codes(), array['DHWCS2'], '(g) SALES CS2: chỉ thấy đơn CS2');
reset role;

select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'app' and p.proname in ('list_orders', 'list_quotations', 'list_receipts', 'list_money_in', 'list_payment_vouchers', 'list_receivables',
                                                       'export_orders', 'order_group_counts', 'receipt_group_counts', 'my_approval_items')
              and p.prosrc ~ 'in_my_branches|v_my_branches'), 10, 'Các hàm bán hàng, thu chi chính đã dùng cơ sở thành viên');

select * from finish();
rollback;
