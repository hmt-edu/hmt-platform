-- Phiếu nghiệp vụ Hoàn học phí (migration 353): hai cấp duyệt (quản lý cơ sở, kế toán; Admin và một người hai cấp bị chặn), kiểm dữ liệu khi thực hiện, thực hiện thẳng bằng app.apply_refund_request (không duyệt lần hai), ra phiếu chi gắn mã ticket. Dữ liệu giả (dựng nền như bài 235).
-- Dựng đơn thật (cơ hội → đơn → phiếu thu → kế toán duyệt) như 064; hai hàm cấp giờ là nội bộ nên gọi bằng quyền chủ.
-- Đảo khoản (R-TIEN-26) chưa có ở main nên chưa kiểm phần giờ giảm theo tiền đảo.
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
  select jsonb_build_object('parent_name', 'Chị Hoàn Phí', 'parent_phone', p_phone, 'student_name', 'Em Thử',
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra;
$$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm1b'), ('sales1'), ('sales5'), ('ke'), ('bm5'), ('cskh1'), ('ca2');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d235.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d235.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm1b', 'CS1'), ('sales1', 'CS1'), ('sales5', 'CS5'), ('ke', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('ca2', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm1b', 'BRANCH_MANAGER'), ('sales1', 'SALES'),
  ('sales5', 'SALES'), ('ke', 'ACCOUNTANT'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'), ('ca2', 'BRANCH_MANAGER'), ('ca2', 'ACCOUNTANT')) as v (key, role) on v.key = u.key;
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
-- (808: tránh trùng giờ giáo viên) giờ khung là tham số, lớp thứ hai dạy 20:00–21:30.
create function pg_temp.mkclass(p_key text, p_max integer, p_start text default '18:00', p_end text default '19:30') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627', 'subject_code', 'TOAN',
    'grade_code', 'K09', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', p_max, 'start_date', pg_temp.mon(), 'total_sessions', 4,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', p_start, 'end_time', p_end, 'repeat_weeks', 1,
                                                  'first_date', pg_temp.mon(), 'teacher_id', pg_temp.uid('bm1')))));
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
select pg_temp.mkclass('q', 1, '20:00', '21:30');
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
-- d1: một dòng 10 giờ vào lớp a (K09, đã duyệt). d2: hai dòng 10 giờ và 5 giờ, chưa chọn lớp. d3: một dòng vào lớp q (chỉ 1 chỗ).
select pg_temp.mkorder('d1', '0900007001', jsonb_build_array(pg_temp.line(pg_temp.ps('0900007001', 1), 'LC-TOAN-K09', 'OFF', 10)
   || jsonb_build_object('class_id', pg_temp.c('a'), 'enrol_start_date', pg_temp.mon())));
select pg_temp.mkorder('d2', '0900007002', jsonb_build_array(pg_temp.line(pg_temp.ps('0900007002', 1), 'LC-TOAN-K09', 'OFF', 10),
                                                              pg_temp.line(pg_temp.ps('0900007002', 2), 'LC-TOAN-K09', 'OFF', 5)));
select pg_temp.mkorder('d3', '0900007003', jsonb_build_array(pg_temp.line(pg_temp.ps('0900007003', 1), 'LC-TOAN-K09', 'OFF', 10)
   || jsonb_build_object('class_id', pg_temp.c('q'), 'enrol_start_date', pg_temp.mon())));

-- ---------- Số liệu: d1 thu đủ thành tiền dòng; d3 chỉ đặt cọc ----------
select pg_temp.sudo($$create function pg_temp.lt() returns bigint language sql stable security definer as 'select line_total from app.sales_order_line where order_id = pg_temp.o(''d1'')'$$);
select pg_temp.sudo($$create function pg_temp.up() returns bigint language sql stable security definer as 'select unit_price from app.sales_order_line where order_id = pg_temp.o(''d1'')'$$);
select pg_temp.sudo($$create function pg_temp.d1e() returns uuid language sql stable security definer as 'select id from app.enrollment where order_id = pg_temp.o(''d1'')'$$);
select pg_temp.sudo($$create function pg_temp.d3e() returns uuid language sql stable security definer as 'select id from app.enrollment where order_id = pg_temp.o(''d3'')'$$);
select pg_temp.sudo($$create function pg_temp.cr(p_enr uuid, p_kind text, p_hours numeric default null) returns jsonb language sql security definer as 'select app.compute_refund(p_enr, p_kind, p_hours)'$$);
select pg_temp.sudo($$grant execute on function pg_temp.lt(), pg_temp.up(), pg_temp.d1e(), pg_temp.d3e(), pg_temp.cr(uuid, text, numeric) to public$$);
select pg_temp.pay('d1', pg_temp.lt());
select pg_temp.pay('d3', 1000000);
-- Học 2 giờ ở d1 (giả lập buổi Done); d3 học 9 giờ để hết tiền.
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, session_id)
  select pg_temp.d1e(), s.branch_id, 'TRU_BUOI', -2, s.id from app.class_session s where s.class_id = pg_temp.c('a') and s.type_code = 'CHINH' order by s.session_date limit 1$$);
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, session_id)
  select pg_temp.d3e(), s.branch_id, 'TRU_BUOI', -9, s.id from app.class_session s where s.class_id = pg_temp.c('q') and s.type_code = 'CHINH' order by s.session_date limit 1$$);
select pg_temp.sudo($$create function pg_temp.hrs(p_enr uuid) returns numeric language sql stable security definer as 'select app.enrollment_hours_balance(p_enr)'$$);
select pg_temp.sudo($$create function pg_temp.est(p_enr uuid) returns text language sql stable security definer as 'select status_code from app.enrollment where id = p_enr'$$);
select pg_temp.sudo($$grant execute on function pg_temp.hrs(uuid), pg_temp.est(uuid) to public$$);
create temp table rf (key text primary key, id uuid);
grant all on rf to public;
create function pg_temp.f(p_key text) returns uuid language sql stable as $$ select id from rf where key = p_key $$;
grant execute on function pg_temp.f(text) to public;

select pg_temp.sudo($$create function pg_temp.par(p_enr uuid) returns uuid language sql stable security definer as 'select parent_id from app.enrollment where id = p_enr'$$);
select pg_temp.sudo($$create function pg_temp.ar(p_enr uuid, p_kind text, p_hours numeric, p_reason text) returns uuid language sql security definer as 'select app.apply_refund_request(p_enr, p_kind, p_hours, p_reason, null, ''PNV-TEST'')'$$);
select pg_temp.sudo($$create function pg_temp.as_(p_enr uuid, p_reason text) returns uuid language sql security definer as 'select app.apply_enrollment_stop(p_enr, p_reason, null, ''PNV-TEST'')'$$);
select pg_temp.sudo($$create function pg_temp.bal(p_enr uuid) returns bigint language sql stable security definer as 'select coalesce(sum(amount), 0)::bigint from app.customer_balance_entry where parent_id = pg_temp.par(p_enr)'$$);
select pg_temp.sudo($$grant execute on function pg_temp.est(uuid), pg_temp.hrs(uuid), pg_temp.par(uuid), pg_temp.ar(uuid, text, numeric, text), pg_temp.as_(uuid, text), pg_temp.bal(uuid) to public$$);
create temp table pv (key text primary key, id uuid);
grant all on pv to public;
create function pg_temp.v(p_key text) returns uuid language sql stable as $$ select id from pv where key = p_key $$;
grant execute on function pg_temp.v(text) to public;

-- ================= Phiếu Hoàn học phí đi hết đường ticket → phiếu chi =================
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, (values ('HOAN_PHI'), ('AFTERSALE')) v (m) where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$create function pg_temp.d1stu() returns uuid language sql stable security definer as 'select student_id from app.enrollment where id = pg_temp.d1e()'$$);
select pg_temp.sudo($$create function pg_temp.d1par() returns uuid language sql stable security definer as 'select parent_id from app.enrollment where id = pg_temp.d1e()'$$);
select pg_temp.sudo($$grant execute on function pg_temp.d1stu(), pg_temp.d1par() to public$$);
create temp table tk (j jsonb);
create temp table tt (j jsonb);
create temp table tk2 (j jsonb);
create temp table tt2 (j jsonb);
grant all on tk, tt, tk2, tt2 to public;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Hoàn học phí giả', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_02_01', 'parent_id', pg_temp.d1par(), 'student_id', pg_temp.d1stu()));
insert into tt select app.create_ticket_task((select (j ->> 'id')::uuid from tk), 'HOAN_PHI', 'Chuyển nhà',
  jsonb_build_object('enrollment_id', pg_temp.d1e(), 'kind', 'MOT_PHAN', 'hours', 3, 'reason_code', 'KHONG_HOP'));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt)), 'NHAP', 'Đúng: phiếu Hoàn học phí tạo ở Nháp');
select app.submit_ticket_task((select (j ->> 'id')::uuid from tt));

