-- R-TIEN-41 (29/11 anh chốt, migration 730): ai được GỬI DUYỆT phiếu thu, cả phiếu theo đơn lẫn phiếu nợ đầu kỳ.
-- Được: người lập, Trưởng cơ sở và Kế toán của chính cơ sở, Admin. Bị chặn: CSKH, Sale khác, giáo viên, Kế toán/Trưởng cơ sở cơ sở khác.
-- Duyệt (anh chốt 30/11 01:35): phiếu theo đơn CHỈ chặn người gửi hộ (người gửi khác người lập) duyệt bước nào của phiếu đó, trừ Admin;
-- người lập tự gửi giữ như cũ. Phiếu nợ đầu kỳ giữ luật hai người cũ (người lập, người gửi không tự duyệt, trừ Admin, E-26-05c). Dữ liệu giả.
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
  select jsonb_build_object('parent_name', 'Chị Phiếu Thu', 'parent_phone', p_phone, 'student_name', 'Em Thử',
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra;
$$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm1b'), ('sales1'), ('sales5'), ('ke'), ('sales1b'), ('bm5'), ('gv'), ('ke2'), ('ke5'), ('cskh1'), ('cskh1b'), ('bmk'), ('bms'), ('kea');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p730.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p730.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm1b', 'CS1'), ('sales1', 'CS1'), ('sales5', 'CS5'), ('ke', 'CS1'), ('sales1b', 'CS1'), ('bm5', 'CS5'), ('gv', 'CS1'), ('ke2', 'CS1'), ('ke5', 'CS5'), ('cskh1', 'CS1'), ('cskh1b', 'CS1'), ('bmk', 'CS1'), ('bms', 'CS1'), ('kea', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm1b', 'BRANCH_MANAGER'), ('sales1', 'SALES'),
  ('sales5', 'SALES'), ('ke', 'ACCOUNTANT'), ('sales1b', 'SALES'), ('bm5', 'BRANCH_MANAGER'), ('gv', 'TEACHER'), ('ke2', 'ACCOUNTANT'), ('ke5', 'ACCOUNTANT'), ('cskh1', 'CSKH'), ('cskh1b', 'CSKH'), ('bmk', 'BRANCH_MANAGER'), ('bms', 'BRANCH_MANAGER'), ('kea', 'ACCOUNTANT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAN_HANG', id, true from app.branch where code = 'CS1'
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

-- ================= Dựng đơn =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.set_manager(pg_temp.uid('sales1'), pg_temp.uid('bm1'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0900730001', '{"student_name": "Em Một", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900730002', '{"student_name": "Em Hai", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900730003', '{"student_name": "Em Báo Giá", "student_birth_year": 2012}'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0900730001'));
select app.create_opportunity(pg_temp.lid('0900730002'));
select app.create_opportunity(pg_temp.lid('0900730003'));
select pg_temp.sudo($$insert into app.prospect_student (opportunity_id, branch_id, position, full_name, birth_year)
  select o.id, o.branch_id, 2, 'Em Ba', 2014 from app.opportunity o where o.id = pg_temp.oid('0900730002')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8', substage_code = 'L8A' where id in (pg_temp.oid('0900730001'), pg_temp.oid('0900730002'))$$);
-- Đơn d1: một dòng 10 giờ × 220.000 = 2.200.000, điều khoản cọc 1.000.000 + 1.200.000. Đơn d2: hai dòng 10 giờ (2.200.000) và 5 giờ (1.100.000) = 3.300.000.
create function pg_temp.mkorder(p_key text, p_phone text, p_lines jsonb, p_term text) returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_order_from_opportunity(pg_temp.oid(p_phone), p_lines, null, true);
  insert into os values (p_key, (v ->> 'id')::uuid);
  perform app.save_order((v ->> 'id')::uuid, null, pg_temp.term(p_term));
end $$;
grant execute on function pg_temp.mkorder(text, text, jsonb, text) to public;
select pg_temp.mkorder('d1', '0900730001', jsonb_build_array(pg_temp.line(pg_temp.ps('0900730001', 1), 'LC-TOAN-K09', 'OFF', 10)), 'COC_VA_CHIA_DOT');
select pg_temp.mkorder('d2', '0900730002', jsonb_build_array(pg_temp.line(pg_temp.ps('0900730002', 1), 'LC-TOAN-K09', 'OFF', 10),
                                                              pg_temp.line(pg_temp.ps('0900730002', 2), 'LC-TOAN-K09', 'OFF', 5)), 'CHIA_3_DOT');

-- ================= R-TIEN-02: phiếu thu chỉ tạo từ đơn Đã duyệt =================
select is(pg_temp.err($$select app.create_receipt(pg_temp.o('d1'), '{"amount": 1000000, "payment_method_code": "TIEN_MAT"}')$$),
          'HMT_DON_CHUA_DUYET', 'R-TIEN-02: đơn Nháp chưa tạo được phiếu thu');
select app.submit_order(pg_temp.o('d1'));
select app.submit_order(pg_temp.o('d2'));
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.approve_order(pg_temp.o('d1'));
select app.approve_order(pg_temp.o('d2'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');

-- Người không đủ quyền thử một thao tác: trả mã lỗi (null = làm được).
create function pg_temp.as_user(p_user text, p_sql text) returns text language plpgsql as $$
begin
  perform pg_temp.claims(pg_temp.uid(p_user), case when p_user like 'ke%' or p_user = 'admin' then 'aal2' else 'aal1' end);
  return pg_temp.err(p_sql);
end $$;
grant execute on function pg_temp.as_user(text, text) to public;
-- Trạng thái, người gửi, nút trên phiếu.
select pg_temp.sudo($$create function pg_temp.sub(p_key text) returns text language sql stable security definer as
  'select u.key from app.receipt r join pg_temp.u u on u.id = r.submitted_by where r.id = pg_temp.r(p_key)'$$);
select pg_temp.sudo($$grant execute on function pg_temp.sub(text) to public$$);
create function pg_temp.has_action(p_user text, p_key text, p_action text) returns boolean language plpgsql as $$
begin
  perform pg_temp.claims(pg_temp.uid(p_user), case when p_user like 'ke%' or p_user = 'admin' then 'aal2' else 'aal1' end);
  return (app.get_receipt(pg_temp.r(p_key)) -> 'actions') ? p_action;
end $$;
grant execute on function pg_temp.has_action(text, text, text) to public;

-- ================= Phiếu thu theo đơn =================
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select pg_temp.mkr('pa', 'd1', '{"amount": 300000, "payment_method_code": "TIEN_MAT"}');
select pg_temp.mkr('pb', 'd1', '{"amount": 300000, "payment_method_code": "TIEN_MAT"}');
select pg_temp.mkr('pc', 'd1', '{"amount": 300000, "payment_method_code": "TIEN_MAT"}');
select pg_temp.mkr('pd', 'd1', '{"amount": 300000, "payment_method_code": "TIEN_MAT"}');

-- Bị chặn
select is(pg_temp.as_user('sales1b', $$select app.submit_receipt(pg_temp.r('pa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-TIEN-41: Sale khác cùng cơ sở không gửi hộ phiếu theo đơn');
select is(pg_temp.as_user('sales5', $$select app.submit_receipt(pg_temp.r('pa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-TIEN-41: Sale cơ sở khác không gửi được');
select is(pg_temp.as_user('cskh1', $$select app.submit_receipt(pg_temp.r('pa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-TIEN-41: CSKH cùng cơ sở không gửi hộ phiếu theo đơn');
select is(pg_temp.as_user('gv', $$select app.submit_receipt(pg_temp.r('pa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-TIEN-41: giáo viên không gửi được');
select is(pg_temp.as_user('bm5', $$select app.submit_receipt(pg_temp.r('pa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-TIEN-41: Trưởng cơ sở cơ sở khác không gửi được');
select is(pg_temp.as_user('ke5', $$select app.submit_receipt(pg_temp.r('pa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-TIEN-41: Kế toán cơ sở khác không gửi được');
-- Tài khoản không sẵn sàng (R-HT-01, Ra soát RS-30-02): khoá, phiên đã thu hồi, thiếu hai bước thì vai được gửi cũng bị chặn.
select pg_temp.claims(pg_temp.uid('bmk'), 'aal1');
select pg_temp.sudo($$update app.user_account set is_locked = true where id = pg_temp.uid('bmk')$$);
select is(pg_temp.err($$select app.submit_receipt(pg_temp.r('pa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-HT-01: Trưởng cơ sở bị khoá (token còn hạn) không gửi được');
select pg_temp.claims(pg_temp.uid('bms'), 'aal1');
select pg_temp.sudo($$update app.user_account set session_version = session_version + 1 where id = pg_temp.uid('bms')$$);
select is(pg_temp.err($$select app.submit_receipt(pg_temp.r('pa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-HT-01: Trưởng cơ sở có phiên đã thu hồi không gửi được');
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'mfa_required_enabled'$$);
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true)$$);
select pg_temp.sudo($$update app.role set require_mfa = true where code = 'ACCOUNTANT'$$);
select pg_temp.sudo($$select set_config('hmt.migration', '', true)$$);
select pg_temp.claims(pg_temp.uid('kea'), 'aal1');
select is(pg_temp.err($$select app.submit_receipt(pg_temp.r('pa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-HT-01: Kế toán vai bắt hai bước mà mới aal1 không gửi được');
select pg_temp.claims(pg_temp.uid('kea'), 'aal2');
select is((app.get_receipt(pg_temp.r('pa')) -> 'actions') ? 'gui', true, 'Đối chứng: cùng Kế toán đó, đủ hai bước thì thấy nút Gửi');
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true)$$);
select pg_temp.sudo($$update app.role set require_mfa = false where code = 'ACCOUNTANT'$$);
select pg_temp.sudo($$select set_config('hmt.migration', '', true)$$);
select pg_temp.sudo($$update app.setting_def set value = 'false' where key = 'mfa_required_enabled'$$);
select is(pg_temp.rst('pa'), 'NHAP', 'Bị chặn gửi thì phiếu vẫn Nháp');
select is(pg_temp.has_action('sales1b', 'pa', 'gui'), false, 'R-TIEN-41: Sale khác không thấy nút Gửi');

-- Trưởng cơ sở gửi hộ: được; không tự duyệt bước quản lý phiếu mình đã gửi.
select is(pg_temp.has_action('bm1', 'pa', 'gui'), true, 'R-TIEN-41: Trưởng cơ sở thấy nút Gửi phiếu người khác lập');
select is(pg_temp.has_action('bm1', 'pa', 'sua'), false, 'Trưởng cơ sở không có nút Sửa phiếu người khác lập (Sửa vẫn chỉ người lập)');
select is(pg_temp.as_user('bm1', $$select app.submit_receipt(pg_temp.r('pa'))$$), null, 'R-TIEN-41: Trưởng cơ sở gửi hộ được');
select is(pg_temp.rst('pa') || '/' || pg_temp.sub('pa'), 'DA_GUI/bm1', 'Gửi hộ: phiếu Đã gửi, ghi người gửi là Trưởng cơ sở');
select is(pg_temp.has_action('bm1', 'pa', 'duyet_quan_ly'), false, 'R-TIEN-41: người gửi hộ không thấy nút Duyệt');
select is(pg_temp.has_action('bm1', 'pa', 'tu_choi'), true, 'Người gửi hộ vẫn thấy nút Từ chối (đưa phiếu về Nháp), RS-30-02');
select is(pg_temp.as_user('bm1', $$select app.approve_receipt_manager(pg_temp.r('pa'))$$), 'HMT_CUNG_NGUOI_DUYET_HAI_BUOC', 'R-TIEN-41: Trưởng cơ sở đã gửi hộ không tự duyệt bước quản lý');
select is(pg_temp.rst('pa'), 'DA_GUI', 'Bị chặn tự duyệt thì phiếu vẫn Đã gửi');
select is(pg_temp.as_user('admin', $$select app.approve_receipt_manager(pg_temp.r('pa'))$$), null, 'Admin duyệt thay bước quản lý được');
select is(pg_temp.as_user('ke', $$select app.approve_receipt_accounting(pg_temp.r('pa'))$$), null, 'Kế toán (không phải người gửi) duyệt bước kế toán được');
select is(pg_temp.rst('pa'), 'DA_DUYET', 'Phiếu gửi hộ đi hết hai bước duyệt');

-- Kế toán gửi hộ: được; không tự duyệt bước kế toán.
select is(pg_temp.as_user('ke', $$select app.submit_receipt(pg_temp.r('pb'))$$), null, 'R-TIEN-41: Kế toán của cơ sở gửi hộ được');
select is(pg_temp.as_user('bm1', $$select app.approve_receipt_manager(pg_temp.r('pb'))$$), null, 'Trưởng cơ sở (không phải người gửi) duyệt bước quản lý được');
select is(pg_temp.has_action('ke', 'pb', 'duyet_ke_toan'), false, 'R-TIEN-41: Kế toán gửi hộ không thấy nút Duyệt kế toán');
select is(pg_temp.has_action('ke', 'pb', 'tu_choi'), true, 'Kế toán gửi hộ vẫn thấy nút Từ chối');
select is(pg_temp.has_action('ke2', 'pb', 'duyet_ke_toan'), true, 'Kế toán khác thấy nút Duyệt kế toán');
select is(pg_temp.as_user('ke', $$select app.approve_receipt_accounting(pg_temp.r('pb'))$$), 'HMT_CUNG_NGUOI_DUYET_HAI_BUOC', 'R-TIEN-41: Kế toán đã gửi hộ không tự duyệt bước kế toán');
select is(pg_temp.as_user('ke2', $$select app.approve_receipt_accounting(pg_temp.r('pb'))$$), null, 'Kế toán khác duyệt được');

-- Admin gửi hộ; người lập gửi (đối chứng).
select is(pg_temp.as_user('admin', $$select app.submit_receipt(pg_temp.r('pc'))$$), null, 'R-TIEN-41: Admin gửi hộ được');
select is(pg_temp.as_user('sales1', $$select app.submit_receipt(pg_temp.r('pd'))$$), null, 'R-TIEN-41: người lập gửi được');
select is(pg_temp.sub('pd'), 'sales1', 'Người lập gửi: ghi người gửi là người lập');

-- Người lập tự gửi: giữ như cũ (30/11 01:35). Kế toán tự lập, tự gửi phiếu theo đơn vẫn tự duyệt được bước kế toán.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.set_manager(pg_temp.uid('ke'), pg_temp.uid('bm1'));
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select pg_temp.mkr('pe', 'd1', '{"amount": 300000, "payment_method_code": "TIEN_MAT"}');
select is(pg_temp.as_user('ke', $$select app.submit_receipt(pg_temp.r('pe'))$$), null, 'Kế toán tự lập, tự gửi phiếu theo đơn');
select is(pg_temp.as_user('bm1', $$select app.approve_receipt_manager(pg_temp.r('pe'))$$), null, 'Quản lý duyệt bước quản lý phiếu Kế toán tự lập');
select is(pg_temp.has_action('ke', 'pe', 'duyet_ke_toan'), true, 'Người lập tự gửi (không phải gửi hộ) vẫn thấy nút Duyệt kế toán');
select is(pg_temp.as_user('ke', $$select app.approve_receipt_accounting(pg_temp.r('pe'))$$), null, 'Như cũ: Kế toán tự lập, tự gửi vẫn tự duyệt bước kế toán');
select is(pg_temp.rst('pe'), 'DA_DUYET', 'Phiếu Kế toán tự lập đi hết hai bước');

-- ================= Phiếu thu nợ đầu kỳ (R-V2-15: gửi thẳng Kế toán) =================
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'opening_debt_receipt_enabled'$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH730', 'Phụ huynh giả 730', '0900730901', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.customer_balance_entry (parent_id, branch_id, entry_type, amount, entry_date, source_ref)
  select id, branch_id, 'DAU_KY_CONG_NO', -3000000, current_date, 'TEST-730' from app.parent where code = 'PH730'$$);
select pg_temp.sudo($$create function pg_temp.pid(p_code text) returns uuid language sql stable security definer as 'select id from app.parent where code = p_code'$$);
select pg_temp.sudo($$grant execute on function pg_temp.pid(text) to public$$);
create function pg_temp.mko(p_key text) returns void language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
  v := app.create_opening_debt_receipt(pg_temp.pid('PH730'), jsonb_build_object('amount', 500000, 'payment_method_code', 'TIEN_MAT'));
  insert into rs values (p_key, (v ->> 'id')::uuid);
end $$;
grant execute on function pg_temp.mko(text) to public;
select pg_temp.mko('oa');
select pg_temp.mko('ob');
select pg_temp.mko('oc');
select pg_temp.mko('od');

select is(pg_temp.as_user('cskh1b', $$select app.submit_opening_debt_receipt(pg_temp.r('oa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-TIEN-41: CSKH khác không gửi hộ phiếu nợ đầu kỳ');
select is(pg_temp.as_user('sales1', $$select app.submit_opening_debt_receipt(pg_temp.r('oa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-TIEN-41: Sale không gửi phiếu nợ đầu kỳ của CSKH');
select is(pg_temp.as_user('ke5', $$select app.submit_opening_debt_receipt(pg_temp.r('oa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-TIEN-41: Kế toán cơ sở khác không gửi được');
select is(pg_temp.as_user('cskh1b', $$select app.submit_receipt(pg_temp.r('oa'))$$), 'HMT_KHONG_DUOC_GUI_PHIEU', 'R-TIEN-41: đường submit_receipt cũng chặn phiếu nợ đầu kỳ');
select is(pg_temp.rst('oa'), 'NHAP', 'Bị chặn gửi thì phiếu nợ đầu kỳ vẫn Nháp');

select is(pg_temp.as_user('bm1', $$select app.submit_opening_debt_receipt(pg_temp.r('oa'))$$), null, 'R-TIEN-41: Trưởng cơ sở gửi hộ phiếu nợ đầu kỳ được');
select is(pg_temp.rst('oa') || '/' || pg_temp.sub('oa'), 'CHO_KE_TOAN/bm1', 'Phiếu nợ đầu kỳ gửi hộ: Chờ kế toán, ghi người gửi');
select is(pg_temp.as_user('ke', $$select app.approve_opening_debt_receipt(pg_temp.r('oa'))$$), null, 'Kế toán (không lập, không gửi) duyệt được');

select is(pg_temp.as_user('ke', $$select app.submit_opening_debt_receipt(pg_temp.r('ob'))$$), null, 'R-TIEN-41: Kế toán của cơ sở gửi hộ phiếu nợ đầu kỳ được');
select is(pg_temp.has_action('ke', 'ob', 'duyet_ke_toan'), false, 'Luật hai người: Kế toán đã gửi không thấy nút Duyệt');
select is(pg_temp.as_user('ke', $$select app.approve_opening_debt_receipt(pg_temp.r('ob'))$$), 'HMT_CUNG_NGUOI_DUYET_HAI_BUOC', 'Luật hai người: Kế toán đã gửi không tự duyệt phiếu nợ đầu kỳ');
select is(pg_temp.as_user('ke2', $$select app.approve_opening_debt_receipt(pg_temp.r('ob'))$$), null, 'Kế toán khác duyệt được');

select is(pg_temp.as_user('admin', $$select app.submit_opening_debt_receipt(pg_temp.r('oc'))$$), null, 'R-TIEN-41: Admin gửi hộ phiếu nợ đầu kỳ được');
select is(pg_temp.as_user('cskh1', $$select app.submit_opening_debt_receipt(pg_temp.r('od'))$$), null, 'R-TIEN-41: CSKH người lập gửi được');
select is(pg_temp.has_action('ke2', 'od', 'duyet_ke_toan'), true, 'Kế toán khác thấy nút Duyệt phiếu CSKH gửi');

select * from finish();
rollback;
