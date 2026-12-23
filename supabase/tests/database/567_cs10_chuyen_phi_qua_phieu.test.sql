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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d567.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d567.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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
-- p_start, p_end: giờ khung (808: tránh trùng giờ giáo viên, lớp thứ hai dạy giờ khác).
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


-- ================= CS-10 Chuyển phí đi hết đường ticket → phiếu → số dư (migration 567) =================
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, (values ('AFTERSALE')) v (m) where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$create function pg_temp.d1stu() returns uuid language sql stable security definer as 'select student_id from app.enrollment where id = pg_temp.d1e()'$$);
select pg_temp.sudo($$create function pg_temp.d1par() returns uuid language sql stable security definer as 'select parent_id from app.enrollment where id = pg_temp.d1e()'$$);
select pg_temp.sudo($$create function pg_temp.d3par() returns uuid language sql stable security definer as 'select parent_id from app.enrollment where id = pg_temp.d3e()'$$);
select pg_temp.sudo($$create function pg_temp.balp(p_parent uuid) returns bigint language sql stable security definer as 'select app.customer_balance(p_parent)'$$);
select pg_temp.sudo($$create function pg_temp.fee(p_enr uuid) returns bigint language sql stable security definer as 'select (app.compute_stop_balance(p_enr) ->> ''balance_amount'')::bigint'$$);
select pg_temp.sudo($$grant execute on function pg_temp.d1stu(), pg_temp.d1par(), pg_temp.d3par(), pg_temp.balp(uuid), pg_temp.fee(uuid) to public$$);
create temp table tk (j jsonb);
create temp table tt (j jsonb);
grant all on tk, tt to public;
create temp table want (n bigint);
grant all on want to public;

-- Hàm áp dụng là nội bộ: người dùng đăng nhập không gọi thẳng được.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.err($$select app.apply_fee_transfer(pg_temp.d1e(), null, 'DOI_LICH_BAN')$$), '42501', 'Chặn: apply_fee_transfer không gọi thẳng từ người dùng (chỉ qua phiếu đã duyệt)');

-- Dựng ticket Chuyển phí và phiếu CHUYEN_PHI.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk select app.create_ticket(jsonb_build_object('ticket_type', 'DN', 'branch_id', (select id from app.branch where code = 'CS1'), 'title', 'Chuyển phí giả', 'description', 'Mô tả giả',
  'channel_code', 'GOI_DIEN', 'category_code', 'DN_02_02', 'parent_id', pg_temp.d1par(), 'student_id', pg_temp.d1stu()));
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk), 'CHUYEN_PHI', 'Thiếu ghi danh', '{"reason_code": "DOI_LICH_BAN"}'::jsonb)$$), 'HMT_PHIEU_DU_LIEU_SAI', 'Chặn: phiếu Chuyển phí thiếu ghi danh');
select is(pg_temp.err($$select app.create_ticket_task((select (j ->> 'id')::uuid from tk), 'CHUYEN_PHI', 'Phụ huynh sai', jsonb_build_object('enrollment_id', pg_temp.d1e(), 'reason_code', 'DOI_LICH_BAN', 'to_parent_id', gen_random_uuid()))$$), 'HMT_PHIEU_DU_LIEU_SAI', 'Chặn: phụ huynh nhận số dư không tồn tại');
insert into tt select app.create_ticket_task((select (j ->> 'id')::uuid from tk), 'CHUYEN_PHI', 'Chuyển sang anh chị em',
  jsonb_build_object('enrollment_id', pg_temp.d1e(), 'reason_code', 'DOI_LICH_BAN', 'to_parent_id', pg_temp.d3par()));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt)), 'NHAP', 'Đúng: phiếu Chuyển phí tạo ở Nháp');
select app.submit_ticket_task((select (j ->> 'id')::uuid from tt));
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt));
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select app.approve_ticket_task((select (j ->> 'id')::uuid from tt));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt)), 'DA_DUYET', 'Phiếu Đã duyệt sau hai cấp (quản lý cơ sở, kế toán)');

-- Số kỳ vọng tính TRƯỚC khi thực hiện: giờ mua còn lại × giá sau chiết khấu chụp lúc mua (R-GD-16, R-TIEN-28).
select pg_temp.sudo($$insert into want select pg_temp.fee(pg_temp.d1e())$$);
select ok((select n from want) > 0, 'Chuẩn bị: số dư quy ra lớn hơn 0');

