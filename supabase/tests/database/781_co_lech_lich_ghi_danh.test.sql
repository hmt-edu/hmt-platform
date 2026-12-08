-- Migration 781 (Code D, thẻ D2): cờ «Lệch lịch» lưu sẵn trên dòng xếp lớp. Luật: R-GD-06, R-LOP-10. Dữ liệu giả.
-- Dựng đơn thật (cơ hội → đơn → phiếu thu → duyệt) như 213 để có ghi danh Đã xếp lớp. Các ca dưới chạy trigger HOÃN ngay (SET CONSTRAINTS).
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
  select jsonb_build_object('parent_name', 'Chị Lệch Lịch', 'parent_phone', p_phone, 'student_name', 'Em Thử',
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra;
$$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm1b'), ('sales1'), ('sales5'), ('ke');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d781.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d781.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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
select pg_temp.mkclass('q', 1, '20:00', '21:30');  -- (808: tránh trùng giờ giáo viên)
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.set_manager(pg_temp.uid('sales1'), pg_temp.uid('bm1'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0900007001', '{"student_name": "Em Một", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900007003', '{"student_name": "Em Bốn", "student_birth_year": 2012}'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0900007001'));
select app.create_opportunity(pg_temp.lid('0900007003'));
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8', substage_code = 'L8A' where id in (pg_temp.oid('0900007001'), pg_temp.oid('0900007003'))$$);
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
select pg_temp.mkorder('d3', '0900007003', jsonb_build_array(pg_temp.line(pg_temp.ps('0900007003', 1), 'LC-TOAN-K09', 'OFF', 10)
   || jsonb_build_object('class_id', pg_temp.c('q'), 'enrol_start_date', pg_temp.mon())));


select pg_temp.sudo($sql$create function pg_temp.enr_id(p_key text) returns uuid language sql stable security definer as $f$
  select id from app.enrollment where order_id = pg_temp.o(p_key) $f$$sql$);
select pg_temp.sudo($sql$create function pg_temp.sf(p_key text) returns text language sql stable security definer as $f$
  select coalesce(schedule_off_reason, '-') || '/' || coalesce(schedule_off_resolve_kind, '-')
    from app.enrollment_class where enrollment_id = pg_temp.enr_id(p_key) and end_date is null $f$$sql$);
select pg_temp.sudo($sql$create function pg_temp.sess(p_class text, p_date date) returns uuid language sql stable security definer as $f$
  select id from app.class_session where class_id = pg_temp.c(p_class) and session_date = p_date and status_code not in ('DA_THAY') order by created_at limit 1 $f$$sql$);
select pg_temp.sudo($sql$create function pg_temp.start_of(p_key text) returns date language sql stable security definer as $f$
  select start_date from app.enrollment_class where enrollment_id = pg_temp.enr_id(p_key) and end_date is null $f$$sql$);
select pg_temp.sudo($$grant execute on function pg_temp.enr_id(text), pg_temp.sf(text), pg_temp.sess(text, date), pg_temp.start_of(text) to public$$);
create function pg_temp.dosql(p_sql text) returns void language sql as $$ select pg_temp.sudo(p_sql) $$;
grant execute on function pg_temp.dosql(text) to public;

select pg_temp.pay('d1', 1000000);
select pg_temp.pay('d3', 1000000);
select is(pg_temp.nenr('d1'), 1, 'Đơn d1 có một ghi danh');
select is((select status_code from app.enrollment where id = pg_temp.enr_id('d1')), 'DA_XEP_LOP', 'Đã xếp lớp a, ngày vào lớp là buổi đầu');
select is(pg_temp.sf('d1'), '-/-', 'Mới xếp lớp: chưa lệch');
set constraints all immediate;

-- Huỷ buổi đúng ngày vào lớp.
select pg_temp.dosql(format($$update app.class_session set status_code = 'HUY_KHONG_PHI' where id = %L$$, pg_temp.sess('a', pg_temp.mon())));
select is(pg_temp.sf('d1'), 'HUY_BUOI/-', 'Huỷ buổi đúng ngày vào lớp: đặt cờ HUY_BUOI');
-- Buổi trở lại thì tự gỡ.
select pg_temp.dosql(format($$update app.class_session set status_code = 'NHAP' where id = %L$$, pg_temp.sess('a', pg_temp.mon())));
select is(pg_temp.sf('d1'), 'HUY_BUOI/TU_HET', 'Ngày vào lớp lại có buổi: tự gỡ (TU_HET)');
-- Dời buổi sang ngày khác.
select pg_temp.dosql(format($$update app.class_session set session_date = session_date + 1 where id = %L$$, pg_temp.sess('a', pg_temp.mon())));
select is(pg_temp.sf('d1'), 'DOI_BUOI/-', 'Buổi dời đi: đặt lại cờ DOI_BUOI (lần gỡ trước là TU_HET)');
select is(pg_temp.start_of('d1'), pg_temp.mon(), 'Cờ không tự đổi ngày vào lớp');

-- Vận hành chọn lại buổi.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.err(format($q$select app.reselect_enrollment_start(%L, %L)$q$, pg_temp.enr_id('d1'), pg_temp.mon() - 7)),
  'HMT_NGAY_VAO_LOP_SOM', 'Ngày sớm hơn ngày vào lớp cũ bị chặn (tránh bị loại khỏi buổi đã chốt)');
select is(pg_temp.err(format($q$select app.reselect_enrollment_start(%L, %L)$q$, pg_temp.enr_id('d1'), pg_temp.mon() + 9)),
  'HMT_NGAY_VAO_LOP_SAI', 'Ngày không phải buổi của lớp bị chặn');
select is(pg_temp.err(format($q$select app.confirm_schedule_off(%L, '   ')$q$, pg_temp.enr_id('d1'))), 'HMT_CAN_GHI_CHU', 'Giữ ngày cần ghi chú');
select lives_ok(format($q$select app.reselect_enrollment_start(%L, %L)$q$, pg_temp.enr_id('d1'), pg_temp.mon() + 7), 'Chọn lại buổi vào lớp hợp lệ');
select is(pg_temp.sf('d1'), 'DOI_BUOI/DOI_NGAY', 'Gỡ cờ bằng chọn lại buổi (DOI_NGAY)');
select is(pg_temp.start_of('d1'), pg_temp.mon() + 7, 'Ngày vào lớp đổi đúng ngày vận hành chọn');
select is(pg_temp.err(format($q$select app.reselect_enrollment_start(%L, %L)$q$, pg_temp.enr_id('d1'), pg_temp.mon() + 14)), 'HMT_KHONG_LECH_LICH', 'Không lệch thì không chọn lại được');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select pg_temp.dosql(format($$update app.class_session set session_date = session_date + 1 where id = %L$$, pg_temp.sess('a', pg_temp.mon() + 7)));
select is(pg_temp.sf('d1'), 'DOI_BUOI/-', 'Sau khi vận hành đã chọn lại, lịch đổi nữa thì cờ đặt lại (DOI_NGAY)');
select ok(pg_temp.err(format($q$select app.confirm_schedule_off(%L, 'Đã báo phụ huynh')$q$, pg_temp.enr_id('d1'))) is not null, 'Sale không có quyền Ghi danh · Sửa nên không xử lý được');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select lives_ok(format($q$select app.confirm_schedule_off(%L, 'Đã báo phụ huynh, giữ ngày')$q$, pg_temp.enr_id('d1')), 'Vận hành giữ ngày kèm ghi chú');
select is(pg_temp.sf('d1'), 'DOI_BUOI/VAN_HANH_XAC_NHAN', 'Gỡ cờ bằng xác nhận giữ ngày');
select pg_temp.dosql(format($$update app.class_session set session_date = session_date + 1 where id = %L$$, pg_temp.sess('a', pg_temp.mon() + 14)));
select is(pg_temp.sf('d1'), 'DOI_BUOI/VAN_HANH_XAC_NHAN', 'Đã xác nhận giữ ngày thì đổi lịch tiếp không đặt lại cờ');

-- Em đã có điểm danh ở lớp: không lệch dù buổi ngày vào lớp bị huỷ.
select pg_temp.dosql(format($$insert into app.session_attendance (session_id, class_id, branch_id, student_id, enrollment_id)
  select s.id, s.class_id, s.branch_id, e.student_id, e.id from app.class_session s, app.enrollment e
   where s.id = %L and e.id = %L$$, pg_temp.sess('q', pg_temp.mon()), pg_temp.enr_id('d3')));
select pg_temp.dosql(format($$update app.class_session set status_code = 'HUY_KHONG_PHI' where id = %L$$, pg_temp.sess('q', pg_temp.mon())));
select is(pg_temp.sf('d3'), '-/-', 'Em đã có điểm danh ở lớp thì không đặt cờ');
-- Lớp không còn buổi nào: không đặt cờ.
-- Bảng điểm danh chặn xoá cứng: bỏ tác dụng của hàng điểm danh bằng is_active = false (cờ chỉ tính hàng đang hoạt động).
select pg_temp.dosql(format($$update app.session_attendance set is_active = false where enrollment_id = %L$$, pg_temp.enr_id('d3')));
select pg_temp.dosql(format($$update app.class_session set status_code = 'HUY_KHONG_PHI' where class_id = %L$$, pg_temp.c('q')));
select is(pg_temp.sf('d3'), '-/-', 'Lớp chưa có buổi hiệu lực nào thì không đặt cờ');
select pg_temp.dosql(format($$update app.class_session set status_code = 'NHAP' where class_id = %L and session_date <> %L$$, pg_temp.c('q'), pg_temp.mon()));
select is(pg_temp.sf('d3'), 'HUY_BUOI/-', 'Lớp có buổi trở lại mà buổi ngày vào lớp còn bị huỷ: đặt cờ HUY_BUOI');
-- Chuyển lớp: dòng xếp lớp cũ đã đóng không bị đụng.
select pg_temp.dosql(format($$update app.enrollment_class set end_date = start_date, end_reason = 'CHUYEN_LOP' where enrollment_id = %L and end_date is null$$, pg_temp.enr_id('d1')));
select pg_temp.dosql(format($$update app.class_session set status_code = 'HUY_KHONG_PHI' where id = %L$$, pg_temp.sess('a', pg_temp.mon() + 21)));
select is((select schedule_off_reason || '/' || schedule_off_resolve_kind from app.enrollment_class
            where enrollment_id = pg_temp.enr_id('d1') and end_date is not null), 'DOI_BUOI/VAN_HANH_XAC_NHAN', 'Dòng xếp lớp đã đóng (chuyển lớp) giữ nguyên cờ');

-- Quét lại hai lần: không đổi gì.
select pg_temp.sudo($sql$create function pg_temp.scan() returns text language plpgsql security definer as $f$
declare v_n integer; v_t timestamptz;
begin
  perform app.refresh_schedule_flags(c.id) from app.class c;
  select count(*), max(updated_at) into v_n, v_t from app.enrollment_class where schedule_off_at is not null and schedule_off_resolved_at is null;
  return v_n || '/' || v_t;
end $f$$sql$);
select pg_temp.sudo($$grant execute on function pg_temp.scan() to public$$);
select is(pg_temp.scan(), pg_temp.scan(), 'Quét lại lần hai không đổi gì (số đếm và mốc cập nhật)');

-- Số liệu: sinh lại lịch lớp lớn, mỗi dòng buổi đổi một lần kéo một lần tính cờ cho đúng một lớp.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
do $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627', 'subject_code', 'TOAN',
    'grade_code', 'K09', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', pg_temp.mon(), 'total_sessions', 120,
    'slots', (select jsonb_agg(jsonb_build_object('weekday', d, 'start_time', '08:00', 'end_time', '09:30', 'repeat_weeks', 1,
                                                  'first_date', pg_temp.mon() + (d - 1), 'teacher_id', pg_temp.uid('bm1')) order by d) from generate_series(1, 5) d)));
  insert into cl values ('big', (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
select pg_temp.sudo($sql$create function pg_temp.bulk_ms() returns numeric language plpgsql security definer as $f$
declare t0 timestamptz := clock_timestamp();
begin
  update app.class_session set status_code = 'DA_CHOT' where class_id = pg_temp.c('big');
  return round(extract(epoch from clock_timestamp() - t0) * 1000);
end $f$$sql$);
select pg_temp.sudo($$grant execute on function pg_temp.bulk_ms() to public$$);
select pg_temp.sudo($sql$create function pg_temp.nbig() returns bigint language sql stable security definer as $f$
  select count(*) from app.class_session where class_id = pg_temp.c('big') $f$$sql$);
select pg_temp.sudo($$grant execute on function pg_temp.nbig() to public$$);
select cmp_ok(pg_temp.nbig(), '>=', 100::bigint, 'Lớp lớn có từ 100 buổi');
select cmp_ok(pg_temp.bulk_ms(), '<', 5000::numeric, 'Đổi trạng thái mọi buổi của lớp lớn (mỗi buổi một lần tính cờ) dưới 5 giây');
select diag('Số liệu: đổi trạng thái ' || pg_temp.nbig() || ' buổi của một lớp, mỗi buổi kích tính cờ một lớp: lượt thứ hai (không đổi) không kích thêm.');

select * from finish();
rollback;
