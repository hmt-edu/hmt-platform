-- Migration 917 (Code A): Báo cáo Khối Kinh doanh (app.report_business), phần Kết quả và Tuyển sinh, quyền hai tầng. Dựng cơ hội, đơn thật như bài 913. Dữ liệu giả.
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
-- Số cơ sở trong báo cáo KD (mig 926 bỏ cơ sở ở tham số bc_excluded_branches); hàm gốc không cấp cho người dùng nên gọi qua quyền chủ.
create function pg_temp.n_report() returns int language sql security definer as $$ select cardinality(app.bckd_report_branches()) $$;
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
insert into u (key) values ('admin'), ('bm1'), ('bm1b'), ('sales1'), ('sales1b'), ('sales5'), ('ke'), ('mk1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d917.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d917.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm1b', 'CS1'), ('sales1', 'CS1'), ('sales1b', 'CS1'), ('sales5', 'CS5'), ('ke', 'CS1'), ('mk1', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm1b', 'BRANCH_MANAGER'), ('sales1', 'SALES'), ('sales1b', 'SALES'),
  ('sales5', 'SALES'), ('ke', 'ACCOUNTANT'), ('mk1', 'MARKETER')) as v (key, role) on v.key = u.key;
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
select app.create_lead(pg_temp.lead_data('0900917001', '{"student_name": "Em Một", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900917002', '{"student_name": "Em Hai", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900917003', '{"student_name": "Em Bốn", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900917004', '{"student_name": "Em Năm", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900917005', '{"student_name": "Em Sáu", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900917006', '{"student_name": "Em Bảy", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900917007', '{"student_name": "Em Tám", "student_birth_year": 2012}'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1' and parent_phone like '0900917%'$$);
select app.create_opportunity(pg_temp.lid('0900917001'));
select app.create_opportunity(pg_temp.lid('0900917002'));
select app.create_opportunity(pg_temp.lid('0900917003'));
select app.create_opportunity(pg_temp.lid('0900917004'));
select app.create_opportunity(pg_temp.lid('0900917005'));
select app.create_opportunity(pg_temp.lid('0900917006'));
select app.create_opportunity(pg_temp.lid('0900917007'));
select pg_temp.sudo($$insert into app.prospect_student (opportunity_id, branch_id, position, full_name, birth_year)
  select o.id, o.branch_id, 2, 'Em Ba', 2014 from app.opportunity o where o.id = pg_temp.oid('0900917002')$$);
-- c1 đi đủ đường chuẩn L4 → L5 → L6 (học khá) → L7 → L8; c2, c3 nhảy thẳng L8.
select pg_temp.sudo($$update app.opportunity set stage_code = 'L4', substage_code = 'L4A' where id = pg_temp.oid('0900917001')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L5', substage_code = 'L5A' where id = pg_temp.oid('0900917001')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L6', substage_code = 'L6E' where id = pg_temp.oid('0900917001')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L7', substage_code = 'L7B' where id = pg_temp.oid('0900917001')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8', substage_code = 'L8A' where id in (pg_temp.oid('0900917001'), pg_temp.oid('0900917002'), pg_temp.oid('0900917003'))$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L3', substage_code = 'L3C' where id = pg_temp.oid('0900917004')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L7', substage_code = 'L7E' where id = pg_temp.oid('0900917005')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L4', substage_code = 'L4B' where id in (pg_temp.oid('0900917006'), pg_temp.oid('0900917007'))$$);
select pg_temp.sudo($$update app.opportunity set stage_changed_at = now() - interval '30 days' where id = pg_temp.oid('0900917006')$$);
select pg_temp.sudo($$update app.opportunity set is_demo = true where id = pg_temp.oid('0900917007')$$);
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
select pg_temp.mkorder('d1', '0900917001', jsonb_build_array(pg_temp.line(pg_temp.ps('0900917001', 1), 'LC-TOAN-K09', 'OFF', 10)
   || jsonb_build_object('class_id', pg_temp.c('a'), 'enrol_start_date', pg_temp.mon())));
select pg_temp.mkorder('d2', '0900917002', jsonb_build_array(pg_temp.line(pg_temp.ps('0900917002', 1), 'LC-TOAN-K09', 'OFF', 10),
                                                              pg_temp.line(pg_temp.ps('0900917002', 2), 'LC-TOAN-K09', 'OFF', 5)));
select pg_temp.mkorder('d3', '0900917003', jsonb_build_array(pg_temp.line(pg_temp.ps('0900917003', 1), 'LC-TOAN-K09', 'OFF', 10)
   || jsonb_build_object('class_id', pg_temp.c('q'), 'enrol_start_date', pg_temp.mon())));
select pg_temp.pay('d1', 1000000);
-- d3 thành đơn Tái tục của một phiếu tái tục do sales1 phụ trách (phiếu dựng thẳng, tắt trigger trong lúc dựng dữ liệu giả).
select pg_temp.sudo($$alter table app.upsale_ticket disable trigger user$$);
select pg_temp.sudo($$insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, origin_code, owner_id)
  select 'TT-917-1', s.branch_id, s.id, s.parent_id, pg_temp.c('q'), 'TAY', pg_temp.uid('sales1')
    from app.student s where s.parent_id is not null order by s.created_at limit 1$$);
select pg_temp.sudo($$alter table app.upsale_ticket enable trigger user$$);
select pg_temp.sudo($$alter table app.sales_order disable trigger user$$);
select pg_temp.sudo($$update app.sales_order set opportunity_id = null, renewal_ticket_id = (select id from app.upsale_ticket where code = 'TT-917-1') where id = pg_temp.o('d3')$$);
select pg_temp.sudo($$alter table app.sales_order enable trigger user$$);
-- c5: một phiếu test Đã huỷ (lý do đầu tiên của danh mục Lý do huỷ test).
select pg_temp.sudo($$alter table app.student_test disable trigger user$$);
select pg_temp.sudo($$insert into app.student_test (code, opportunity_id, prospect_student_id, student_id, owner_id, branch_id, test_branch_id, created_branch_id, subject_code, grade_code, mode_code,
    level_code, scheduled_at, status_code, cancel_reason_code, cancelled_at)
  select 'PT-917-1', o.id, pg_temp.ps('0900917005', 1), (select id from app.student order by created_at limit 1), o.owner_id, o.branch_id, o.branch_id, o.branch_id, 'TOAN', 'K08', (select code from app.catalog_item where catalog_code = 'TEST_MODE' and is_active order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'TEST_LEVEL' and is_active order by sort_order limit 1), now(), 'CANCELLED',
         (select code from app.catalog_item where catalog_code = 'TEST_CANCEL_REASON' and is_active order by sort_order limit 1), now()
    from app.opportunity o where o.id = pg_temp.oid('0900917005')$$);
select pg_temp.sudo($$alter table app.student_test enable trigger user$$);
-- Mục tiêu tháng này của sales1: 10 học sinh mới, 5.000.000 đ doanh số mới, 2.000.000 đ tái tục.
select pg_temp.sudo($$insert into app.sales_target (target_month, branch_id, user_id, kind, value)
  select date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh'))::date, (select id from app.branch where code = 'CS1'), pg_temp.uid('sales1'), k, v
    from (values ('HS_MOI', 10), ('DS_MOI', 5000000), ('DS_TAI_TUC', 2000000)) as x(k, v)$$);


-- ---------- Thêm cho 917 ----------
-- c8: lên L8, đơn d4 cho em đã có ghi danh trước (ghi danh của d1, lùi một ngày) → loại Tái tục ngoài phiếu.
select app.create_lead(pg_temp.lead_data('0900917008', '{"student_name": "Em Chín", "student_birth_year": 2012}'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1' and parent_phone = '0900917008'$$);
select app.create_opportunity(pg_temp.lid('0900917008'));
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8', substage_code = 'L8A' where id = pg_temp.oid('0900917008')$$);
select pg_temp.mkorder('d4', '0900917008', jsonb_build_array(pg_temp.line(pg_temp.ps('0900917008', 1), 'LC-TOAN-K09', 'OFF', 10)));
select pg_temp.sudo($$alter table app.enrollment disable trigger user$$);
select pg_temp.sudo($$update app.enrollment set created_at = now() - interval '1 day' where order_id = pg_temp.o('d1')$$);
select pg_temp.sudo($$alter table app.enrollment enable trigger user$$);
select pg_temp.sudo($$alter table app.sales_order_line disable trigger user$$);
select pg_temp.sudo($$update app.sales_order_line set student_id = (select student_id from app.enrollment where order_id = pg_temp.o('d1') limit 1)
  where order_id = pg_temp.o('d4')$$);
select pg_temp.sudo($$alter table app.sales_order_line enable trigger user$$);
-- c1: một phiếu test Hoàn thành hôm nay (em của d1) → 1 học sinh đã test, học lực theo nhóm con L6E.
select pg_temp.sudo($$alter table app.student_test disable trigger user$$);
select pg_temp.sudo($$insert into app.student_test (code, opportunity_id, prospect_student_id, student_id, owner_id, branch_id, test_branch_id, created_branch_id, subject_code, grade_code, mode_code,
    level_code, scheduled_at, status_code, completed_at)
  select 'PT-917-2', o.id, pg_temp.ps('0900917001', 1), (select student_id from app.enrollment where order_id = pg_temp.o('d1') limit 1), o.owner_id, o.branch_id, o.branch_id, o.branch_id, 'TOAN', 'K08',
         (select code from app.catalog_item where catalog_code = 'TEST_MODE' and is_active order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'TEST_LEVEL' and is_active order by sort_order limit 1), now(), 'COMPLETED', now()
    from app.opportunity o where o.id = pg_temp.oid('0900917001')$$);
select pg_temp.sudo($$alter table app.student_test enable trigger user$$);

create temp table today as select (now() at time zone 'Asia/Ho_Chi_Minh')::date as d;
grant select on today to public;
create function pg_temp.m0() returns date language sql stable as $$ select date_trunc('month', (select d from today))::date $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable as $$ select id from app.branch where code = p_code $$;
-- Gọi hàm chính với kỳ = tháng này tới hôm nay (theo người đang đăng nhập).
create function pg_temp.rb(p_section text, p_tier text default 'T2', p_branch text default 'CS1', p_skip boolean default false) returns jsonb language sql as $$
  select app.report_business(p_tier, p_section, pg_temp.m0(), (select d from today), case when p_branch is not null then pg_temp.cs(p_branch) end, 'prev', p_skip) $$;
create function pg_temp.mt(p_section text, p_code text, p_tier text default 'T2') returns jsonb language sql as $$
  select pg_temp.rb(p_section, p_tier) -> 'metrics' -> p_code $$;
select pg_temp.sudo($$create function pg_temp.amt(p_keys text[]) returns bigint language sql stable security definer as
  'select coalesce(sum(total_amount), 0)::bigint from app.sales_order where id in (select pg_temp.o(k) from unnest(p_keys) k)'$$);
select pg_temp.sudo($$grant execute on all functions in schema pg_temp to public$$);
grant execute on all functions in schema pg_temp to public;

-- ---------- Quyền ----------
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select ok(pg_temp.rb('KET_QUA') ? 'meta' and pg_temp.rb('KET_QUA') ? 'metrics', 'Kết quả có meta và metrics');
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'', ''T2'', ''CS5'')'), null, 'Quyền Admin: Chi tiết cơ sở chọn được mọi cơ sở');
select is((select count(*)::int from jsonb_array_elements(pg_temp.rb('KET_QUA', 'T1', null) -> 'meta' -> 'branches')),
          pg_temp.n_report(), 'Quyền Admin: Tổng quan công ty gồm mọi cơ sở trong báo cáo KD (mig 926 bỏ cơ sở ở tham số)');

select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'')'), null, 'Quyền Tuyển sinh: xem Chi tiết cơ sở của mình');
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'', ''T2'', ''CS5'')'), 'HMT_KHONG_CO_QUYEN', 'Chặn: nhân viên xem Chi tiết cơ sở khác');
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'', ''T1'', null)'), 'HMT_KHONG_CO_QUYEN', 'Chặn: nhân viên xem Tổng quan công ty');
select pg_temp.claims(pg_temp.uid('sales1b'), 'aal1');
select ok(pg_temp.mt('KET_QUA', 'M01_DOANH_SO') -> 'by_dim' -> 'staff' @> jsonb_build_array(jsonb_build_object('key', pg_temp.uid('sales1'))),
          'Q-88: nhân viên thấy số của đồng nghiệp cùng cơ sở (chiều nhân viên)');
