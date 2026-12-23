-- Migration 780 (Code D, thẻ D6): tiền cọc và hạn phần còn lại nhập riêng trên đơn Nháp. Luật: R-TIEN-07, R-TIEN-20. Dữ liệu giả.
-- Giá dùng trong bài: 10 giờ LC-TOAN-K09 OFF = 2.200.000 đ; 5 giờ = 1.100.000 đ.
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
create function pg_temp.msg(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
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
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
create function pg_temp.lead_data(p_phone text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('parent_name', 'Chị Đơn Hàng', 'parent_phone', p_phone, 'student_name', 'Em Thử',
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra;
$$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm1b'), ('sales1'), ('sales5'), ('ke');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d780.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d780.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm1b', 'CS1'), ('sales1', 'CS1'), ('sales5', 'CS5'), ('ke', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm1b', 'BRANCH_MANAGER'), ('sales1', 'SALES'),
  ('sales5', 'SALES'), ('ke', 'ACCOUNTANT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, (values ('BAN_HANG'), ('VAN_HANH_LOP')) v (m) where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$create function pg_temp.pkg(p_code text) returns uuid language sql stable security definer as 'select id from app.sales_package where code = p_code'$$);
select pg_temp.sudo($$create function pg_temp.term(p_code text) returns uuid language sql stable security definer as 'select id from app.payment_term where code = p_code and version = 1'$$);
select pg_temp.sudo($$create function pg_temp.oid(p_phone text) returns uuid language sql stable security definer as 'select o.id from app.opportunity o join app.parent p on p.id = o.parent_id where p.phone = p_phone'$$);
select pg_temp.sudo($$create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as 'select id from app.lead where parent_phone = p_phone order by code limit 1'$$);
select pg_temp.sudo($$create function pg_temp.ps(p_phone text, p_pos integer) returns uuid language sql stable security definer as
  'select ps.id from app.prospect_student ps where ps.opportunity_id = pg_temp.oid(p_phone) and ps.position = p_pos'$$);
select pg_temp.sudo($$grant execute on function pg_temp.pkg(text), pg_temp.term(text), pg_temp.oid(text), pg_temp.lid(text), pg_temp.ps(text, integer) to public$$);
create function pg_temp.line(p_ps uuid, p_pkg text, p_mode text, p_qty numeric) returns jsonb language sql as $$
  select jsonb_build_object('kind', 'ENROL', 'prospect_student_id', p_ps, 'package_id', pg_temp.pkg(p_pkg), 'delivery_mode_code', p_mode,
                            'quantity', p_qty, 'discounts', '[]'::jsonb) $$;
grant execute on function pg_temp.line(uuid, text, text, numeric) to public;
create temp table os (key text primary key, id uuid);
grant all on os to public;
create function pg_temp.o(p_key text) returns uuid language sql stable as $$ select id from os where key = p_key $$;
grant execute on function pg_temp.o(text) to public;
-- ---------- Dựng đơn ----------
set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.set_manager(pg_temp.uid('sales1'), pg_temp.uid('bm1'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0900007001', '{"student_name": "Em Một", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900007002', '{"student_name": "Em Hai", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900007003', '{"student_name": "Em Bốn", "student_birth_year": 2012}'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0900007001'));
select app.create_opportunity(pg_temp.lid('0900007002'));
select app.create_opportunity(pg_temp.lid('0900007003'));
select pg_temp.sudo($$insert into app.prospect_student (opportunity_id, branch_id, position, full_name, birth_year)
  select o.id, o.branch_id, 2, 'Em Ba', 2014 from app.opportunity o where o.id = pg_temp.oid('0900007002')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8', substage_code = 'L8A' where id in (pg_temp.oid('0900007001'), pg_temp.oid('0900007002'), pg_temp.oid('0900007003'))$$);

-- Lịch đợt dạng «đợt:số ngày:số tiền».
select pg_temp.sudo($sql$create function pg_temp.sched() returns text language sql stable security definer as $f$
  select string_agg(seq || ':' || due_days || ':' || amount, ',' order by seq) from app.sales_order_installment where order_id = pg_temp.o('d') $f$$sql$);
select pg_temp.sudo($sql$create function pg_temp.pair() returns text language sql stable security definer as $f$
  select coalesce(deposit_amount::text, '-') || '/' || coalesce(balance_due_days::text, '-') from app.sales_order where id = pg_temp.o('d') $f$$sql$);
select pg_temp.sudo($$grant execute on function pg_temp.sched(), pg_temp.pair() to public$$);
create function pg_temp.dep(p_amount bigint, p_days integer) returns text language sql as $$
  select pg_temp.err(format('select app.set_order_deposit(%L, %L, %L)', pg_temp.o('d'), p_amount, p_days)) $$;
grant execute on function pg_temp.dep(bigint, integer) to public;

select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
insert into os select 'd', (app.create_order_from_opportunity(pg_temp.oid('0900007001'),
    jsonb_build_array(pg_temp.line(pg_temp.ps('0900007001', 1), 'LC-TOAN-K09', 'OFF', 10)), pg_temp.term('COC_VA_CHIA_DOT')) ->> 'id')::uuid;
select is(pg_temp.sched(), '1:0:1000000,2:30:1200000', 'Chưa nhập riêng: lịch theo điều khoản như trước');
select is(pg_temp.pair(), '-/-', 'Đơn mới không có số riêng');

select is(pg_temp.dep(999999, null), 'HMT_COC_DUOI_TOI_THIEU', 'Cọc dưới mức tối thiểu bị chặn');
select is(pg_temp.dep(2200000, null), 'HMT_COC_VUOT_DON', 'Cọc bằng tổng đơn bị chặn');
select is(pg_temp.dep(null, 31), 'HMT_HAN_CON_LAI_SAI', 'Hạn dài hơn điều khoản bị chặn');
select ok(pg_temp.dep(null, -1) is not null, 'Hạn âm bị chặn');
select is(pg_temp.sched(), '1:0:1000000,2:30:1200000', 'Bị chặn thì lịch không đổi');

select is(pg_temp.dep(1500000, 15), null, 'Cọc 1.500.000, hạn 15 ngày: được');
select is(pg_temp.sched(), '1:0:1500000,2:15:700000', 'Lịch tính theo hai số riêng, tổng không đổi');
select is(pg_temp.pair(), '1500000/15', 'Đơn lưu hai số');
select is(pg_temp.dep(null, 0), null, 'Chỉ nhập hạn: cọc theo điều khoản');
select is(pg_temp.sched(), '1:0:1000000,2:0:1200000', 'Hạn 0 ngày, cọc theo điều khoản');
select is(pg_temp.dep(1500000, null), null, 'Chỉ nhập cọc: hạn theo điều khoản');
select is(pg_temp.sched(), '1:0:1500000,2:30:700000', 'Cọc riêng, hạn theo điều khoản');

-- Sửa dòng: giữ số riêng, tính lại phần còn lại; tổng xuống dưới cọc thì chặn.
select lives_ok(format($q$select app.edit_order(%L, '[{"line_no": 1, "quantity": 12}]'::jsonb)$q$, pg_temp.o('d')), 'Tăng giờ khi đang có cọc riêng');
select is(pg_temp.sched(), '1:0:1500000,2:30:1140000', 'Cọc giữ nguyên, phần còn lại theo tổng mới');
select is(pg_temp.err(format($q$select app.edit_order(%L, '[{"line_no": 1, "quantity": 5}]'::jsonb)$q$, pg_temp.o('d'))),
  'HMT_COC_VUOT_DON', 'Tổng mới nhỏ hơn cọc riêng thì không lưu');
select is(pg_temp.sched(), '1:0:1500000,2:30:1140000', 'Lần sửa bị chặn không đổi gì');
select is(pg_temp.dep(null, null), null, 'Bỏ số riêng');
select is(pg_temp.sched(), '1:0:1000000,2:30:1640000', 'Trở về lịch theo điều khoản');

-- Đổi điều khoản thì bỏ số riêng; điều khoản không phải cọc thì không nhập được.
select is(pg_temp.dep(2000000, 10), null, 'Đặt lại hai số riêng');
select lives_ok(format($q$select app.edit_order(%L, null, %L)$q$, pg_temp.o('d'), pg_temp.term('CHIA_3_DOT')), 'Đổi sang điều khoản chia ba đợt');
select is(pg_temp.pair(), '-/-', 'Đổi điều khoản thì bỏ hai số riêng');
select is(pg_temp.dep(1500000, null), 'HMT_COC_DIEU_KHOAN', 'Điều khoản chia ba đợt không nhập cọc riêng');
select lives_ok(format($q$select app.edit_order(%L, null, %L)$q$, pg_temp.o('d'), pg_temp.term('COC_VA_CHIA_DOT')), 'Đổi lại điều khoản cọc');

-- Quyền và trạng thái.
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select ok(pg_temp.dep(1500000, 10) is not null, 'Người cơ sở khác không đặt được');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.dep(1500000, 10), null, 'Người lập đặt trước khi trình');
select app.submit_order(pg_temp.o('d'));
select is(pg_temp.dep(2000000, 10), 'HMT_DON_DA_KHOA', 'Đã trình thì khoá');

-- Duyệt: lịch giữ hai số, hạn tính từ ngày duyệt (cơ sở của cách tính quá hạn).
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.approve_order(pg_temp.o('d'));
select is(pg_temp.sched(), '1:0:1500000,2:10:1140000', 'Duyệt xong lịch vẫn theo số riêng');
select pg_temp.sudo($sql$create function pg_temp.due() returns text language sql stable security definer as $f$
  select string_agg((due_date - (now() at time zone 'Asia/Ho_Chi_Minh')::date)::text, ',' order by seq)
    from app.sales_order_installment where order_id = pg_temp.o('d') $f$$sql$);
select pg_temp.sudo($$grant execute on function pg_temp.due() to public$$);
select is(pg_temp.due(), '0,10', 'Hạn từng đợt = ngày duyệt + số ngày của đợt');

select * from finish();
rollback;
