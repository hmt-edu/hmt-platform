-- Quyền trên phiếu thu (gửi, huỷ, từ chối), cho học trước, từ chối báo giá: các vai BỊ CHẶN (R-HT-01 bản 26/11, R-HT-06, R-GD-12, R-V2-14). Dữ liệu giả.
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
insert into u (key) values ('admin'), ('bm1'), ('bm1b'), ('sales1'), ('sales5'), ('ke'), ('sales1b'), ('bm5'), ('gv');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p719.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p719.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm1b', 'CS1'), ('sales1', 'CS1'), ('sales5', 'CS5'), ('ke', 'CS1'), ('sales1b', 'CS1'), ('bm5', 'CS5'), ('gv', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm1b', 'BRANCH_MANAGER'), ('sales1', 'SALES'),
  ('sales5', 'SALES'), ('ke', 'ACCOUNTANT'), ('sales1b', 'SALES'), ('bm5', 'BRANCH_MANAGER'), ('gv', 'TEACHER')) as v (key, role) on v.key = u.key;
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
select app.create_lead(pg_temp.lead_data('0900007001', '{"student_name": "Em Một", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900007002', '{"student_name": "Em Hai", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900007003', '{"student_name": "Em Báo Giá", "student_birth_year": 2012}'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0900007001'));
select app.create_opportunity(pg_temp.lid('0900007002'));
select app.create_opportunity(pg_temp.lid('0900007003'));
select pg_temp.sudo($$insert into app.prospect_student (opportunity_id, branch_id, position, full_name, birth_year)
  select o.id, o.branch_id, 2, 'Em Ba', 2014 from app.opportunity o where o.id = pg_temp.oid('0900007002')$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8', substage_code = 'L8A' where id in (pg_temp.oid('0900007001'), pg_temp.oid('0900007002'))$$);
-- Đơn d1: một dòng 10 giờ × 220.000 = 2.200.000, điều khoản cọc 1.000.000 + 1.200.000. Đơn d2: hai dòng 10 giờ (2.200.000) và 5 giờ (1.100.000) = 3.300.000.
create function pg_temp.mkorder(p_key text, p_phone text, p_lines jsonb, p_term text) returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_order_from_opportunity(pg_temp.oid(p_phone), p_lines, null, true);
  insert into os values (p_key, (v ->> 'id')::uuid);
  perform app.save_order((v ->> 'id')::uuid, null, pg_temp.term(p_term));
end $$;
grant execute on function pg_temp.mkorder(text, text, jsonb, text) to public;
select pg_temp.mkorder('d1', '0900007001', jsonb_build_array(pg_temp.line(pg_temp.ps('0900007001', 1), 'LC-TOAN-K09', 'OFF', 10)), 'COC_VA_CHIA_DOT');
select pg_temp.mkorder('d2', '0900007002', jsonb_build_array(pg_temp.line(pg_temp.ps('0900007002', 1), 'LC-TOAN-K09', 'OFF', 10),
                                                              pg_temp.line(pg_temp.ps('0900007002', 2), 'LC-TOAN-K09', 'OFF', 5)), 'CHIA_3_DOT');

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
  perform pg_temp.claims(pg_temp.uid(p_user), case when p_user in ('ke', 'admin') then 'aal2' else 'aal1' end);
  return pg_temp.err(p_sql);
end $$;
grant execute on function pg_temp.as_user(text, text) to public;
select pg_temp.mkr('p1', 'd1', '{"amount": 1000000, "payment_method_code": "TIEN_MAT"}');

-- ================= Gửi phiếu thu: chỉ người lập có quyền tạo ở cơ sở =================
select is(pg_temp.as_user('sales5', $$select app.submit_receipt(pg_temp.r('p1'))$$), 'HMT_KHONG_CO_QUYEN', 'Gửi phiếu thu: Sale cơ sở khác bị chặn');
select is(pg_temp.as_user('gv', $$select app.submit_receipt(pg_temp.r('p1'))$$), 'HMT_KHONG_CO_QUYEN', 'Gửi phiếu thu: giáo viên bị chặn');
select is(pg_temp.as_user('sales1b', $$select app.submit_receipt(pg_temp.r('p1'))$$), 'HMT_KHONG_PHAI_NGUOI_LAP', 'Gửi phiếu thu: Sale khác cùng cơ sở không gửi hộ');
select is(pg_temp.as_user('bm1', $$select app.submit_receipt(pg_temp.r('p1'))$$), 'HMT_KHONG_PHAI_NGUOI_LAP', 'Gửi phiếu thu: quản lý không gửi hộ người lập');
select is(pg_temp.rst('p1'), 'NHAP', 'Bị chặn gửi thì phiếu vẫn Nháp');

-- ================= Huỷ phiếu của người khác: cần quyền Huỷ =================
select is(pg_temp.as_user('sales5', $$select app.cancel_receipt(pg_temp.r('p1'), 'KHACH_DOI_Y')$$), 'HMT_KHONG_CO_QUYEN', 'Huỷ phiếu thu: Sale cơ sở khác bị chặn');
select is(pg_temp.as_user('sales1b', $$select app.cancel_receipt(pg_temp.r('p1'), 'KHACH_DOI_Y')$$), 'HMT_KHONG_CO_QUYEN', 'Huỷ phiếu thu: Sale khác cùng cơ sở bị chặn');
select is(pg_temp.as_user('gv', $$select app.cancel_receipt(pg_temp.r('p1'), 'KHACH_DOI_Y')$$), 'HMT_KHONG_CO_QUYEN', 'Huỷ phiếu thu: giáo viên bị chặn');
select is(pg_temp.as_user('bm5', $$select app.cancel_receipt(pg_temp.r('p1'), 'KHACH_DOI_Y')$$), 'HMT_KHONG_CO_QUYEN', 'Huỷ phiếu thu: quản lý cơ sở khác bị chặn');
select is(pg_temp.rst('p1'), 'NHAP', 'Bị chặn huỷ thì phiếu giữ nguyên');

-- ================= Từ chối ở bước quản lý =================
select is(pg_temp.as_user('sales1', $$select app.submit_receipt(pg_temp.r('p1'))$$), null, 'Đối chứng: người lập gửi được');
select is(pg_temp.as_user('sales1', $$select app.reject_receipt(pg_temp.r('p1'), 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Từ chối bước quản lý: người lập (không có quyền Duyệt) bị chặn');
select is(pg_temp.as_user('bm5', $$select app.reject_receipt(pg_temp.r('p1'), 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Từ chối bước quản lý: quản lý cơ sở khác bị chặn');
select is(pg_temp.as_user('bm1b', $$select app.reject_receipt(pg_temp.r('p1'), 'x')$$), 'HMT_KHONG_PHAI_NGUOI_DUYET', 'R-HT-06: quản lý cùng cơ sở nhưng không được chốt thì không từ chối được');
select is(pg_temp.rst('p1'), 'DA_GUI', 'Bị chặn từ chối thì phiếu vẫn Đã gửi');

-- ================= Từ chối ở bước kế toán =================
select is(pg_temp.as_user('bm1', $$select app.approve_receipt_manager(pg_temp.r('p1'))$$), null, 'Đối chứng: quản lý được chốt duyệt');
select is(pg_temp.rst('p1'), 'CHO_KE_TOAN', 'Phiếu chờ kế toán');
select is(pg_temp.as_user('sales1', $$select app.reject_receipt(pg_temp.r('p1'), 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Từ chối bước kế toán: người lập bị chặn');
select is(pg_temp.as_user('bm1', $$select app.reject_receipt(pg_temp.r('p1'), 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Từ chối bước kế toán: quản lý đã duyệt cũng bị chặn');
select is(pg_temp.rst('p1'), 'CHO_KE_TOAN', 'Bị chặn từ chối thì phiếu vẫn Chờ kế toán');
select is(pg_temp.as_user('admin', $$select app.reject_receipt(pg_temp.r('p1'), 'Sai mã')$$), null, 'R-HT-01 (26/11): Admin làm được bước kế toán (đối chứng)');
select is(pg_temp.rst('p1'), 'NHAP', 'Từ chối thì về Nháp');

-- ================= Cho học trước, đóng tiền sau: chỉ quyền Duyệt đơn ở cơ sở (R-GD-12) =================
select is(pg_temp.as_user('sales1', $$select app.set_order_pay_later(pg_temp.o('d2'), true)$$), 'HMT_KHONG_CO_QUYEN', 'R-GD-12: Sale lập đơn không tự bật cho học trước');
select is(pg_temp.as_user('ke', $$select app.set_order_pay_later(pg_temp.o('d2'), true)$$), 'HMT_KHONG_CO_QUYEN', 'R-GD-12: Kế toán không bật cho học trước');
select is(pg_temp.as_user('bm5', $$select app.set_order_pay_later(pg_temp.o('d2'), true)$$), 'HMT_KHONG_CO_QUYEN', 'R-GD-12: quản lý cơ sở khác bị chặn');
select is(pg_temp.as_user('gv', $$select app.set_order_pay_later(pg_temp.o('d2'), false)$$), 'HMT_KHONG_CO_QUYEN', 'R-GD-12: giáo viên không tắt được');
reset role;
select is((select count(*)::int from app.order_pay_later where order_id = pg_temp.o('d2')), 0, 'Bị chặn thì không có dấu cho học trước');
select is((select count(*)::int from app.enrollment where order_id = pg_temp.o('d2')), 0, 'Bị chặn thì không tạo ghi danh');
set local role authenticated;

-- ================= Từ chối báo giá: cần quyền sửa báo giá ở cơ sở =================
create temp table q (id uuid);
grant all on q to public;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
insert into q select (app.save_quotation(null, pg_temp.oid('0900007003'), jsonb_build_array(
  pg_temp.line(pg_temp.ps('0900007003', 1), 'LC-TOAN-K09', 'OFF', 10))) ->> 'id')::uuid;
select app.send_quotation((select id from q));
select is(pg_temp.as_user('sales5', $$select app.reject_quotation((select id from q), 'KHAC', 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Từ chối báo giá: Sale cơ sở khác bị chặn');
select is(pg_temp.as_user('gv', $$select app.reject_quotation((select id from q), 'KHAC', 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Từ chối báo giá: giáo viên bị chặn');
select is(pg_temp.as_user('ke', $$select app.reject_quotation((select id from q), 'KHAC', 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Từ chối báo giá: Kế toán bị chặn');
reset role;
select is((select status_code from app.quotation where id = (select id from q)), 'DA_GUI', 'Bị chặn thì báo giá vẫn Đã gửi');
set local role authenticated;
select is(pg_temp.as_user('sales1', $$select app.reject_quotation((select id from q), 'KHAC', 'Phụ huynh đổi ý')$$), null, 'Đối chứng: người phụ trách từ chối được');

select * from finish();
rollback;