select is((pg_temp.mt('KET_QUA', 'M02_HS_MOI') ->> 'value')::int, 3, 'Q-88: nhân viên thấy đủ số cơ sở, không chỉ phần mình phụ trách');
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'')'), 'HMT_KHONG_CO_QUYEN', 'Chặn: Kế toán không có quyền Báo cáo Kinh doanh');

select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'', ''T1'', null)'), null, 'Quyền Trưởng cơ sở: xem Tổng quan công ty');
select is((select count(*)::int from jsonb_array_elements(pg_temp.mt('KET_QUA', 'M01_DOANH_SO', 'T1') -> 'by_branch')),
          pg_temp.n_report(), 'Tổng quan công ty: mỗi cơ sở một dòng');
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'', ''T2'', ''CS5'')'), 'HMT_KHONG_CO_QUYEN', 'Chặn: Trưởng cơ sở xem Chi tiết cơ sở khác');
select pg_temp.sudo($$insert into app.branch_member (user_id, branch_id) select pg_temp.uid('bm1'), id from app.branch where code = 'CS5'$$);
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'', ''T2'', ''CS5'')'), null, 'Quyền Trưởng cơ sở: thành viên cơ sở khác (my_branch_ids) xem được cơ sở đó');
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'', ''T2'', ''CS4'')'), 'HMT_KHONG_CO_QUYEN', 'Chặn: cơ sở ngoài danh sách cơ sở của mình');