-- Cấp 1 (quản lý cơ sở): vai khác và kế toán không duyệt thay (R-HT-01); quản lý cơ sở duyệt được.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select app.approve_ticket_task((select (j ->> 'id')::uuid from tt))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: Vai không có quyền duyệt tiền không duyệt cấp quản lý cơ sở của phiếu tiền (R-HT-01)');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select is(pg_temp.err($$select app.approve_ticket_task((select (j ->> 'id')::uuid from tt))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: kế toán không duyệt thay cấp quản lý cơ sở');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt));
select is((select status_code || '/' || current_level from app.ticket_task where id = (select (j ->> 'id')::uuid from tt)), 'CHO_DUYET/2', 'Duyệt cấp 1 (quản lý cơ sở): còn chờ kế toán');
select is(pg_temp.hrs(pg_temp.d1e()), 8.00::numeric, 'Chưa hoàn gì khi phiếu chưa duyệt đủ cấp');

-- Cấp 2 (kế toán): Admin và quản lý cơ sở (đã duyệt cấp 1) không duyệt; kế toán duyệt được.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select app.approve_ticket_task((select (j ->> 'id')::uuid from tt))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: Vai không có quyền duyệt tiền không duyệt cấp kế toán (R-HT-01)');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.err($$select app.approve_ticket_task((select (j ->> 'id')::uuid from tt))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: quản lý cơ sở không duyệt cấp kế toán');
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt)), 'DA_DUYET', 'Duyệt cấp 2 (kế toán): Đã duyệt');

-- Công tắc HOAN_PHI tắt thì chặn, giữ Đã duyệt; bật lại thì thực hiện.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select pg_temp.sudo($$update app.feature_flag set enabled = false where module_code = 'HOAN_PHI' and branch_id = (select id from app.branch where code = 'CS1')$$);
select is(pg_temp.err($$select app.execute_ticket_task((select (j ->> 'id')::uuid from tt))$$), 'HMT_TINH_NANG_TAT', 'Chặn: công tắc HOAN_PHI tắt thì không thực hiện phiếu');
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt)), 'DA_DUYET', 'Nguyên tử: lỗi thì phiếu vẫn Đã duyệt, chưa hoàn gì');
select pg_temp.sudo($$update app.feature_flag set enabled = true where module_code = 'HOAN_PHI' and branch_id = (select id from app.branch where code = 'CS1')$$);
select app.execute_ticket_task((select (j ->> 'id')::uuid from tt));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt)), 'DA_THUC_HIEN', 'Thực hiện: phiếu Đã thực hiện');
select is(pg_temp.hrs(pg_temp.d1e()), 5.00::numeric, 'Sổ giờ ngược dấu đúng 3 giờ hoàn (8 → 5)');
select is((select status_code from app.refund_request where enrollment_id = pg_temp.d1e()), 'DA_DUYET', 'Yêu cầu hoàn phí ở Đã duyệt ngay, không duyệt lần hai (R-V2-24)');
select is((select ticket_ref from app.refund_request where enrollment_id = pg_temp.d1e()), (select j ->> 'code' from tk), 'Yêu cầu hoàn phí giữ mã ticket (R-CS-02)');
select is((select manager_by from app.refund_request where enrollment_id = pg_temp.d1e()), pg_temp.uid('bm1'), 'Người duyệt quản lý ghi đúng người duyệt cấp 1 (R-TIEN-01)');
select is((select accountant_by from app.refund_request where enrollment_id = pg_temp.d1e()), pg_temp.uid('ke'), 'Người duyệt kế toán ghi đúng người duyệt cấp 2, không phải người bấm Thực hiện');
select ok((select (result ->> 'payment_voucher_id') is not null from app.ticket_task where id = (select (j ->> 'id')::uuid from tt)), 'Kết quả phiếu ghi id phiếu chi');
select is((select amount from app.payment_voucher where id = (select (result ->> 'payment_voucher_id')::uuid from app.ticket_task where id = (select (j ->> 'id')::uuid from tt))),
  (pg_temp.cr(pg_temp.d1e(), 'MOT_PHAN', 3) ->> 'refund_amount')::bigint, 'Phiếu chi đúng số tiền hoàn do hàm tính');
select is((select status_code from app.ticket where id = (select (j ->> 'id')::uuid from tk)), 'DA_XU_LY', 'Ticket tự sang Đã xử lý (AS-03)');
select is(pg_temp.err($$select app.execute_ticket_task((select (j ->> 'id')::uuid from tt))$$), 'HMT_PHIEU_TRANG_THAI_SAI', 'Chặn: thực hiện lại phiếu đã thực hiện');

-- Một người không duyệt hai cấp của cùng một phiếu (người có cả hai vai); phiếu này thiếu dữ liệu để thử chặn lúc thực hiện.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk2 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Hoàn học phí giả 2', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_02_01', 'parent_id', pg_temp.d1par(), 'student_id', pg_temp.d1stu()));
-- D-23-30: phiếu thiếu dữ liệu bị chặn ngay lúc tạo (trước đây chỉ bị chặn lúc thực hiện).
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk2), 'HOAN_PHI', 'Thiếu dữ liệu', '{}'::jsonb)$$), 'HMT_PHIEU_DU_LIEU_SAI', 'D-23-30 Chặn: phiếu Hoàn học phí thiếu ghi danh bị chặn lúc tạo');
-- D-23-46 (migration 659): báo sớm khi ghi danh đã có yêu cầu hoàn phí chưa xong (ở đây yêu cầu của phiếu đã thực hiện đang Đã duyệt, chưa chi).
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk2), 'HOAN_PHI', 'Hoàn lần hai', jsonb_build_object('enrollment_id', pg_temp.d1e(), 'kind', 'MOT_PHAN', 'hours', 1, 'reason_code', 'KHONG_HOP'))$$),
  'HMT_HOAN_PHI_DANG_MO', 'D-23-46 Chặn sớm: tạo phiếu Hoàn học phí khi ghi danh còn yêu cầu hoàn chưa xong (R-TIEN-28)');
-- Yêu cầu cũ đã chi xong thì không chặn nữa (phiếu cũ đã Thực hiện không chặn).
select pg_temp.sudo($$update app.refund_request set status_code = 'DA_CHI' where enrollment_id = pg_temp.d1e()$$);
insert into tt2 select app.create_ticket_task((select (j ->> 'id')::uuid from tk2), 'HOAN_PHI', 'Hai cấp', jsonb_build_object('enrollment_id', pg_temp.d1e(), 'kind', 'MOT_PHAN', 'hours', 1, 'reason_code', 'KHONG_HOP'));
select app.submit_ticket_task((select (j ->> 'id')::uuid from tt2));
select pg_temp.claims(pg_temp.uid('ca2'), 'aal2');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt2));
select is(pg_temp.err($$select app.approve_ticket_task((select (j ->> 'id')::uuid from tt2))$$), 'HMT_PHIEU_MOT_NGUOI_HAI_CAP', 'Chặn: một người vừa là quản lý cơ sở vừa là kế toán không duyệt cả hai cấp (R-TIEN-01)');
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt2));
-- (Phiếu thiếu dữ liệu không còn tạo được nên không còn bước «thực hiện bị chặn» ở đây; luật chặn lúc tạo kiểm ở trên, D-23-30.)

-- ================= C60 (migration 429): phiếu Đổi lịch học, dời một buổi và đổi ca cố định (CS-11, R-CS-03) =================
create temp table tk4 (j jsonb);
create temp table tt4 (j jsonb);
create temp table tt5 (j jsonb);
grant all on tk4, tt4, tt5 to public;
select pg_temp.sudo($$create function pg_temp.sess1() returns uuid language sql stable security definer as
  'select s.id from app.class_session s where s.class_id = pg_temp.c(''a'') and s.status_code in (''NHAP'', ''DA_CHOT'') order by s.session_date limit 1'$$);
select pg_temp.sudo($$create function pg_temp.sdate(p_id uuid) returns date language sql stable security definer as 'select session_date from app.class_session where id = p_id'$$);
select pg_temp.sudo($$grant execute on function pg_temp.sess1(), pg_temp.sdate(uuid) to public$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk4 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Đổi lịch giả', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_05', 'parent_id', pg_temp.d1par(), 'student_id', pg_temp.d1stu()));
select ok(jsonb_array_length(app.get_task_form_options((select (j ->> 'id')::uuid from tk4)) -> 'sessions') > 0, 'C60 Đúng: tuỳ chọn biểu mẫu có buổi sắp tới của lớp học sinh');
insert into tt4 select app.create_ticket_task((select (j ->> 'id')::uuid from tk4), 'DOI_LICH', 'Trùng lịch thi',
  jsonb_build_object('action', 'DOI_BUOI', 'session_id', pg_temp.sess1(), 'date', pg_temp.mon() + 30, 'start', '17:00', 'end', '18:30'));