-- A-1205-03 (migration 791): người duyệt thấy bảng tính Chuyển phí ngay trên màn phiếu (app.preview_fee_transfer_task), tính từ dữ liệu chụp trong phiếu.
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select is(((app.preview_fee_transfer_task((select (j ->> 'id')::uuid from tt))) ->> 'transfer_value')::numeric, (select n from want)::numeric, 'Bảng tính trên phiếu: Kế toán thấy giá trị chuyển đúng giờ còn × giá sau ưu đãi');
select is((app.preview_fee_transfer_task((select (j ->> 'id')::uuid from tt))) -> 'error', 'null'::jsonb, 'Bảng tính trên phiếu: tính được thì không có lỗi');
select ok((app.preview_fee_transfer_task((select (j ->> 'id')::uuid from tt))) ? 'hours_gift_cancelled', 'Bảng tính trên phiếu: có giờ tặng bị huỷ');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(((app.preview_fee_transfer_task((select (j ->> 'id')::uuid from tt))) ->> 'transfer_value')::numeric, (select n from want)::numeric, 'Bảng tính trên phiếu: Quản lý cơ sở duyệt cũng thấy (không cần quyền Sửa ticket)');
select is(pg_temp.err($$select app.preview_fee_transfer_task(gen_random_uuid())$$), 'HMT_KHONG_TIM_THAY', 'Bảng tính trên phiếu chặn: phiếu không có');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.err($$select app.preview_fee_transfer_task((select (j ->> 'id')::uuid from tt))$$), 'HMT_KHONG_CO_QUYEN', 'Bảng tính trên phiếu chặn: quản lý cơ sở khác không xem phiếu của cơ sở này');
select is(has_function_privilege('anon', 'app.preview_fee_transfer_task(uuid)', 'execute'), false, 'Bảng tính trên phiếu chặn: người chưa đăng nhập không gọi được');
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select pg_temp.sudo($$create temp table b0 as select pg_temp.balp(pg_temp.d1par()) as owner, pg_temp.balp(pg_temp.d3par()) as target$$);
select pg_temp.sudo($$grant all on b0 to public$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.execute_ticket_task((select (j ->> 'id')::uuid from tt));
select is((select status_code from app.ticket_task where id = (select (j ->> 'id')::uuid from tt)), 'DA_THUC_HIEN', 'Thực hiện: phiếu Đã thực hiện');
select is(pg_temp.est(pg_temp.d1e()), 'DUNG', 'Ghi danh cũ sang Dừng');
select is(pg_temp.hrs(pg_temp.d1e()), 0.00::numeric, 'Sổ giờ ngược dấu: giờ còn lại về 0');
select is(pg_temp.balp(pg_temp.d3par()) - (select target from b0), (select n from want), 'Số dư của phụ huynh nhận tăng đúng giờ còn × giá sau chiết khấu');
select is(pg_temp.balp(pg_temp.d1par()), (select owner from b0), 'Phụ huynh gốc không đổi số dư khi chọn phụ huynh khác nhận');
select pg_temp.sudo($$create function pg_temp.etype(p_enr uuid) returns text language sql stable security definer as 'select entry_type from app.customer_balance_entry where enrollment_id = p_enr order by created_at desc limit 1'$$);
select pg_temp.sudo($$grant execute on function pg_temp.etype(uuid) to public$$);
select is(pg_temp.etype(pg_temp.d1e()), 'TU_CHUYEN_PHI', 'Dòng số dư loại TU_CHUYEN_PHI (không tự hoàn tiền)');
select is((select status_code from app.ticket where id = (select (j ->> 'id')::uuid from tk)), 'DA_XU_LY', 'Ticket tự sang Đã xử lý (AS-03)');
select is(pg_temp.err($$select app.execute_ticket_task((select (j ->> 'id')::uuid from tt))$$), 'HMT_PHIEU_TRANG_THAI_SAI', 'Chặn: thực hiện lại phiếu đã thực hiện');
select is(pg_temp.err($$select pg_temp.sudo('select app.apply_fee_transfer(''' || pg_temp.d1e()::text || '''::uuid, null, ''DOI_LICH_BAN'')')$$), 'HMT_CHUYEN_PHI_GHI_DANH_SAI', 'Chặn: ghi danh đã Dừng không chuyển phí được lần hai (không cộng số dư hai lần)');

select * from finish();
rollback;