-- ---------- Lỗi đầu vào ----------
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'', ''T2'', null)'), 'HMT_BAO_CAO_THIEU_CO_SO', 'Chặn: Chi tiết cơ sở không chọn cơ sở');
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'', ''T3'')'), 'HMT_BAO_CAO_TANG_SAI', 'Chặn: loại báo cáo lạ');
select is(pg_temp.err('select pg_temp.rb(''LA'')'), 'HMT_BAO_CAO_PHAN_SAI', 'Chặn: phần báo cáo lạ');
select is(pg_temp.err('select pg_temp.rb(''TAI_TUC'')'), null, 'Phần Tái tục (mig 918) gọi được qua hàm chung');
select is(pg_temp.err(format('select app.report_business(''T2'', ''KET_QUA'', %L, %L, %L)', '2026-12-21', '2026-12-01', pg_temp.cs('CS1'))),
          'HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Chặn: ngày đến trước ngày từ');
select is(pg_temp.err(format('select app.report_business(''T2'', ''KET_QUA'', %L, %L, %L, ''week'')', '2026-12-01', '2026-12-21', pg_temp.cs('CS1'))),
          'HMT_BAO_CAO_SO_SANH_SAI', 'Chặn: kiểu so sánh lạ');

-- ---------- Kết quả (chỉ số 1–4) ----------
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((pg_temp.mt('KET_QUA', 'M01_DOANH_SO') -> 'parts' ->> 'new')::bigint, pg_temp.amt(array['d1', 'd2']), 'Doanh số Mới = đơn từ cơ hội đã duyệt trong kỳ');
select is((pg_temp.mt('KET_QUA', 'M01_DOANH_SO') -> 'parts' ->> 'renew')::bigint, pg_temp.amt(array['d3']), 'Doanh số Tái tục = đơn từ phiếu tái tục');
select is((pg_temp.mt('KET_QUA', 'M01_DOANH_SO') -> 'parts' ->> 'renew_out')::bigint, pg_temp.amt(array['d4']),
          'A6.4: đơn từ cơ hội cho em đã có ghi danh = Tái tục ngoài phiếu');
