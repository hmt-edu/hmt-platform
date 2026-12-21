-- Migration 913 (12.5, Code A): Dashboard Tuyển sinh và Doanh số (app.report_enrollment_dashboard). Dựng cơ hội, đơn thật như bài 912. Dữ liệu giả.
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
  select jsonb_build_object('parent_name', 'Chị Báo Cáo', 'parent_phone', p_phone, 'student_name', 'Em Thử',
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra;
$$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm1b'), ('sales1'), ('sales5'), ('ke');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d913.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d913.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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
create temp table rs (key text primary key, id uuid);
grant all on rs to public;
create function pg_temp.o(p_key text) returns uuid language sql stable as $$ select id from os where key = p_key $$;
create function pg_temp.r(p_key text) returns uuid language sql stable as $$ select id from rs where key = p_key $$;
grant execute on function pg_temp.o(text), pg_temp.r(text) to public;
-- Tạo phiếu thu, nhớ theo khoá.
create function pg_temp.mkr(p_key text, p_order text, p_data jsonb) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  v := app.create_receipt(pg_temp.o(p_order), p_data);
  insert into rs values (p_key, (v ->> 'id')::uuid);
  return v;
end $$;
grant execute on function pg_temp.mkr(text, text, jsonb) to public;
select pg_temp.sudo($$create function pg_temp.rst(p_key text) returns text language sql stable security definer as 'select status_code from app.receipt where id = pg_temp.r(p_key)'$$);
select pg_temp.sudo($$create function pg_temp.rev(p_key text) returns text language sql stable security definer as
  'select string_agg(event_code, '','' order by seq) from app.receipt_event where receipt_id = pg_temp.r(p_key)'$$);
select pg_temp.sudo($$create function pg_temp.paid(p_key text) returns bigint language sql stable security definer as 'select app.order_paid_amount(pg_temp.o(p_key))'$$);
select pg_temp.sudo($$grant execute on function pg_temp.rst(text), pg_temp.rev(text), pg_temp.paid(text) to public$$);
-- ---------- Lớp, hàm hỗ trợ ----------
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.mon() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
-- p_teacher: người dạy khung giờ; lớp thứ hai cùng giờ dùng bm1b (808: tránh trùng giờ giáo viên).
create function pg_temp.mkclass(p_key text, p_max integer, p_teacher text default 'bm1') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627', 'subject_code', 'TOAN',
    'grade_code', 'K09', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', p_max, 'start_date', pg_temp.mon(), 'total_sessions', 4,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                                  'first_date', pg_temp.mon(), 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
-- Gọi hàm nội bộ bằng quyền chủ, trả JSON.
create function pg_temp.enr(p_order text) returns jsonb language plpgsql security definer as $$
begin return app.create_enrollments_for_order(pg_temp.o(p_order)); end $$;
create function pg_temp.hours(p_order text, p_kind text) returns numeric language sql stable security definer as $$
  select coalesce(sum(l.hours), 0) from app.hour_ledger l join app.enrollment e on e.id = l.enrollment_id where e.order_id = pg_temp.o(p_order) and l.entry_type = p_kind $$;
create function pg_temp.nenr(p_order text) returns integer language sql stable security definer as $$ select count(*)::int from app.enrollment where order_id = pg_temp.o(p_order) $$;
-- Một phiếu thu đi hết chuỗi duyệt: lập → gửi → quản lý → kế toán.
create function pg_temp.pay(p_order text, p_amount bigint) returns void language plpgsql as $$
declare v jsonb; v_id uuid;
begin
  perform pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
  v := app.create_receipt(pg_temp.o(p_order), jsonb_build_object('amount', p_amount, 'payment_method_code', 'TIEN_MAT'));
  v_id := (v ->> 'id')::uuid;
  perform app.submit_receipt(v_id);
  perform pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
  perform app.approve_receipt_manager(v_id);
  perform pg_temp.claims(pg_temp.uid('ke'), 'aal2');
  perform app.approve_receipt_accounting(v_id);
  perform pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
end $$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Dựng đơn ----------
set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('a', 0);
select pg_temp.mkclass('q', 1, 'bm1b');  -- (808: tránh trùng giờ giáo viên)
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.set_manager(pg_temp.uid('sales1'), pg_temp.uid('bm1'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
-- ---------- Cơ hội của sales1 (CS1), tạo hôm nay ----------
-- c1, c2, c3: lên L8 rồi có đơn (d1 Mới 1 em, d2 Mới 2 em, d3 đổi thành Tái tục). c4: rơi L3 (Đang học ở nơi khác).
-- c5: dừng ở L7 (cân nhắc học phí). c6: ở L4 (cần tư vấn thêm), đổi giai đoạn 30 ngày trước (im lặng quá hạn). c7: cơ hội mẫu (is_demo) ở L4.
select app.create_lead(pg_temp.lead_data('0900913001', '{"student_name": "Em Một", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900913002', '{"student_name": "Em Hai", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900913003', '{"student_name": "Em Bốn", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900913004', '{"student_name": "Em Năm", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900913005', '{"student_name": "Em Sáu", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900913006', '{"student_name": "Em Bảy", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900913007', '{"student_name": "Em Tám", "student_birth_year": 2012}'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1' and parent_phone like '0900913%'$$);
select app.create_opportunity(pg_temp.lid('0900913001'));
select app.create_opportunity(pg_temp.lid('0900913002'));
select app.create_opportunity(pg_temp.lid('0900913003'));
select app.create_opportunity(pg_temp.lid('0900913004'));
select app.create_opportunity(pg_temp.lid('0900913005'));
select app.create_opportunity(pg_temp.lid('0900913006'));
select app.create_opportunity(pg_temp.lid('0900913007'));
select pg_temp.sudo($$insert into app.prospect_student (opportunity_id, branch_id, position, full_name, birth_year)
  select o.id, o.branch_id, 2, 'Em Ba', 2014 from app.opportunity o where o.id = pg_temp.oid('0900913002')$$);
-- c1 đi đủ đường chuẩn L4 → L5 → L6 (học khá) → L7 → L8; c2, c3 nhảy thẳng L8.
select pg_temp.sudo($$update app.opportunity set stage_code = 'L4', substage_code = 'L4A' where id = pg_temp.oid('0900913001')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L5', substage_code = 'L5A' where id = pg_temp.oid('0900913001')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L6', substage_code = 'L6E' where id = pg_temp.oid('0900913001')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L7', substage_code = 'L7B' where id = pg_temp.oid('0900913001')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8', substage_code = 'L8A' where id in (pg_temp.oid('0900913001'), pg_temp.oid('0900913002'), pg_temp.oid('0900913003'))$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L3', substage_code = 'L3C' where id = pg_temp.oid('0900913004')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L7', substage_code = 'L7E' where id = pg_temp.oid('0900913005')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L4', substage_code = 'L4B' where id in (pg_temp.oid('0900913006'), pg_temp.oid('0900913007'))$$);
select pg_temp.sudo($$update app.opportunity set stage_changed_at = now() - interval '30 days' where id = pg_temp.oid('0900913006')$$);
select pg_temp.sudo($$update app.opportunity set is_demo = true where id = pg_temp.oid('0900913007')$$);
create function pg_temp.mkorder(p_key text, p_phone text, p_lines jsonb) returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_order_from_opportunity(pg_temp.oid(p_phone), p_lines);
  insert into os values (p_key, (v ->> 'id')::uuid);
  -- Giờ tặng 2 giờ cho dòng 1 của d2 (đơn còn Nháp nên sửa được).
  if p_key = 'd2' then
    perform pg_temp.sudo(format('update app.sales_order_line set gifted_quantity = 2 where order_id = %L and line_no = 1', (v ->> 'id')));
  end if;
  perform app.save_order((v ->> 'id')::uuid, null, pg_temp.term('COC_VA_CHIA_DOT'));
  perform app.submit_order((v ->> 'id')::uuid);
  perform pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
  perform app.approve_order((v ->> 'id')::uuid);
  perform pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
end $$;
grant execute on function pg_temp.mkorder(text, text, jsonb) to public;
select pg_temp.mkorder('d1', '0900913001', jsonb_build_array(pg_temp.line(pg_temp.ps('0900913001', 1), 'LC-TOAN-K09', 'OFF', 10)
   || jsonb_build_object('class_id', pg_temp.c('a'), 'enrol_start_date', pg_temp.mon())));
select pg_temp.mkorder('d2', '0900913002', jsonb_build_array(pg_temp.line(pg_temp.ps('0900913002', 1), 'LC-TOAN-K09', 'OFF', 10),
                                                              pg_temp.line(pg_temp.ps('0900913002', 2), 'LC-TOAN-K09', 'OFF', 5)));
select pg_temp.mkorder('d3', '0900913003', jsonb_build_array(pg_temp.line(pg_temp.ps('0900913003', 1), 'LC-TOAN-K09', 'OFF', 10)
   || jsonb_build_object('class_id', pg_temp.c('q'), 'enrol_start_date', pg_temp.mon())));
select pg_temp.pay('d1', 1000000);
-- d3 thành đơn Tái tục của một phiếu tái tục do sales1 phụ trách (phiếu dựng thẳng, tắt trigger trong lúc dựng dữ liệu giả).
select pg_temp.sudo($$alter table app.upsale_ticket disable trigger user$$);
select pg_temp.sudo($$insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, origin_code, owner_id)
  select 'TT-913-1', s.branch_id, s.id, s.parent_id, pg_temp.c('q'), 'TAY', pg_temp.uid('sales1')
    from app.student s where s.parent_id is not null order by s.created_at limit 1$$);
select pg_temp.sudo($$alter table app.upsale_ticket enable trigger user$$);
select pg_temp.sudo($$alter table app.sales_order disable trigger user$$);
select pg_temp.sudo($$update app.sales_order set opportunity_id = null, renewal_ticket_id = (select id from app.upsale_ticket where code = 'TT-913-1') where id = pg_temp.o('d3')$$);
select pg_temp.sudo($$alter table app.sales_order enable trigger user$$);
-- c5: một phiếu test Đã huỷ (lý do đầu tiên của danh mục Lý do huỷ test).
select pg_temp.sudo($$alter table app.student_test disable trigger user$$);
select pg_temp.sudo($$insert into app.student_test (code, opportunity_id, prospect_student_id, student_id, owner_id, branch_id, test_branch_id, created_branch_id, subject_code, grade_code, mode_code,
    level_code, scheduled_at, status_code, cancel_reason_code, cancelled_at)
  select 'PT-913-1', o.id, pg_temp.ps('0900913005', 1), (select id from app.student order by created_at limit 1), o.owner_id, o.branch_id, o.branch_id, o.branch_id, 'TOAN', 'K08', (select code from app.catalog_item where catalog_code = 'TEST_MODE' and is_active order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'TEST_LEVEL' and is_active order by sort_order limit 1), now(), 'CANCELLED',
         (select code from app.catalog_item where catalog_code = 'TEST_CANCEL_REASON' and is_active order by sort_order limit 1), now()
    from app.opportunity o where o.id = pg_temp.oid('0900913005')$$);
select pg_temp.sudo($$alter table app.student_test enable trigger user$$);
-- Mục tiêu tháng này của sales1: 10 học sinh mới, 5.000.000 đ doanh số mới, 2.000.000 đ tái tục.
select pg_temp.sudo($$insert into app.sales_target (target_month, branch_id, user_id, kind, value)
  select date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh'))::date, (select id from app.branch where code = 'CS1'), pg_temp.uid('sales1'), k, v
    from (values ('HS_MOI', 10), ('DS_MOI', 5000000), ('DS_TAI_TUC', 2000000)) as x(k, v)$$);

-- ---------- Hàm con, gọi bằng quyền chủ với bộ lọc người = sales1 (tách khỏi dữ liệu seed) ----------
create temp table today as select (now() at time zone 'Asia/Ho_Chi_Minh')::date as d;
grant select on today to public;
select pg_temp.sudo($$create function pg_temp.k(p_source text default null) returns jsonb language sql stable security definer as
  'select app.dash_ts_kpis((select d from today), (select d from today), null, pg_temp.uid(''sales1''), p_source)'$$);
select pg_temp.sudo($$create function pg_temp.f() returns jsonb language sql stable security definer as
  'select app.dash_ts_funnel((select d from today), (select d from today), null, pg_temp.uid(''sales1''), null)'$$);
select pg_temp.sudo($$create function pg_temp.l() returns jsonb language sql stable security definer as
  'select app.dash_ts_loss((select d from today), (select d from today), null, pg_temp.uid(''sales1''), null)'$$);
select pg_temp.sudo($$create function pg_temp.op() returns jsonb language sql stable security definer as
  'select app.dash_ts_open(null, pg_temp.uid(''sales1''), null)'$$);
select pg_temp.sudo($$create function pg_temp.lv() returns jsonb language sql stable security definer as
  'select app.dash_ts_test_levels((select d from today), (select d from today), null, pg_temp.uid(''sales1''), null)'$$);
select pg_temp.sudo($$create function pg_temp.dt(p_dim text) returns jsonb language sql stable security definer as
  'select app.dash_ts_detail((select d from today), (select d from today), null, pg_temp.uid(''sales1''), null, p_dim)'$$);
select pg_temp.sudo($$create function pg_temp.rv() returns jsonb language sql stable security definer as
  'select app.dash_ts_revenue_12m((select d from today), null, pg_temp.uid(''sales1''), null)'$$);
select pg_temp.sudo($$create function pg_temp.pc() returns jsonb language sql stable security definer as
  'select app.dash_ts_pace((select d from today), null, pg_temp.uid(''sales1''), null)'$$);
select pg_temp.sudo($$create function pg_temp.cr(p_from date, p_to date, p_cmp text) returns text language sql stable security definer as
  'select r.cmp_from || ''..'' || r.cmp_to from app.dash_ts_compare_range(p_from, p_to, p_cmp) r'$$);
select pg_temp.sudo($$grant execute on all functions in schema pg_temp to public$$);

-- Thẻ kết quả
select is((pg_temp.k() ->> 'hs_new')::int, 3, 'Học sinh mới = số dòng ghi danh của đơn Mới duyệt trong kỳ (d1 một em + d2 hai em)');
select is((pg_temp.k() ->> 'revenue_new')::bigint,
          (select sum(total_amount) from app.sales_order where id in (pg_temp.o('d1'), pg_temp.o('d2')))::bigint, 'Doanh số mới = tổng tiền đơn Mới đã duyệt');
select is((pg_temp.k() ->> 'revenue_renew')::bigint, (select total_amount from app.sales_order where id = pg_temp.o('d3')),
          'Doanh số tái tục = tổng tiền đơn Tái tục đã duyệt');
select is((pg_temp.k() ->> 'revenue')::bigint, (select sum(total_amount) from app.sales_order where id in (pg_temp.o('d1'), pg_temp.o('d2'), pg_temp.o('d3')))::bigint,
          'Tổng doanh số = Mới + Tái tục (Q-69)');
select is((pg_temp.k() ->> 'paid')::bigint, 1000000::bigint, 'Thực thu = phiếu thu kế toán đã duyệt của các đơn trong kỳ');
select is((pg_temp.k() ->> 'opp_new')::int, 6, 'Cơ hội mới = cơ hội tạo trong kỳ, bỏ cơ hội mẫu');
select is((pg_temp.k() ->> 'opp_l8')::int, 3, 'L8/L1: tử số = cơ hội tạo trong kỳ đã đạt L8');
select is((pg_temp.k() ->> 'close_days_avg')::numeric, 0::numeric, 'Số ngày chốt = ngày duyệt đơn Mới trừ ngày tạo cơ hội');
select is((pg_temp.k() ->> 'hs_target')::int, 10, 'Mục tiêu học sinh = HS_MOI của tháng (mig 911)');
select is((pg_temp.k() ->> 'revenue_target')::bigint, 7000000::bigint, 'Mục tiêu doanh số = DS_MOI + DS_TAI_TUC');
select ok(pg_temp.k('FACEBOOK_ADS') -> 'hs_target' = 'null'::jsonb, 'Lọc nguồn: mục tiêu không chia theo nguồn nên trống');
select is((pg_temp.k('FACEBOOK_ADS') ->> 'revenue_renew')::bigint, 0::bigint, 'Lọc nguồn: đơn Tái tục không có nguồn nên không tính');
select is((pg_temp.k('ZALO') ->> 'opp_new')::int, 0, 'Lọc nguồn: cơ hội nguồn khác không tính');

-- Phễu
select is(pg_temp.f(), '{"l1": 6, "l4": 5, "l5": 4, "l6": 4, "l7": 4, "l8": 3, "skipped_test": 0}'::jsonb,
          'Phễu: đạt Lk theo đường chuẩn (nhảy thẳng L8 tính đã qua L4–L7; rơi L3 từ L1 không tính L4)');
select pg_temp.sudo($$update app.opportunity set skip_reason_code = (select code from app.catalog_item where catalog_code = 'TEST_SKIP_REASON' and is_active order by sort_order limit 1)
  where id = pg_temp.oid('0900913005')$$);
select is((pg_temp.f() ->> 'skipped_test')::int, 1, 'Bỏ qua test = đạt L7 có lý do bỏ qua test');

-- Học lực khi test
select is((select (x ->> 'count')::int from jsonb_array_elements(pg_temp.lv()) x where x ->> 'code' = 'L6E'), 1,
          'Học lực khi test: nhóm con xếp loại gần nhất của cơ hội đã đạt L6 (c1 học khá)');
select is((select sum((x ->> 'count')::int)::int from jsonb_array_elements(pg_temp.lv()) x), 1, 'Học lực: cơ hội nhảy thẳng L8 không có xếp loại thì không tính');

-- Lý do mất khách
select is(pg_temp.l() -> 'no_need' -> 0 ->> 'code', 'L3C', 'Không có nhu cầu: cơ hội đang ở L3 theo nhóm con');
select is(pg_temp.l() -> 'hesitate', jsonb_build_array(jsonb_build_object('code', 'L7E', 'name', (select name from app.catalog_item where catalog_code = 'OPP_SUBSTAGE' and code = 'L7E'), 'count', 1)),
          'Do dự sau tư vấn: cơ hội dừng ở L7 nhóm cân nhắc (L7D–L7L)');
select is((pg_temp.l() -> 'test_cancel' -> 0 ->> 'count')::int, 1, 'Huỷ buổi test: đếm lượt phiếu test Đã huỷ theo lý do huỷ');
select pg_temp.sudo($$update app.opportunity set substage_code = 'L7B' where id = pg_temp.oid('0900913005')$$);
select is(jsonb_array_length(pg_temp.l() -> 'hesitate'), 0, 'Chặn: L7B (tiềm năng) không phải lý do do dự');

-- Đang mở, im lặng quá hạn
select is((select x from jsonb_array_elements(pg_temp.op() -> 'stages') x where x ->> 'stage' = 'L4') - 'name',
          '{"stage": "L4", "open": 0, "silent": 1}'::jsonb, 'Im lặng quá hạn: ở L4 quá ngưỡng opp_silent_days_l4 (bỏ cơ hội mẫu)');
select is((select x from jsonb_array_elements(pg_temp.op() -> 'stages') x where x ->> 'stage' = 'L7') - 'name',
          '{"stage": "L7", "open": 1, "silent": 0}'::jsonb, 'Đang mở bình thường: vừa đổi giai đoạn');
select is((select count(*)::int from jsonb_array_elements(pg_temp.op() -> 'stages') x where x ->> 'stage' in ('L3', 'L8')), 0,
          'Đang mở không gồm L3, L8');
select is((select (x ->> 'count')::int from jsonb_array_elements(pg_temp.op() -> 'l4_waiting') x where x ->> 'code' = 'L4B'), 1, 'L4 đang chờ theo nhóm con');
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value) select 'opp_silent_days_l4', id, '60' from app.branch where code = 'CS1'$$);
select is((select (x ->> 'silent')::int from jsonb_array_elements(pg_temp.op() -> 'stages') x where x ->> 'stage' = 'L4'), 0,
          'Ngưỡng im lặng đọc tham số theo cơ sở (ghi đè 60 ngày ở CS1)');

-- Bảng chi tiết
select is((select x - 'name' - 'key' from jsonb_array_elements(pg_temp.dt('owner')) x where x ->> 'key' = pg_temp.uid('sales1')::text),
          jsonb_build_object('l1', 6, 'l4', 5, 'l5', 4, 'l6', 4, 'l7', 4, 'l8', 3, 'hs_new', 3, 'orders_new', 2,
                             'revenue_new', (select sum(total_amount) from app.sales_order where id in (pg_temp.o('d1'), pg_temp.o('d2'))),
                             'revenue_renew', (select total_amount from app.sales_order where id = pg_temp.o('d3')),
                             'discount_new', 0, 'hs_target', 10),
          'Chi tiết theo tư vấn viên: cột cơ hội theo nhóm tạo trong kỳ, cột tiền theo đơn duyệt, có mục tiêu HS');
select ok((select bool_and(x -> 'revenue_renew' = 'null'::jsonb) from jsonb_array_elements(pg_temp.dt('campaign')) x), 'Chi tiết theo chiến dịch: không có doanh số tái tục');
select is((select x ->> 'name' from jsonb_array_elements(pg_temp.dt('branch')) x where x ->> 'key' = (select id from app.branch where code = 'CS1')::text),
          (select name from app.branch where code = 'CS1'), 'Chi tiết theo cơ sở: có tên cơ sở');
select ok((select bool_and(x -> 'hs_target' = 'null'::jsonb) from jsonb_array_elements(pg_temp.dt('source')) x), 'Mục tiêu HS chỉ ở chiều tư vấn viên');

-- 12 tháng, nhịp tháng
select is(jsonb_array_length(pg_temp.rv()), 12, 'Doanh số 12 tháng: đủ 12 tháng');
select is((pg_temp.rv() -> 11 ->> 'renew')::bigint, (select total_amount from app.sales_order where id = pg_temp.o('d3')), 'Doanh số 12 tháng: tháng cuối là tháng hiện tại');
select is((pg_temp.rv() -> 11 ->> 'target')::bigint, 7000000::bigint, 'Doanh số 12 tháng: mục tiêu theo tháng');
select is((pg_temp.pc() -> 'current' ->> -1)::int, 3, 'Nhịp tháng: lũy kế học sinh mới tới hôm nay');
select is(jsonb_array_length(pg_temp.pc() -> 'current'), (select extract(day from d)::int from today), 'Nhịp tháng: một số mỗi ngày từ ngày 1 tới hôm nay');

-- Kỳ so sánh
select is(pg_temp.cr('2026-12-01', '2026-12-21', 'prev'), '2026-11-01..2026-11-21', 'Kỳ trước: tháng đang chạy so với tháng trước cùng số ngày');
select is(pg_temp.cr('2026-03-01', '2026-03-31', 'prev'), '2026-02-01..2026-02-28', 'Kỳ trước: không quá ngày cuối tháng trước');
select is(pg_temp.cr('2026-12-10', '2026-12-19', 'prev'), '2026-11-30..2026-12-09', 'Kỳ trước: khoảng tuỳ chọn lùi đúng số ngày');
select is(pg_temp.cr('2026-10-01', '2026-12-31', 'yoy'), '2025-10-01..2025-12-31', 'Cùng kỳ năm trước: lùi một năm');

-- ---------- Hàm chính: quyền và lỗi ----------
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is((app.report_enrollment_dashboard((select d from today), (select d from today)) -> 'kpis' -> 'current' ->> 'opp_new')::int, 6,
          'Quyền Tuyển sinh: chỉ thấy cơ hội mình phụ trách');
select ok(app.report_enrollment_dashboard((select d from today), (select d from today)) ?& array['period', 'kpis', 'pace', 'revenue_12m', 'funnel', 'test_levels', 'loss',
          'open_stages', 'l4_waiting', 'detail'], 'Kết quả đủ các khối của khung v2');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is((app.report_enrollment_dashboard((select d from today), (select d from today)) -> 'detail' -> 'owner' @> jsonb_build_array(jsonb_build_object('key', pg_temp.uid('sales1')::text))), false,
          'Chặn: Tuyển sinh không thấy dòng của người khác');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select ok((select (x ->> 'l1')::int >= 6 from jsonb_array_elements(app.report_enrollment_dashboard((select d from today), (select d from today)) -> 'detail' -> 'owner') x
            where x ->> 'key' = pg_temp.uid('sales1')::text), 'Quyền Trưởng cơ sở: thấy cơ hội của cơ sở mình');
select is(pg_temp.err(format('select app.report_enrollment_dashboard(%L, %L, %L)', (select d from today), (select d from today), (select id from app.branch where code = 'CS5'))),
          'HMT_KHONG_CO_QUYEN', 'Chặn: Trưởng cơ sở chọn cơ sở khác');
-- Thành viên cơ sở (mig 861): bm1 được thêm vào CS5 thì xem được CS5; cơ sở ngoài danh sách (CS4) vẫn bị chặn.
select pg_temp.sudo($$insert into app.branch_member (user_id, branch_id) select pg_temp.uid('bm1'), id from app.branch where code = 'CS5'$$);
select is(pg_temp.err(format('select app.report_enrollment_dashboard(%L, %L, %L)', (select d from today), (select d from today), (select id from app.branch where code = 'CS5'))),
          null, 'Quyền Trưởng cơ sở: thành viên cơ sở khác (my_branch_ids) xem được cơ sở đó');
select is(pg_temp.err(format('select app.report_enrollment_dashboard(%L, %L, %L)', (select d from today), (select d from today), (select id from app.branch where code = 'CS4'))),
          'HMT_KHONG_CO_QUYEN', 'Chặn: Trưởng cơ sở chọn cơ sở ngoài danh sách cơ sở của mình');
select ok((select (x ->> 'l1')::int >= 6 from jsonb_array_elements(app.report_enrollment_dashboard((select d from today), (select d from today)) -> 'detail' -> 'owner') x
            where x ->> 'key' = pg_temp.uid('sales1')::text), 'Trưởng cơ sở để trống cơ sở: gộp mọi cơ sở của mình, vẫn có cơ sở chính');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err(format('select app.report_enrollment_dashboard(%L, %L, %L)', (select d from today), (select d from today), (select id from app.branch where code = 'CS5'))),
          null, 'Quyền Admin: chọn được mọi cơ sở');
select is(pg_temp.err('select app.report_enrollment_dashboard(''2026-12-21'', ''2026-12-01'')'), 'HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Chặn: ngày đến trước ngày từ');
select is(pg_temp.err('select app.report_enrollment_dashboard(''2026-12-01'', ''2026-12-21'', null, null, ''week'')'), 'HMT_DASHBOARD_SO_SANH_SAI', 'Chặn: kiểu so sánh lạ');
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select is(pg_temp.err('select app.report_enrollment_dashboard(''2026-12-01'', ''2026-12-21'')'), 'HMT_KHONG_CO_QUYEN', 'Chặn: vai trò không có quyền Dashboard (Kế toán)');
reset role;
select ok(not has_function_privilege('authenticated', 'app.dash_ts_cohort(date, date, uuid[], uuid, text)', 'execute')
          and not has_function_privilege('authenticated', 'app.dash_ts_kpis(date, date, uuid[], uuid, text)', 'execute'),
          'Chặn: hàm con không cấp cho người dùng (chỉ gọi qua hàm chính)');

select * from finish();
rollback;