select app.submit_ticket_task((select (j ->> 'id')::uuid from tt4));
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt4));
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.execute_ticket_task((select (j ->> 'id')::uuid from tt4));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt4)), 'DA_THUC_HIEN', 'C60 Thực hiện: phiếu Đổi lịch (dời buổi) Đã thực hiện');
select is((select count(*)::int from app.class_session s where s.class_id = pg_temp.c('a') and s.session_date = pg_temp.mon() + 30 and s.start_time = '17:00'::time), 1, 'C60 Đúng: buổi đã dời sang ngày giờ mới');
select is((select status_code from app.ticket where id = (select (j ->> 'id')::uuid from tk4)), 'DA_XU_LY', 'C60 Ticket tự sang Đã xử lý (AS-03)');
-- Dữ liệu sai: giờ kết thúc không sau giờ bắt đầu thì chặn lúc thực hiện, phiếu giữ Đã duyệt.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk4 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Đổi lịch giả 2', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_05', 'parent_id', pg_temp.d1par(), 'student_id', pg_temp.d1stu()));
insert into tt5 select app.create_ticket_task((select (j ->> 'id')::uuid from tk4 offset 1 limit 1), 'DOI_LICH', 'Sai giờ',
  jsonb_build_object('action', 'DOI_BUOI', 'session_id', pg_temp.sess1(), 'date', pg_temp.mon() + 31, 'start', '19:00', 'end', '18:00'));
select app.submit_ticket_task((select (j ->> 'id')::uuid from tt5));
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt5));
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$select app.execute_ticket_task((select (j ->> 'id')::uuid from tt5))$$), 'HMT_BUOI_GIO_SAI', 'C60 Chặn: giờ kết thúc không sau giờ bắt đầu');
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt5)), 'DA_DUYET', 'C60 Nguyên tử: lỗi thì phiếu vẫn Đã duyệt');
-- C60 (migration 430): Xin học bù từ phiếu sinh buổi Học bù MỚI cho em của ticket, không trừ giờ (R-BUOI-03, R-BUOI-01); chặn khi cờ tắt hoặc em không trong lớp.
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'YEU_CAU_BUOI', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
create temp table tk6 (j jsonb);
create temp table tt6 (j jsonb);
grant all on tk6, tt6 to public;
select pg_temp.sudo($$create function pg_temp.hbn(p_cls uuid) returns integer language sql stable security definer as
  'select count(*)::int from app.class_session where class_id = p_cls and type_code = ''HOC_BU''' $$);
select pg_temp.sudo($$grant execute on function pg_temp.hbn(uuid) to public$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk6 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Học bù giả', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_05', 'parent_id', pg_temp.d1par(), 'student_id', pg_temp.d1stu()));
insert into tt6 select app.create_ticket_task((select (j ->> 'id')::uuid from tk6), 'DOI_LICH', 'Em ốm nghỉ buổi 4',
  jsonb_build_object('action', 'HOC_BU', 'class_id', pg_temp.c('a'), 'date', pg_temp.mon() + 40, 'start', '09:00', 'end', '10:30', 'note', 'Em ốm'));
select app.submit_ticket_task((select (j ->> 'id')::uuid from tt6));
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt6));
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select pg_temp.sudo($$update app.feature_flag set enabled = false where module_code = 'YEU_CAU_BUOI' and branch_id = (select id from app.branch where code = 'CS1')$$);
select is(pg_temp.err($$select app.execute_ticket_task((select (j ->> 'id')::uuid from tt6))$$), 'HMT_TINH_NANG_TAT', 'C60 Chặn: công tắc YEU_CAU_BUOI tắt thì không sinh buổi học bù');
select pg_temp.sudo($$update app.feature_flag set enabled = true where module_code = 'YEU_CAU_BUOI' and branch_id = (select id from app.branch where code = 'CS1')$$);
select is(pg_temp.hbn(pg_temp.c('a')), 0, 'C60 Trước: lớp chưa có buổi Học bù');
select app.execute_ticket_task((select (j ->> 'id')::uuid from tt6));
select is(pg_temp.hbn(pg_temp.c('a')), 1, 'C60 Đúng: phiếu sinh đúng một buổi Học bù mới');
select is((select count(*)::int from app.session_request q join app.session_request_student qs on qs.request_id = q.id
            where q.kind = 'HOC_BU' and q.status_code = 'DA_DUYET' and qs.student_id = pg_temp.d1stu()), 1, 'C60 Đúng: có yêu cầu học bù Đã duyệt gắn em của ticket');
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt6)), 'DA_THUC_HIEN', 'C60 Thực hiện: phiếu Đã thực hiện');

-- ================= C60 (migration 427): phiếu Dừng học đi hết đường ticket → giữ số dư (R-GD-16, R-TIEN-33) =================
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'DUNG_HOC', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
create temp table tk3 (j jsonb);
create temp table tt3 (j jsonb);
grant all on tk3, tt3 to public;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select ok(jsonb_array_length(app.get_task_form_options((select (j ->> 'id')::uuid from tk)) -> 'stop_reasons') > 0, 'C60 Đúng: tuỳ chọn biểu mẫu có lý do dừng học');
insert into tk3 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Dừng học giả', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_06', 'parent_id', pg_temp.d1par(), 'student_id', pg_temp.d1stu()));
insert into tt3 select app.create_ticket_task((select (j ->> 'id')::uuid from tk3), 'DUNG_HOC', 'Chuyển nhà',
  jsonb_build_object('enrollment_id', pg_temp.d1e(), 'reason_code', 'CHUYEN_NOI_O', 'note', 'Gia đình chuyển nhà'));
select app.submit_ticket_task((select (j ->> 'id')::uuid from tt3));
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt3));
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt3));
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select pg_temp.sudo($$update app.feature_flag set enabled = false where module_code = 'DUNG_HOC' and branch_id = (select id from app.branch where code = 'CS1')$$);
select is(pg_temp.err($$select app.execute_ticket_task((select (j ->> 'id')::uuid from tt3))$$), 'HMT_TINH_NANG_TAT', 'C60 Chặn: công tắc DUNG_HOC tắt thì không thực hiện phiếu Dừng học');
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt3)), 'DA_DUYET', 'C60 Nguyên tử: lỗi thì phiếu vẫn Đã duyệt');
select pg_temp.sudo($$update app.feature_flag set enabled = true where module_code = 'DUNG_HOC' and branch_id = (select id from app.branch where code = 'CS1')$$);
select app.execute_ticket_task((select (j ->> 'id')::uuid from tt3));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt3)), 'DA_THUC_HIEN', 'C60 Thực hiện: phiếu Đã thực hiện');
select is(pg_temp.est(pg_temp.d1e()), 'DUNG', 'C60 Đúng: ghi danh sang Dừng');
select is(pg_temp.hrs(pg_temp.d1e()), 0.00::numeric, 'C60 Đúng: giờ còn lại về 0 (giữ thành số dư, không hoàn tiền)');
select ok(pg_temp.bal(pg_temp.d1e()) > 0, 'C60 Đúng: có số dư khách hàng sau dừng học');
select is((select ticket_ref from app.enrollment_stop where enrollment_id = pg_temp.d1e()), (select j ->> 'code' from tk3), 'C60 Yêu cầu dừng học giữ mã ticket (R-CS-02)');
select is((select status_code from app.ticket where id = (select (j ->> 'id')::uuid from tk3)), 'DA_XU_LY', 'C60 Ticket tự sang Đã xử lý (AS-03)');
select is(pg_temp.err($$select app.execute_ticket_task((select (j ->> 'id')::uuid from tt3))$$), 'HMT_PHIEU_TRANG_THAI_SAI', 'C60 Chặn: thực hiện lại phiếu đã thực hiện');

-- ================= D-23-07 (migration 618): phiếu Dừng học chọn «Xử lý tiền còn lại» và «Ngày dừng» (CS-14; R-GD-16, R-TIEN-28) =================
select pg_temp.sudo($$create function pg_temp.d3stu() returns uuid language sql stable security definer as 'select student_id from app.enrollment where id = pg_temp.d3e()'$$);
select pg_temp.sudo($$create function pg_temp.d3par() returns uuid language sql stable security definer as 'select parent_id from app.enrollment where id = pg_temp.d3e()'$$);
select pg_temp.sudo($$create function pg_temp.d3rest() returns bigint language sql stable security definer as 'select line_total - 1000000 from app.sales_order_line where order_id = pg_temp.o(''d3'')'$$);
select pg_temp.sudo($$grant execute on function pg_temp.d3stu(), pg_temp.d3par(), pg_temp.d3rest() to public$$);
select pg_temp.pay('d3', pg_temp.d3rest());
create temp table tk8 (j jsonb);
grant all on tk8 to public;
-- ================= D-23-08 (migration 621): Chuyển phí xem trước và kiểm đơn nhận (CS-10) =================
select pg_temp.sudo($$create function pg_temp.d3o() returns uuid language sql stable security definer as 'select pg_temp.o(''d3'')'$$);
select pg_temp.sudo($$grant execute on function pg_temp.d3o() to public$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk8 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Chuyển phí giả', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_02_02', 'parent_id', pg_temp.d3par(), 'student_id', pg_temp.d3stu()));
select ok((app.preview_fee_transfer(pg_temp.d3e()) ->> 'transfer_value')::bigint > 0, 'D-23-08 Đúng: xem trước có giá trị chuyển (giờ mua còn lại × giá sau chiết khấu)');
select is(app.preview_fee_transfer(pg_temp.d3e()) ->> 'order_total', null, 'D-23-08 Đúng: chưa chọn đơn nhận thì chưa có giá trị đơn, đóng thêm');
select is((app.preview_fee_transfer(pg_temp.d3e()) ->> 'hours_used')::numeric, 9::numeric, 'D-23-08 Đúng: bảng hiện giờ đã học');
select ok(jsonb_array_length(app.list_fee_transfer_orders(pg_temp.d3e())) >= 1, 'D-23-08 Đúng: danh sách đơn nhận có đơn của phụ huynh');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(pg_temp.err($$select app.list_fee_transfer_orders(pg_temp.d3e())$$), 'HMT_KHONG_CO_QUYEN', 'D-23-08 Chặn: người cơ sở khác không xem được danh sách đơn nhận (có số tiền)');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is((app.preview_fee_transfer(pg_temp.d3e(), null, pg_temp.d3o()) ->> 'extra_to_pay')::bigint,
          (app.preview_fee_transfer(pg_temp.d3e(), null, pg_temp.d3o()) ->> 'order_total')::bigint - (app.preview_fee_transfer(pg_temp.d3e()) ->> 'transfer_value')::bigint,
          'D-23-08 Đúng: đóng thêm = giá trị đơn nhận − giá trị chuyển');