select is((pg_temp.mt('KET_QUA', 'M01_DOANH_SO') ->> 'value')::bigint, pg_temp.amt(array['d1', 'd2', 'd3', 'd4']), 'Doanh số = Mới + Tái tục + Tái tục ngoài phiếu');
select is((pg_temp.mt('KET_QUA', 'M01_DOANH_SO') -> 'parts' ->> 'paid')::bigint, 1000000::bigint, 'Đã thu: dòng phụ, phiếu thu kế toán đã duyệt');
select is((pg_temp.mt('KET_QUA', 'M02_HS_MOI') ->> 'value')::int, 3, 'HS mới = dòng ghi danh của đơn Mới (không tính Tái tục ngoài phiếu)');
select is((pg_temp.mt('KET_QUA', 'M01_DOANH_SO') ->> 'target')::bigint, 7000000::bigint, 'Mục tiêu doanh số = DS_MOI + DS_TAI_TUC của tháng');
select is((pg_temp.mt('KET_QUA', 'M02_HS_MOI') ->> 'target')::int, 10, 'Mục tiêu HS mới = HS_MOI của tháng');
-- Mig 925: Nhân viên × 3 mục tiêu (Chi tiết cơ sở).
create temp table st as
  select x from jsonb_array_elements(pg_temp.mt('KET_QUA', 'STAFF_TARGETS')) x where x ->> 'key' = pg_temp.uid('sales1')::text;
select is((select (x ->> 'hs')::int from st), 3, 'Mig 925: HS mới của nhân viên = dòng ghi danh đơn Mới nhân viên phụ trách');
select is((select (x ->> 'new')::bigint from st), pg_temp.amt(array['d1', 'd2']), 'Mig 925: DS mới của nhân viên = tổng đơn Mới');
select is((select (x ->> 'renew')::bigint from st), pg_temp.amt(array['d3', 'd4']), 'Mig 925: DS tái tục của nhân viên = Tái tục + Tái tục ngoài phiếu');
select is((select array[(x ->> 'hs_target')::bigint, (x ->> 'new_target')::bigint, (x ->> 'renew_target')::bigint] from st),
          array[10, 5000000, 2000000]::bigint[], 'Mig 925: mục tiêu nhân viên lấy từ sales_target theo user_id');
select is((select x ->> 'hs_status' from st), pg_temp.mt('KET_QUA', 'M02_HS_MOI') ->> 'status',
          -- sales1 là nhân viên duy nhất của CS1 có đơn, mục tiêu HS mới của cơ sở = của sales1 nên trạng thái phải trùng thẻ HS mới.
          'Mig 925: trạng thái HS mới của nhân viên so nhịp tháng, cùng luật thẻ HS mới');
-- Bị chặn: kỳ tháng trước không có mục tiêu, không có đơn → nhân viên không vào bảng.
select is((select count(*)::int from jsonb_array_elements(
             app.report_business('T2', 'KET_QUA', (pg_temp.m0() - interval '1 month')::date, pg_temp.m0() - 1, pg_temp.cs('CS1'))
               -> 'metrics' -> 'STAFF_TARGETS') x where x ->> 'key' = pg_temp.uid('sales1')::text), 0,
          'Mig 925 chặn: tháng không có mục tiêu, không có đơn thì nhân viên không vào bảng');
select ok(not has_function_privilege('authenticated', 'app.bckd_t2_staff_targets(date, date, uuid[])', 'execute'),
          'Mig 925 chặn: hàm nhân viên × mục tiêu không cấp cho người dùng');
select is((pg_temp.mt('KET_QUA', 'M01_DOANH_SO') ->> 'pace_target')::bigint,
          -- Mig 924 (B1): kỳ là tháng đang chạy (từ ngày 1 tới hôm nay) thì mẫu số là số ngày CẢ THÁNG, không phải số ngày của kỳ.
          round(7000000 * ((select d from today) - pg_temp.m0() + 1)::numeric
                / ((date_trunc('month', pg_temp.m0()) + interval '1 month')::date - pg_temp.m0()))::bigint,
          'Mục tiêu đến hôm nay = mục tiêu × ngày đã qua ÷ số ngày của tháng (Q-86, mig 924)');
select ok(pg_temp.mt('KET_QUA', 'M01_DOANH_SO') ->> 'status' in ('TOT', 'CHU_Y', 'XAU'), 'Có mục tiêu thì có chấm trạng thái');
select is((pg_temp.mt('KET_QUA', 'M03_DS_TREN_HS_MOI') ->> 'value')::bigint, round(pg_temp.amt(array['d1', 'd2']) / 3.0)::bigint, 'DS trên mỗi HS mới = DS Mới ÷ HS mới');
select is(pg_temp.mt('KET_QUA', 'M04_CHIET_KHAU') ->> 'value', '0.0', '% chiết khấu = Σ chiết khấu ÷ Σ giá gốc (đơn không ưu đãi: 0)');
select ok(pg_temp.mt('KET_QUA', 'M03_DS_TREN_HS_MOI') ? 'system_avg' and pg_temp.mt('KET_QUA', 'M01_DOANH_SO') -> 'by_branch' = 'null'::jsonb,
          'Chi tiết cơ sở: có system_avg, không có by_branch');