select is(pg_temp.err($$select app.preview_fee_transfer(pg_temp.d3e(), pg_temp.d1par(), pg_temp.d3o())$$), 'HMT_CHUYEN_PHI_DON_SAI', 'D-23-08 Chặn: đơn nhận không của phụ huynh nhận số dư');
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true)$$);
select pg_temp.sudo($$update app.sales_order set total_amount = 1 where id = pg_temp.o('d3')$$);
select pg_temp.sudo($$select set_config('hmt.migration', '', true)$$);
select is(pg_temp.err($$select app.preview_fee_transfer(pg_temp.d3e(), null, pg_temp.d3o())$$), 'HMT_CHUYEN_PHI_AM', 'D-23-08 Chặn: giá trị chuyển lớn hơn giá trị đơn nhận');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(pg_temp.err($$select app.preview_fee_transfer(pg_temp.d3e())$$), 'HMT_KHONG_CO_QUYEN', 'D-23-08 Chặn: người cơ sở khác không xem trước chuyển phí của ghi danh này');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk8), 'CHUYEN_PHI', 'x', jsonb_build_object('enrollment_id', pg_temp.d3e(), 'reason_code', 'CHUYEN_NOI_O', 'kind_code', 'SANG_SAO_HOA'))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-08 Chặn: kiểu chuyển ngoài ba kiểu của canvas');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk8), 'CHUYEN_PHI', 'x', jsonb_build_object('enrollment_id', pg_temp.d3e(), 'reason_code', 'CHUYEN_NOI_O', 'kind_code', 'SANG_MON', 'order_id', pg_temp.d3o()))$$),
  'HMT_CHUYEN_PHI_AM', 'D-23-08 Chặn lúc tạo phiếu: giá trị chuyển lớn hơn giá trị đơn nhận');
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true)$$);
select pg_temp.sudo($$update app.sales_order set total_amount = 100000000 where id = pg_temp.o('d3')$$);
select pg_temp.sudo($$select set_config('hmt.migration', '', true)$$);
select lives_ok($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk8), 'CHUYEN_PHI', 'x', jsonb_build_object('enrollment_id', pg_temp.d3e(), 'reason_code', 'CHUYEN_NOI_O', 'kind_code', 'SANG_MON', 'order_id', pg_temp.d3o()))$$,
  'D-23-08 Đúng: đơn nhận đủ lớn thì tạo phiếu Chuyển phí được');

create temp table tk7 (j jsonb);
create temp table tt7 (j jsonb);
grant all on tk7, tt7 to public;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk7 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Dừng học hoàn tiền giả', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_06', 'parent_id', pg_temp.d3par(), 'student_id', pg_temp.d3stu()));
-- Chặn lúc tạo: cách xử lý tiền sai, ngày dừng quá xa, ngày dừng không đọc được.
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk7), 'DUNG_HOC', 'x', jsonb_build_object('enrollment_id', pg_temp.d3e(), 'reason_code', 'CHUYEN_NOI_O', 'money_mode', 'TANG_QUA'))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-07 Chặn: Xử lý tiền còn lại ngoài Hoàn tiền, Giữ số dư');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk7), 'DUNG_HOC', 'x', jsonb_build_object('enrollment_id', pg_temp.d3e(), 'reason_code', 'CHUYEN_NOI_O', 'stop_date', (current_date + 30)::text))$$),
  'HMT_DUNG_HOC_NGAY_SAI', 'D-23-07 Chặn: Ngày dừng sau hôm nay quá tham số stop_date_max_days_ahead (mặc định 0)');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk7), 'DUNG_HOC', 'x', jsonb_build_object('enrollment_id', pg_temp.d3e(), 'reason_code', 'CHUYEN_NOI_O', 'stop_date', '31/31/2026'))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-07 Chặn: Ngày dừng không hợp lệ');
-- Đúng: Hoàn tiền, ngày dừng hôm nay.
insert into tt7 select app.create_ticket_task((select (j ->> 'id')::uuid from tk7), 'DUNG_HOC', 'Chuyển nhà',
  jsonb_build_object('enrollment_id', pg_temp.d3e(), 'reason_code', 'CHUYEN_NOI_O', 'money_mode', 'HOAN_TIEN', 'stop_date', current_date::text));
select app.submit_ticket_task((select (j ->> 'id')::uuid from tt7));
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt7));
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt7));
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'HOAN_PHI', id, true from app.branch where code = 'CS1' on conflict (module_code, branch_id) do update set enabled = true$$);
select app.execute_ticket_task((select (j ->> 'id')::uuid from tt7));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt7)), 'DA_THUC_HIEN', 'D-23-07 Thực hiện: phiếu Dừng học hoàn tiền Đã thực hiện');
select is((select result ->> 'money_mode' from app.ticket_task where id = (select (j ->> 'id')::uuid from tt7)), 'HOAN_TIEN', 'D-23-07 Đúng: kết quả phiếu ghi cách xử lý tiền');
select ok((select (result ->> 'payment_voucher_id') is not null from app.ticket_task where id = (select (j ->> 'id')::uuid from tt7)), 'D-23-07 Đúng: Hoàn tiền sinh phiếu chi (R-TIEN-28, R-TIEN-34)');
select is((select kind_code from app.refund_request where enrollment_id = pg_temp.d3e()), 'TOAN_BO', 'D-23-07 Đúng: Hoàn tiền là hoàn toàn bộ (R-TIEN-28)');
select is((select manager_by from app.refund_request where enrollment_id = pg_temp.d3e()), pg_temp.uid('bm1'), 'D-23-07 Người duyệt cấp 1 ghi đúng (R-TIEN-01)');
select is(pg_temp.bal(pg_temp.d3e()), 0::bigint, 'D-23-07 Đúng: hoàn tiền thì KHÔNG giữ số dư');

-- D-23-26: xem trước tiền của phiếu Dừng học (migration 632). Phiếu tt7 là Hoàn tiền; số liệu tính lại từ dữ liệu hiện tại nên chỉ kiểm cấu trúc, quyền và nhánh chặn.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is((select app.preview_stop_task_money((select (j ->> 'id')::uuid from tt7)) ->> 'money_mode'), 'HOAN_TIEN', 'D-23-26 Đúng: xem trước ghi cách xử lý tiền phiếu đã chọn');
select ok((select (app.preview_stop_task_money((select (j ->> 'id')::uuid from tt7)) -> 'balance_amount') is not null), 'D-23-26 Đúng: xem trước có số dư giữ lại (R-TIEN-33)');
-- D-23-45 (migration 658): bảng xem trước có đủ dòng để cộng khớp (đã đóng − giờ đã học − đã hoàn trước = còn lại).
select is((select app.preview_stop_task_money((select (j ->> 'id')::uuid from tt7)) ->> 'refund_kind'), 'TOAN_BO', 'D-23-45 Đúng: xem trước ghi loại hoàn (Dừng học hoàn tiền là hoàn toàn bộ)');
select ok((select app.preview_stop_task_money((select (j ->> 'id')::uuid from tt7)) ? 'used_amount' and app.preview_stop_task_money((select (j ->> 'id')::uuid from tt7)) ? 'prior_refund_amount'), 'D-23-45 Đúng: xem trước có dòng giờ đã học trừ và đã hoàn trước');
select ok((select (j ->> 'used_amount') is null or (j ->> 'paid_amount')::bigint - (j ->> 'used_amount')::bigint - (j ->> 'prior_refund_amount')::bigint = (j ->> 'base_amount')::bigint from (select app.preview_stop_task_money((select (j ->> 'id')::uuid from tt7)) as j) q), 'D-23-45 Đúng: các dòng xem trước cộng ra Còn lại');
select ok((select (app.preview_stop_task_money((select (j ->> 'id')::uuid from tt7)) ->> 'refund_amount') is not null
            or (app.preview_stop_task_money((select (j ->> 'id')::uuid from tt7)) ->> 'refund_error') is not null), 'D-23-26 Đúng: có số hoàn hoặc mã lỗi vì sao không tính được (R-TIEN-28)');