select is(jsonb_array_length(pg_temp.mt('KET_QUA', 'M01_DOANH_SO') -> 'series' -> 'months12'), 12, 'Doanh số 12 tháng: đủ 12 tháng');
select is((pg_temp.mt('KET_QUA', 'M01_DOANH_SO') -> 'series' -> 'daily' -> -1 ->> 'value')::bigint, pg_temp.amt(array['d1', 'd2', 'd3', 'd4']),
          'Doanh số luỹ kế theo ngày: ngày cuối = tổng kỳ');
select is((select (x ->> 'value')::bigint from jsonb_array_elements(pg_temp.mt('KET_QUA', 'M01_DOANH_SO') -> 'by_dim' -> 'kind') x where x ->> 'key' = 'TAI_TUC_NGOAI'),
          pg_temp.amt(array['d4']), 'Chiều loại đơn có Tái tục ngoài phiếu');
select is((select (x ->> 'value')::int from jsonb_array_elements(pg_temp.mt('KET_QUA', 'M02_HS_MOI') -> 'by_dim' -> 'source') x where x ->> 'key' = 'FACEBOOK_ADS'), 3,
          'HS mới theo nguồn');

-- Q-83 + A6.5: đơn d2 duyệt tháng trước, huỷ hôm nay → tháng trước vẫn tính, tháng này trừ cả tiền và học sinh.
select pg_temp.sudo($$alter table app.sales_order disable trigger user$$);
select pg_temp.sudo($$update app.sales_order set approved_at = (pg_temp.m0() - interval '1 month' + interval '12 hours')::timestamp at time zone 'Asia/Ho_Chi_Minh',
  status_code = 'HUY', cancelled_at = now() where id = pg_temp.o('d2')$$);
select pg_temp.sudo($$alter table app.sales_order_line disable trigger user$$);
select pg_temp.sudo($$update app.sales_order_line set is_live = false where order_id = pg_temp.o('d2')$$);
select pg_temp.sudo($$alter table app.sales_order_line enable trigger user$$);
select pg_temp.sudo($$alter table app.sales_order enable trigger user$$);
select is((pg_temp.mt('KET_QUA', 'M01_DOANH_SO') -> 'parts' ->> 'new')::bigint, pg_temp.amt(array['d1']) - pg_temp.amt(array['d2']),
          'Q-83: đơn huỷ sau duyệt trừ vào kỳ huỷ');
select is((pg_temp.mt('KET_QUA', 'M02_HS_MOI') ->> 'value')::int, -1, 'A6.5: đơn huỷ trừ cả số học sinh vào kỳ huỷ');
select is((pg_temp.mt('KET_QUA', 'M01_DOANH_SO') ->> 'cmp')::bigint, pg_temp.amt(array['d2']), 'Q-83: kỳ duyệt (tháng trước) vẫn tính đơn đã huỷ sau đó');
select is((pg_temp.mt('KET_QUA', 'M02_HS_MOI') ->> 'cmp')::int, 2, 'Kỳ so sánh: học sinh của đơn duyệt tháng trước');

-- ---------- Tuyển sinh (chỉ số 5–8) ----------
select is(pg_temp.mt('TUYEN_SINH', 'M05_SO_DAT_BUOC') -> 'value',
          '[{"step": "KHACH_MOI", "count": 7}, {"step": "CO_HOI", "count": 6}, {"step": "HEN_TEST", "count": 5}, {"step": "DA_TEST", "count": 5}, {"step": "CHOT", "count": 2}]'::jsonb,
          'Phễu 5 bước: đạt bước theo đường chuẩn; Chốt = có đơn đang Đã duyệt (đơn huỷ, đơn chuyển sang phiếu tái tục không tính); bỏ cơ hội mẫu');
select is((select x ->> 'value' from jsonb_array_elements(pg_temp.mt('TUYEN_SINH', 'M06_TI_LE_QUA_BUOC') -> 'value') x where x ->> 'step' = 'CHOT'), '40.0',
          'Tỉ lệ qua bước Chốt = Chốt ÷ Đã test');
select is((select x ->> 'status' from jsonb_array_elements(pg_temp.mt('TUYEN_SINH', 'M06_TI_LE_QUA_BUOC') -> 'value') x where x ->> 'step' = 'CHOT'), null,
          'Chặn chấm: mẫu nhỏ hơn bc_min_sample thì không chấm');
select is((pg_temp.mt('TUYEN_SINH', 'M07_HS_DA_TEST') ->> 'value')::int, 1, 'HS đã test = em có phiếu test Hoàn thành đầu tiên trong kỳ');
select is((pg_temp.mt('TUYEN_SINH', 'M07_HS_DA_TEST') -> 'by_dim' -> 'level' -> 0 ->> 'key'), 'L6E', 'HS đã test theo học lực (nhóm con L6 gần nhất)');
select is(pg_temp.mt('TUYEN_SINH', 'M07_HS_DA_TEST') -> 'close_rate' ->> 'value', '-100.0',
          'Tỉ lệ chốt sau test (trong tháng) = HS mới ÷ HS đã test (sau khi huỷ d2 trong tháng: HS mới −1, đã test 1)');
select is((pg_temp.mt('TUYEN_SINH', 'M08_CO_HOI_MAT') ->> 'value')::int, 3, 'Cơ hội mất: L3, do dự L7D–L7L, lượt phiếu test huỷ');
select is((select x -> 'by_step' from jsonb_array_elements(pg_temp.mt('TUYEN_SINH', 'M08_CO_HOI_MAT') -> 'by_dim' -> 'reason') x where x ->> 'key' = 'L7E'),
          '{"TU_VAN": 1}'::jsonb, 'Cơ hội mất: bước rơi = bước cao nhất đã đạt trước khi rơi');
select is((select x ->> 'group' from jsonb_array_elements(pg_temp.mt('TUYEN_SINH', 'M08_CO_HOI_MAT') -> 'by_dim' -> 'reason') x where x ->> 'key' = 'L3C'),
          'KHONG_NHU_CAU', 'Cơ hội mất theo từng lý do (không chia phía mình / phía khách)');
select ok(pg_temp.mt('TUYEN_SINH', 'M06_TI_LE_QUA_BUOC', 'T1') -> 'by_branch' -> 0 -> 'value' -> 0 ? 'system_avg', 'Tổng quan công ty: tỉ lệ từng cơ sở có vạch trung bình hệ thống');

-- A6.6: bỏ dữ liệu nạp; Q-85: L8D.
select pg_temp.sudo($$update app.opportunity set imported_at = now() - interval '1 hour' where id = pg_temp.oid('0900917004')$$);
select ok(pg_temp.rb('TUYEN_SINH') -> 'meta' -> 'notes' ? 'NAP_SHEET', 'Có cơ hội nạp từ Sheet thì ghi chú NAP_SHEET');
select is((pg_temp.rb('TUYEN_SINH', 'T2', 'CS1', true) -> 'metrics' -> 'M05_SO_DAT_BUOC' -> 'value' -> 0 ->> 'count')::int, 6, 'A6.6: «Bỏ dữ liệu nạp» bỏ cơ hội nạp khỏi phễu');
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8', substage_code = 'L8D', external_order_closed_on = (select d from today) where id = pg_temp.oid('0900917006')$$);
select is((pg_temp.mt('TUYEN_SINH', 'M05_SO_DAT_BUOC') ->> 'l8d_count')::int, 1, 'Q-85: L8D đếm riêng «+n chốt ngoài hệ thống»');
select is((pg_temp.mt('TUYEN_SINH', 'M05_SO_DAT_BUOC') -> 'value' -> 4 ->> 'count')::int, 2, 'Q-85: L8D không vào bước Chốt');
select is((pg_temp.mt('KET_QUA', 'M01_DOANH_SO') ->> 'l8d_count')::int, 1, 'Q-85: L8D hiện ở Doanh số, không có tiền');

-- ---------- Chấm trạng thái ----------
select pg_temp.sudo($$create function pg_temp.rs(v numeric, n integer, g numeric, b numeric, h boolean) returns text language sql stable security definer as
  'select app.bckd_rate_status(v, n, g, b, h)'$$);
select pg_temp.sudo($$create function pg_temp.sa(v numeric, a numeric, n bigint) returns text language sql stable security definer as
  'select app.bckd_status_avg(v, a, n, null, true)'$$);
select pg_temp.sudo($$create function pg_temp.sp(v numeric, t numeric) returns text language sql stable security definer as
  'select app.bckd_status_pace(v, t, null)'$$);