select is(pg_temp.err($$select app.preview_stop_task_money(gen_random_uuid())$$), 'HMT_KHONG_TIM_THAY', 'D-23-26 Chặn: phiếu không tồn tại');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select isnt(pg_temp.err($$select app.preview_stop_task_money((select (j ->> 'id')::uuid from tt7))$$), null, 'D-23-26 Chặn: người ngoài cơ sở của phiếu không xem được tiền');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
-- D-23-30 (migration 636): phiếu Hoàn học phí, Dừng học, Chuyển phí kiểm phạm vi dữ liệu (chặn em khác, cơ sở khác, phụ huynh nhận ngoài cơ sở, sửa payload sau khi tạo).
select pg_temp.sudo($$update app.enrollment set status_code = 'DANG_HOC' where id = pg_temp.d1e()$$); -- dữ liệu thử: ghi danh còn hiệu lực (các bài trên đã đóng hai ghi danh)
select pg_temp.sudo($$create function pg_temp.act_enr() returns uuid language sql stable security definer as
  'select e.id from app.enrollment e where e.id = pg_temp.d1e()'$$);
select pg_temp.sudo($$create function pg_temp.act_stu() returns uuid language sql stable security definer as 'select student_id from app.enrollment where id = pg_temp.act_enr()'$$);
select pg_temp.sudo($$create function pg_temp.act_par() returns uuid language sql stable security definer as 'select parent_id from app.enrollment where id = pg_temp.act_enr()'$$);
select pg_temp.sudo($$grant execute on function pg_temp.act_enr(), pg_temp.act_stu(), pg_temp.act_par() to public$$);
select pg_temp.sudo($$create function pg_temp.other_enr() returns uuid language sql stable security definer as
  'select e.id from app.enrollment e where e.student_id <> pg_temp.act_stu() order by e.created_at limit 1'$$);
select pg_temp.sudo($$create function pg_temp.other_branch_enr() returns uuid language sql stable security definer as
  'select e.id from app.enrollment e where e.branch_id <> (select id from app.branch where code = ''CS1'') order by e.created_at limit 1'$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id)
  select 'PH-D2330', 'Phụ huynh cơ sở khác giả', '0900000230', id from app.branch where code <> 'CS1' and not is_office order by code limit 1$$);
select pg_temp.sudo($$create function pg_temp.other_branch_parent() returns uuid language sql stable security definer as
  'select id from app.parent where code = ''PH-D2330'''$$);
select pg_temp.sudo($$grant execute on function pg_temp.other_enr(), pg_temp.other_branch_enr(), pg_temp.other_branch_parent() to public$$);
create temp table tk9 (j jsonb);
create temp table tk10 (j jsonb);
create temp table tk11 (j jsonb);
grant all on tk9, tk10, tk11 to public;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk9 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Phạm vi phiếu giả', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_06', 'parent_id', pg_temp.act_par(), 'student_id', pg_temp.act_stu()));
insert into tk10 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Phạm vi phiếu giả', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_02_01', 'parent_id', pg_temp.act_par(), 'student_id', pg_temp.act_stu()));
insert into tk11 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Phạm vi phiếu giả', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_02_02', 'parent_id', pg_temp.act_par(), 'student_id', pg_temp.act_stu()));
select ok(pg_temp.other_enr() is not null, 'D-23-30 Dữ liệu thử: có ghi danh của em khác');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk9), 'DUNG_HOC', 'x', jsonb_build_object('enrollment_id', pg_temp.other_enr(), 'reason_code', 'CHUYEN_NOI_O'))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-30 Chặn: phiếu Dừng học với ghi danh của em khác');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk9), 'DUNG_HOC', 'x', jsonb_build_object('enrollment_id', pg_temp.other_branch_enr(), 'reason_code', 'CHUYEN_NOI_O'))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-30 Chặn: phiếu Dừng học với ghi danh cơ sở khác');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk9), 'DUNG_HOC', 'x', jsonb_build_object('reason_code', 'CHUYEN_NOI_O'))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-30 Chặn: phiếu Dừng học thiếu ghi danh');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk10), 'HOAN_PHI', 'x', jsonb_build_object('enrollment_id', pg_temp.other_enr(), 'kind', 'TOAN_BO', 'reason_code', 'CHUYEN_NOI_O'))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-30 Chặn: phiếu Hoàn học phí với ghi danh của em khác');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk10), 'HOAN_PHI', 'x', jsonb_build_object('enrollment_id', pg_temp.other_branch_enr(), 'kind', 'TOAN_BO', 'reason_code', 'CHUYEN_NOI_O'))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-30 Chặn: phiếu Hoàn học phí với ghi danh cơ sở khác');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk10), 'HOAN_PHI', 'x', jsonb_build_object('enrollment_id', pg_temp.act_enr(), 'kind', 'TANG_QUA', 'reason_code', 'CHUYEN_NOI_O'))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-30 Chặn: phiếu Hoàn học phí loại hoàn sai');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk11), 'CHUYEN_PHI', 'x', jsonb_build_object('enrollment_id', pg_temp.act_enr(), 'reason_code', 'CHUYEN_NOI_O', 'to_parent_id', pg_temp.other_branch_parent()))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-30 Chặn: phiếu Chuyển phí với phụ huynh nhận ở cơ sở khác');
-- Đúng: ghi danh của đúng em, cùng cơ sở thì tạo được; payload không sửa được sau đó (kể cả quyền chủ bảng).
create temp table tt9 (j jsonb);
grant all on tt9 to public;
insert into tt9 select app.create_ticket_task((select (j ->> 'id')::uuid from tk9), 'DUNG_HOC', 'Chuyển nhà', jsonb_build_object('enrollment_id', pg_temp.act_enr(), 'reason_code', 'CHUYEN_NOI_O'));
select ok((select (j ->> 'id') is not null from tt9), 'D-23-30 Đúng: ghi danh của đúng em, cùng cơ sở thì tạo được phiếu Dừng học');
select is(pg_temp.err($q$select pg_temp.sudo($$update app.ticket_task set payload = jsonb_build_object('enrollment_id', pg_temp.other_enr(), 'reason_code', 'CHUYEN_NOI_O') where id = (select (j ->> 'id')::uuid from tt9)$$)$q$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-30 Chặn: không đổi payload phiếu sau khi tạo');

-- ================= D-23-47 (migration 659): hai nhánh còn lại của chặn sớm HMT_HOAN_PHI_DANG_MO (R-TIEN-28) =================
create temp table tk12 (j jsonb);
create temp table tk13 (j jsonb);
create temp table ta12 (j jsonb);
create temp table tb12 (j jsonb);
grant all on tk12, tk13, ta12, tb12 to public;
-- Dữ liệu thử: dọn ghi danh nền (mọi yêu cầu hoàn và phiếu cũ coi như xong), cấp thêm giờ để còn giờ hoàn.
select pg_temp.sudo($$update app.refund_request set status_code = 'DA_CHI' where enrollment_id = pg_temp.act_enr() and status_code in ('NHAP', 'CHO_QL', 'CHO_KE_TOAN', 'DA_DUYET')$$);
select pg_temp.sudo($$update app.ticket_task set status_code = 'DA_THUC_HIEN' where task_type = 'HOAN_PHI' and payload ->> 'enrollment_id' = pg_temp.act_enr()::text and status_code in ('NHAP', 'CHO_DUYET', 'DA_DUYET')$$);
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours) select e.id, e.branch_id, 'CAP_MUA', 5 from app.enrollment e where e.id = pg_temp.act_enr()$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk12 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Hoàn phí hai phiếu A', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_02_01', 'parent_id', pg_temp.act_par(), 'student_id', pg_temp.act_stu()));
insert into tk13 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Hoàn phí hai phiếu B', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_02_01', 'parent_id', pg_temp.act_par(), 'student_id', pg_temp.act_stu()));
insert into ta12 select app.create_ticket_task((select (j ->> 'id')::uuid from tk12), 'HOAN_PHI', 'Phiếu A', jsonb_build_object('enrollment_id', pg_temp.act_enr(), 'kind', 'MOT_PHAN', 'hours', 1, 'reason_code', 'KHONG_HOP'));
select ok((select (j ->> 'id') is not null from ta12), 'D-23-47 Đúng: ghi danh chưa có hoàn dở thì tạo được phiếu Hoàn học phí thứ nhất');
-- (b) Phiếu khác đang mở (Nháp) cho cùng ghi danh, không qua yêu cầu hoàn phí: tạo phiếu thứ hai bị chặn.
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk13), 'HOAN_PHI', 'Phiếu B', jsonb_build_object('enrollment_id', pg_temp.act_enr(), 'kind', 'MOT_PHAN', 'hours', 1, 'reason_code', 'KHONG_HOP'))$$),
  'HMT_HOAN_PHI_DANG_MO', 'D-23-47 Chặn sớm: tạo phiếu Hoàn học phí thứ hai khi đã có phiếu Hoàn học phí khác đang mở cho cùng ghi danh (R-TIEN-28)');
-- Phiếu A bị huỷ thì không còn chặn: tạo được phiếu B.
select pg_temp.sudo($$update app.ticket_task set status_code = 'DA_HUY', cancel_reason = 'Thử' where id = (select (j ->> 'id')::uuid from ta12)$$);
insert into tb12 select app.create_ticket_task((select (j ->> 'id')::uuid from tk13), 'HOAN_PHI', 'Phiếu B', jsonb_build_object('enrollment_id', pg_temp.act_enr(), 'kind', 'MOT_PHAN', 'hours', 1, 'reason_code', 'KHONG_HOP'));
select ok((select (j ->> 'id') is not null from tb12), 'D-23-47 Đúng: phiếu cũ đã Huỷ thì không chặn, tạo được phiếu mới');
-- (a) Gửi duyệt: phiếu A sống lại (dữ liệu thử) trong lúc B đang Nháp; gửi duyệt B phải bị chặn vì A đang mở.
select pg_temp.sudo($$update app.ticket_task set status_code = 'NHAP', cancel_reason = null where id = (select (j ->> 'id')::uuid from ta12)$$);
select is(pg_temp.err($$select app.submit_ticket_task((select (j ->> 'id')::uuid from tb12))$$),
  'HMT_HOAN_PHI_DANG_MO', 'D-23-47 Chặn sớm: gửi duyệt phiếu Hoàn học phí khi ghi danh đã có phiếu khác đang mở (R-TIEN-28)');
-- Phiếu A xong (Thực hiện) thì không chặn: gửi duyệt B được.
select pg_temp.sudo($$update app.ticket_task set status_code = 'DA_THUC_HIEN' where id = (select (j ->> 'id')::uuid from ta12)$$);
select app.submit_ticket_task((select (j ->> 'id')::uuid from tb12));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tb12)), 'CHO_DUYET', 'D-23-47 Đúng: phiếu cũ đã Thực hiện thì không chặn gửi duyệt');

-- ================= D-23-48 (migration 662): phiếu Dừng học chọn Hoàn tiền báo sớm HMT_HOAN_PHI_DANG_MO (R-TIEN-28) =================
create temp table tk14 (j jsonb);
create temp table tk15 (j jsonb);
create temp table td14 (j jsonb);
create temp table td15 (j jsonb);
grant all on tk14, tk15, td14, td15 to public;
-- Dữ liệu thử: phiếu Hoàn học phí của phần trên đã hết hiệu lực, ghi danh nền không còn hoàn dở.
select pg_temp.sudo($$update app.ticket_task set status_code = 'DA_HUY', cancel_reason = 'Thử' where task_type = 'HOAN_PHI' and payload ->> 'enrollment_id' = pg_temp.act_enr()::text and status_code in ('NHAP', 'CHO_DUYET', 'DA_DUYET')$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk14 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Dừng học hoàn tiền A', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_06', 'parent_id', pg_temp.act_par(), 'student_id', pg_temp.act_stu()));
insert into tk15 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Dừng học hoàn tiền B', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_06', 'parent_id', pg_temp.act_par(), 'student_id', pg_temp.act_stu()));
-- Ghi danh phát sinh một yêu cầu hoàn phí chưa xong (nhân bản số liệu của yêu cầu cũ, dữ liệu thử).
select pg_temp.sudo($$insert into app.refund_request (enrollment_id, student_id, branch_id, kind_code, reason_code, hours_refund, paid_amount, hours_used, unit_price_base, unit_price_net, base_amount, fee_percent, fee_amount, refund_amount, status_code)
  select enrollment_id, student_id, branch_id, kind_code, reason_code, hours_refund, paid_amount, hours_used, unit_price_base, unit_price_net, base_amount, fee_percent, fee_amount, refund_amount, 'CHO_QL'
  from app.refund_request where enrollment_id = pg_temp.act_enr() order by created_at limit 1$$);
-- Chặn lúc tạo: Dừng học chọn Hoàn tiền khi ghi danh còn yêu cầu hoàn chưa xong.
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk14), 'DUNG_HOC', 'Chuyển nhà', jsonb_build_object('enrollment_id', pg_temp.act_enr(), 'reason_code', 'CHUYEN_NOI_O', 'money_mode', 'HOAN_TIEN'))$$),
  'HMT_HOAN_PHI_DANG_MO', 'D-23-48 Chặn sớm: tạo phiếu Dừng học Hoàn tiền khi ghi danh còn yêu cầu hoàn chưa xong (R-TIEN-28)');
-- Không chặn: Dừng học giữ số dư không đụng tiền hoàn.
insert into td14 select app.create_ticket_task((select (j ->> 'id')::uuid from tk14), 'DUNG_HOC', 'Chuyển nhà', jsonb_build_object('enrollment_id', pg_temp.act_enr(), 'reason_code', 'CHUYEN_NOI_O', 'money_mode', 'GIU_SO_DU'));
select ok((select (j ->> 'id') is not null from td14), 'D-23-48 Đúng: Dừng học giữ số dư vẫn tạo được dù ghi danh còn yêu cầu hoàn chưa xong');
-- Yêu cầu hoàn đã chi xong thì không chặn: tạo Dừng học Hoàn tiền được.
select pg_temp.sudo($$update app.refund_request set status_code = 'DA_CHI' where enrollment_id = pg_temp.act_enr()$$);
insert into td15 select app.create_ticket_task((select (j ->> 'id')::uuid from tk15), 'DUNG_HOC', 'Chuyển nhà', jsonb_build_object('enrollment_id', pg_temp.act_enr(), 'reason_code', 'CHUYEN_NOI_O', 'money_mode', 'HOAN_TIEN'));
select ok((select (j ->> 'id') is not null from td15), 'D-23-48 Đúng: yêu cầu hoàn đã chi xong thì không chặn tạo Dừng học Hoàn tiền');
-- Chặn lúc gửi duyệt: trong lúc phiếu Nháp, ghi danh lại phát sinh yêu cầu hoàn chưa xong.
select pg_temp.sudo($$update app.refund_request set status_code = 'CHO_QL' where id = (select id from app.refund_request where enrollment_id = pg_temp.act_enr() order by created_at desc limit 1)$$);
select is(pg_temp.err($$select app.submit_ticket_task((select (j ->> 'id')::uuid from td15))$$),
  'HMT_HOAN_PHI_DANG_MO', 'D-23-48 Chặn sớm: gửi duyệt phiếu Dừng học Hoàn tiền khi ghi danh còn yêu cầu hoàn chưa xong (R-TIEN-28)');
-- Yêu cầu hoàn bị huỷ thì không chặn gửi duyệt.
select pg_temp.sudo($$update app.refund_request set status_code = 'HUY' where enrollment_id = pg_temp.act_enr() and status_code = 'CHO_QL'$$);
select app.submit_ticket_task((select (j ->> 'id')::uuid from td15));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from td15)), 'CHO_DUYET', 'D-23-48 Đúng: yêu cầu hoàn đã huỷ thì gửi duyệt được');
-- Phiếu Dừng học Hoàn tiền khác đang mở (td15 Chờ duyệt) cho cùng ghi danh: phiếu thứ hai ở ticket khác bị chặn lúc tạo; phiếu đầu đã Thực hiện thì không chặn.
create temp table tk16 (j jsonb);
create temp table td16 (j jsonb);
grant all on tk16, td16 to public;
insert into tk16 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Dừng học hoàn tiền C', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_06', 'parent_id', pg_temp.act_par(), 'student_id', pg_temp.act_stu()));
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk16), 'DUNG_HOC', 'Hai phiếu', jsonb_build_object('enrollment_id', pg_temp.act_enr(), 'reason_code', 'CHUYEN_NOI_O', 'money_mode', 'HOAN_TIEN'))$$),
  'HMT_HOAN_PHI_DANG_MO', 'D-23-48 Chặn sớm: tạo phiếu Dừng học Hoàn tiền thứ hai khi đã có phiếu Dừng học Hoàn tiền khác đang mở cho cùng ghi danh');
select pg_temp.sudo($$update app.ticket_task set status_code = 'DA_THUC_HIEN' where id = (select (j ->> 'id')::uuid from td15)$$);
insert into td16 select app.create_ticket_task((select (j ->> 'id')::uuid from tk16), 'DUNG_HOC', 'Hai phiếu', jsonb_build_object('enrollment_id', pg_temp.act_enr(), 'reason_code', 'CHUYEN_NOI_O', 'money_mode', 'HOAN_TIEN'));
select ok((select (j ->> 'id') is not null from td16), 'D-23-48 Đúng: phiếu cũ đã Thực hiện thì không chặn tạo phiếu Dừng học Hoàn tiền mới');