select pg_temp.sudo($$grant execute on all functions in schema pg_temp to public$$);
select is(pg_temp.rs(80, 30, 75, 65, true), 'TOT', 'Chấm chung: đạt ngưỡng tốt');
select is(pg_temp.rs(70, 30, 75, 65, true), 'CHU_Y', 'Chấm chung: giữa hai ngưỡng');
select is(pg_temp.rs(60, 30, 75, 65, true), 'XAU', 'Chấm chung: dưới ngưỡng xấu');
select is(pg_temp.rs(2.5, 30, 2, 3, false), 'CHU_Y', 'Chấm chung: chỉ số càng thấp càng tốt');
select is(pg_temp.rs(80, 10, 75, 65, true), null, 'Chặn chấm: mẫu dưới bc_min_sample');
select is(pg_temp.sa(55, 60, 30), 'CHU_Y', 'So trung bình hệ thống: kém 5 điểm thì chú ý (A6.3)');
select is(pg_temp.sa(56, 60, 30), 'TOT', 'So trung bình hệ thống: kém dưới 5 điểm vẫn tốt');
select is(pg_temp.sa(50, 60, 30), 'XAU', 'So trung bình hệ thống: kém 10 điểm thì xấu');
select is(pg_temp.sp(90, 100), 'CHU_Y', 'Nhịp mục tiêu: 90% là chú ý (Q-87)');
select is(pg_temp.sp(89, 100), 'XAU', 'Nhịp mục tiêu: dưới 90% là xấu');
select is(pg_temp.sp(100, 100), 'TOT', 'Nhịp mục tiêu: đủ 100% là tốt');
select is(pg_temp.sp(100, 0), null, 'Chưa có mục tiêu thì không chấm');
reset role;
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value) select 'bc_min_sample', id, '1' from app.branch where code = 'CS1'$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select ok((select x ->> 'status' from jsonb_array_elements(pg_temp.mt('TUYEN_SINH', 'M06_TI_LE_QUA_BUOC') -> 'value') x where x ->> 'step' = 'CHOT') is not null,
          'Ngưỡng đọc tham số theo cơ sở (ghi đè cỡ mẫu ở CS1)');

-- Ma trận quyền đổi qua app.save_permission_matrix, có ghi chú.
select ok(exists (select from app.permission_version where note like 'Mig 917%'), 'Quyền: đổi ma trận qua app.save_permission_matrix, có phiên bản và ghi chú');

-- Luật R-V2-09 + anh chốt 16:32 21/12: ba vai Marketing xem mọi cơ sở, cả Chi tiết cơ sở lẫn Tổng quan công ty.
select is((select string_agg(role_code || ':' || module_code || ':' || scope_code, ',' order by role_code, module_code) from app.permission
            where module_code in ('BC_KD_CO_SO', 'BC_KD_TONG_QUAN') and action_code = 'XEM' and is_active
              and role_code in ('MARKETER', 'MARKETING', 'MARKETING_MANAGER')),
          'MARKETER:BC_KD_CO_SO:TOAN_HE_THONG,MARKETER:BC_KD_TONG_QUAN:TOAN_HE_THONG,'
          || 'MARKETING:BC_KD_CO_SO:TOAN_HE_THONG,MARKETING:BC_KD_TONG_QUAN:TOAN_HE_THONG,'
          || 'MARKETING_MANAGER:BC_KD_CO_SO:TOAN_HE_THONG,MARKETING_MANAGER:BC_KD_TONG_QUAN:TOAN_HE_THONG',
          'Quyền Marketing: Chi tiết cơ sở và Tổng quan công ty phạm vi tất cả cơ sở');
select pg_temp.claims(pg_temp.uid('mk1'), 'aal1');
select is((select count(*)::int from jsonb_array_elements(pg_temp.rb('KET_QUA', 'T1', null) -> 'meta' -> 'branches')),
          pg_temp.n_report(), 'Quyền Marketing: Tổng quan công ty gồm mọi cơ sở trong báo cáo KD (mig 926)');
select is(pg_temp.err('select pg_temp.rb(''KET_QUA'', ''T2'', ''CS5'')'), null, 'Quyền Marketing: Chi tiết cơ sở chọn được cơ sở khác cơ sở chính');

select * from finish();
rollback;