-- ================= D-23-49 (migration 663): ghi danh «Chờ xếp lớp» được hoàn phí và dừng học (R-TIEN-28, R-TIEN-31, R-GD-16) =================
-- Đơn d2 chưa chọn lớp nên hai ghi danh (dòng 1 và dòng 2) ở Chờ xếp lớp. Thu đủ tiền rồi thử từng nhánh.
select pg_temp.sudo($$create function pg_temp.d2tot() returns bigint language sql stable security definer as 'select sum(line_total) from app.sales_order_line where order_id = pg_temp.o(''d2'')'$$);
select pg_temp.sudo($$create function pg_temp.d2a() returns uuid language sql stable security definer as 'select e.id from app.enrollment e join app.sales_order_line l on l.id = e.order_line_id where l.order_id = pg_temp.o(''d2'') and l.line_no = 1'$$);
select pg_temp.sudo($$create function pg_temp.d2b() returns uuid language sql stable security definer as 'select e.id from app.enrollment e join app.sales_order_line l on l.id = e.order_line_id where l.order_id = pg_temp.o(''d2'') and l.line_no = 2'$$);
select pg_temp.sudo($$create function pg_temp.d2par() returns uuid language sql stable security definer as 'select parent_id from app.enrollment where id = pg_temp.d2a()'$$);
select pg_temp.sudo($$create function pg_temp.d2stu() returns uuid language sql stable security definer as 'select student_id from app.enrollment where id = pg_temp.d2a()'$$);
select pg_temp.sudo($$create function pg_temp.d2bal(p_enr uuid) returns bigint language sql stable security definer as 'select coalesce(sum(amount), 0) from app.customer_balance_entry where enrollment_id = p_enr'$$);
select pg_temp.sudo($$create function pg_temp.d2bpar() returns uuid language sql stable security definer as 'select parent_id from app.enrollment where id = pg_temp.d2b()'$$);
select pg_temp.sudo($$create function pg_temp.d2bstu() returns uuid language sql stable security definer as 'select student_id from app.enrollment where id = pg_temp.d2b()'$$);
select pg_temp.sudo($$grant execute on function pg_temp.d2tot(), pg_temp.d2a(), pg_temp.d2b(), pg_temp.d2par(), pg_temp.d2stu(), pg_temp.d2bpar(), pg_temp.d2bstu(), pg_temp.d2bal(uuid) to public$$);
-- Đi hết đường phiếu: gửi duyệt, quản lý cơ sở, kế toán duyệt, thực hiện.
create function pg_temp.flow49(p_task uuid) returns void language plpgsql as $$
begin
  perform pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
  perform app.submit_ticket_task(p_task);
  perform pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
  perform app.approve_ticket_task(p_task);
  perform pg_temp.claims(pg_temp.uid('ke'), 'aal2');
  perform app.approve_ticket_task(p_task);
  perform pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
  perform app.execute_ticket_task(p_task);
end $$;
grant execute on function pg_temp.flow49(uuid) to public;
select pg_temp.pay('d2', pg_temp.d2tot());
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, b.id, true from app.branch b, unnest(array['HOAN_PHI', 'DUNG_HOC']) m where b.code = 'CS1' on conflict (module_code, branch_id) do update set enabled = true$$);
select is(pg_temp.est(pg_temp.d2a()), 'CHO_XEP_LOP', 'D-23-49 Dữ liệu thử: ghi danh dòng 1 của đơn d2 đang Chờ xếp lớp');
select is(pg_temp.est(pg_temp.d2b()), 'CHO_XEP_LOP', 'D-23-49 Dữ liệu thử: ghi danh dòng 2 của đơn d2 đang Chờ xếp lớp');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
-- Hộp tạo phiếu không ẩn ghi danh Chờ xếp lớp.
create temp table tk49 (j jsonb);
create temp table tt49 (j jsonb);
create temp table tk50 (j jsonb);
create temp table tt50 (j jsonb);
create temp table tk51 (j jsonb);
create temp table tt51 (j jsonb);
grant all on tk49, tt49, tk50, tt50, tk51, tt51 to public;
insert into tk49 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Hoàn phí Chờ xếp lớp', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_02_01', 'parent_id', pg_temp.d2par(), 'student_id', pg_temp.d2stu()));
select ok(exists (select from jsonb_array_elements(app.get_task_form_options((select (j ->> 'id')::uuid from tk49)) -> 'enrollments') x where (x ->> 'id')::uuid = pg_temp.d2a()),
  'D-23-49 Đúng: hộp tạo phiếu vẫn liệt kê ghi danh Chờ xếp lớp');
-- Hoàn một phần: giờ đã học = 0 nên tiền hoàn = giờ hoàn × giá sau chiết khấu − phí xử lý (R-TIEN-31); ghi danh vẫn Chờ xếp lớp.
insert into tt49 select app.create_ticket_task((select (j ->> 'id')::uuid from tk49), 'HOAN_PHI', 'Chuyển nhà',
  jsonb_build_object('enrollment_id', pg_temp.d2a(), 'kind', 'MOT_PHAN', 'hours', 2, 'reason_code', 'KHONG_HOP'));
select ok((select (j ->> 'id') is not null from tt49), 'D-23-49 Đúng: tạo được phiếu Hoàn học phí cho ghi danh Chờ xếp lớp');
select pg_temp.flow49((select (j ->> 'id')::uuid from tt49));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt49)), 'DA_THUC_HIEN', 'D-23-49 Đúng: hoàn một phần cho ghi danh Chờ xếp lớp thực hiện được');
select is((select hours_used from app.refund_request where enrollment_id = pg_temp.d2a()), 0::numeric, 'D-23-49 Đúng: giờ đã học bằng 0');
select ok((select fee_amount > 0 and refund_amount = base_amount - fee_amount from app.refund_request where enrollment_id = pg_temp.d2a()), 'D-23-49 Đúng: tiền hoàn = tiền gốc − phí xử lý theo công thức hiện có (R-TIEN-31)');
select is((select amount from app.payment_voucher where refund_request_id = (select id from app.refund_request where enrollment_id = pg_temp.d2a())), (select refund_amount from app.refund_request where enrollment_id = pg_temp.d2a()), 'D-23-49 Đúng: phiếu chi khớp số tiền hoàn');
select is(pg_temp.hrs(pg_temp.d2a()), 10.00::numeric, 'D-23-49 Đúng: sổ giờ trừ đúng 2 giờ hoàn (12 → 10)');
select is(pg_temp.est(pg_temp.d2a()), 'CHO_XEP_LOP', 'D-23-49 Đúng: hoàn một phần thì ghi danh giữ Chờ xếp lớp');
-- Hoàn dở thì chặn như cũ (659): yêu cầu vừa tạo đang Đã duyệt, chưa chi.
insert into tk50 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Dừng học Chờ xếp lớp giữ số dư', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_06', 'parent_id', pg_temp.d2par(), 'student_id', pg_temp.d2stu()));
select pg_temp.sudo($$update app.refund_request set status_code = 'DA_CHI' where enrollment_id = pg_temp.d2a()$$);
-- Dừng học, Giữ số dư (R-GD-16): hết giờ còn lại thành số dư; ghi danh sang Dừng.
insert into tt50 select app.create_ticket_task((select (j ->> 'id')::uuid from tk50), 'DUNG_HOC', 'Chuyển nhà',
  jsonb_build_object('enrollment_id', pg_temp.d2a(), 'reason_code', 'CHUYEN_NOI_O', 'money_mode', 'GIU_SO_DU', 'stop_date', current_date::text));
select pg_temp.flow49((select (j ->> 'id')::uuid from tt50));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt50)), 'DA_THUC_HIEN', 'D-23-49 Đúng: Dừng học giữ số dư cho ghi danh Chờ xếp lớp thực hiện được');
select is(pg_temp.est(pg_temp.d2a()), 'DUNG', 'D-23-49 Đúng: ghi danh sang Dừng sau khi dừng học');
select is(pg_temp.hrs(pg_temp.d2a()), 0.00::numeric, 'D-23-49 Đúng: giờ còn lại về 0 sau dừng học');
select ok(pg_temp.d2bal(pg_temp.d2a()) > 0, 'D-23-49 Đúng: tiền còn lại thành số dư của phụ huynh (R-GD-16)');
-- Trạng thái kết thúc vẫn bị chặn: ghi danh đã Dừng không tạo được phiếu hoàn phí hay dừng học (mã khác tuỳ lớp chặn nhưng phải có lỗi).
select isnt(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk49), 'HOAN_PHI', 'x', jsonb_build_object('enrollment_id', pg_temp.d2a(), 'kind', 'MOT_PHAN', 'hours', 1, 'reason_code', 'KHONG_HOP'))$$), null,
  'D-23-49 Chặn: ghi danh đã Dừng không tạo được phiếu Hoàn học phí');
select isnt(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk50), 'DUNG_HOC', 'x', jsonb_build_object('enrollment_id', pg_temp.d2a(), 'reason_code', 'CHUYEN_NOI_O'))$$), null,
  'D-23-49 Chặn: ghi danh đã Dừng không tạo được phiếu Dừng học');
-- Dừng học, Hoàn tiền (R-TIEN-28): ghi danh dòng 2 Chờ xếp lớp, hoàn toàn bộ tiền đã đóng trừ phí xử lý, ra phiếu chi; ghi danh sang Hoàn phí.
insert into tk51 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Dừng học Chờ xếp lớp hoàn tiền', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_06', 'parent_id', pg_temp.d2bpar(), 'student_id', pg_temp.d2bstu()));
insert into tt51 select app.create_ticket_task((select (j ->> 'id')::uuid from tk51), 'DUNG_HOC', 'Chuyển nhà',
  jsonb_build_object('enrollment_id', pg_temp.d2b(), 'reason_code', 'CHUYEN_NOI_O', 'money_mode', 'HOAN_TIEN', 'stop_date', current_date::text));
select pg_temp.flow49((select (j ->> 'id')::uuid from tt51));
select is((select result ->> 'money_mode' from app.ticket_task where id = (select (j ->> 'id')::uuid from tt51)), 'HOAN_TIEN', 'D-23-49 Đúng: Dừng học hoàn tiền cho ghi danh Chờ xếp lớp thực hiện được');
select is(pg_temp.est(pg_temp.d2b()), 'HOAN_PHI', 'D-23-49 Đúng: hoàn tiền toàn bộ thì ghi danh sang Hoàn phí (luật hiện có)');
select is((select hours_used from app.refund_request where enrollment_id = pg_temp.d2b()), 0::numeric, 'D-23-49 Đúng: hoàn toàn bộ, giờ đã học bằng 0');
select ok((select refund_amount = base_amount - fee_amount and base_amount = paid_amount from app.refund_request where enrollment_id = pg_temp.d2b()), 'D-23-49 Đúng: tiền hoàn = tiền đã đóng − phí xử lý (R-TIEN-28)');
select is((select amount from app.payment_voucher where refund_request_id = (select id from app.refund_request where enrollment_id = pg_temp.d2b())), (select refund_amount from app.refund_request where enrollment_id = pg_temp.d2b()), 'D-23-49 Đúng: phiếu chi khớp số tiền hoàn');
select is(pg_temp.hrs(pg_temp.d2b()), 0.00::numeric, 'D-23-49 Đúng: sổ giờ về 0 sau hoàn toàn bộ');

-- ================= D-23-50 (migration 663 sửa): chỉ Hoàn học phí và Dừng học nhận ghi danh Chờ xếp lớp; loại khác chặn ngay lúc tạo và lúc gửi duyệt =================
create temp table tk52 (j jsonb);
create temp table tk53 (j jsonb);
create temp table tt53 (j jsonb);
grant all on tk52, tk53, tt53 to public;
select pg_temp.sudo($$update app.enrollment set status_code = 'CHO_XEP_LOP' where id = pg_temp.d2a()$$); -- dữ liệu thử: đưa ghi danh về Chờ xếp lớp
select pg_temp.sudo($$update app.enrollment set status_code = 'DANG_HOC' where id = pg_temp.d2b()$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, (values ('BAO_LUU')) v (m) where code = 'CS1' on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk52 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Bảo lưu Chờ xếp lớp', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_01', 'parent_id', pg_temp.d2par(), 'student_id', pg_temp.d2stu()));
insert into tk53 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Bảo lưu gửi duyệt', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_01_01', 'parent_id', pg_temp.d2bpar(), 'student_id', pg_temp.d2bstu()));
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk52), 'BAO_LUU', 'Gia đình bận', jsonb_build_object('enrollment_id', pg_temp.d2a(), 'months', 3, 'reason_code', 'BAN_THI'))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-50 Chặn lúc tạo: phiếu Bảo lưu không nhận ghi danh Chờ xếp lớp');
-- Gửi duyệt: phiếu Bảo lưu tạo khi ghi danh Đang học; ghi danh về Chờ xếp lớp rồi mới gửi duyệt thì bị chặn.
insert into tt53 select app.create_ticket_task((select (j ->> 'id')::uuid from tk53), 'BAO_LUU', 'Gia đình bận', jsonb_build_object('enrollment_id', pg_temp.d2b(), 'months', 3, 'reason_code', 'BAN_THI'));
select ok((select (j ->> 'id') is not null from tt53), 'D-23-50 Đúng: phiếu Bảo lưu tạo được khi ghi danh Đang học');
select pg_temp.sudo($$update app.enrollment set status_code = 'CHO_XEP_LOP' where id = pg_temp.d2b()$$);
select is(pg_temp.err($$select app.submit_ticket_task((select (j ->> 'id')::uuid from tt53))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-50 Chặn lúc gửi duyệt: phiếu Bảo lưu không nhận ghi danh Chờ xếp lớp');
-- Hộp tạo phiếu: danh sách chung vẫn có ghi danh Chờ xếp lớp kèm tình trạng để giao diện lọc theo loại phiếu.
select ok(exists (select from jsonb_array_elements(app.get_task_form_options((select (j ->> 'id')::uuid from tk52)) -> 'enrollments') x where (x ->> 'id')::uuid = pg_temp.d2a() and x ->> 'status_code' = 'CHO_XEP_LOP'),
  'D-23-50 Đúng: tuỳ chọn biểu mẫu trả tình trạng ghi danh để giao diện lọc theo loại phiếu');

-- ================= D-23-51 (migration 663): Chuyển phí nhận ghi danh Chờ xếp lớp (anh chốt 24/11 15:41; R-TIEN-28, R-GD-16, R-GD-10) =================
create temp table tk54 (j jsonb);
create temp table tt54 (j jsonb);
create temp table tk55 (j jsonb);
grant all on tk54, tt54, tk55 to public;
select pg_temp.sudo($$update app.enrollment set status_code = 'CHO_XEP_LOP' where id = pg_temp.d2a()$$); -- dữ liệu thử: ghi danh về Chờ xếp lớp, cấp lại giờ
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours) select e.id, e.branch_id, 'CAP_MUA', 5 from app.enrollment e where e.id = pg_temp.d2a()$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk54 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Chuyển phí Chờ xếp lớp', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_02_02', 'parent_id', pg_temp.d2par(), 'student_id', pg_temp.d2stu()));
-- Chặn giữ nguyên: phụ huynh nhận ở cơ sở khác vẫn bị chặn (không mở thêm đường nhận phụ huynh bất kỳ).
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk54), 'CHUYEN_PHI', 'x', jsonb_build_object('enrollment_id', pg_temp.d2a(), 'reason_code', 'DOI_LICH_BAN', 'to_parent_id', pg_temp.other_branch_parent()))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-51 Chặn: Chuyển phí Chờ xếp lớp sang phụ huynh ở cơ sở khác vẫn bị chặn');
insert into tt54 select app.create_ticket_task((select (j ->> 'id')::uuid from tk54), 'CHUYEN_PHI', 'Chuyển nhà', jsonb_build_object('enrollment_id', pg_temp.d2a(), 'reason_code', 'DOI_LICH_BAN'));
select ok((select (j ->> 'id') is not null from tt54), 'D-23-51 Đúng: tạo được phiếu Chuyển phí cho ghi danh Chờ xếp lớp');
select pg_temp.flow49((select (j ->> 'id')::uuid from tt54));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt54)), 'DA_THUC_HIEN', 'D-23-51 Đúng: Chuyển phí cho ghi danh Chờ xếp lớp thực hiện được');
select is(pg_temp.est(pg_temp.d2a()), 'DUNG', 'D-23-51 Đúng: ghi danh sang Dừng sau chuyển phí (luật hiện có)');
select is(pg_temp.hrs(pg_temp.d2a()), 0.00::numeric, 'D-23-51 Đúng: giờ còn lại về 0 sau chuyển phí');
select pg_temp.sudo($$create function pg_temp.d2fee() returns bigint language sql stable security definer as 'select coalesce(sum(amount), 0) from app.customer_balance_entry where enrollment_id = pg_temp.d2a() and entry_type = ''TU_CHUYEN_PHI'' and parent_id = pg_temp.d2par()'$$);
select pg_temp.sudo($$grant execute on function pg_temp.d2fee() to public$$);
select ok(pg_temp.d2fee() > 0, 'D-23-51 Đúng: số tiền chuyển thành số dư của phụ huynh nhận (R-GD-10)');
-- Ghi danh đã Dừng vẫn bị chặn.
insert into tk55 select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Chuyển phí đã Dừng', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_02_02', 'parent_id', pg_temp.d2par(), 'student_id', pg_temp.d2stu()));
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk55), 'CHUYEN_PHI', 'x', jsonb_build_object('enrollment_id', pg_temp.d2a(), 'reason_code', 'DOI_LICH_BAN'))$$),
  'HMT_PHIEU_DU_LIEU_SAI', 'D-23-51 Chặn: ghi danh đã Dừng không tạo được phiếu Chuyển phí');

select * from finish();
rollback;
