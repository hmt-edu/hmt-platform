-- Migration 778 (Code D): ngày vào lớp được kiểm khi lập đơn từ cơ hội và khi thêm dòng lúc sửa đơn; lịch buổi sắp tới của lớp phù hợp
-- phủ một tháng. Luật: R-GD-06, R-GD-08. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d778.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d778.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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
-- ---------- Lớp, hàm hỗ trợ ----------
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.mon() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
create function pg_temp.mkclass(p_key text, p_max integer) returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627', 'subject_code', 'TOAN',
    'grade_code', 'K09', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', p_max, 'start_date', pg_temp.mon(), 'total_sessions', 4,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                                  'first_date', pg_temp.mon(), 'teacher_id', pg_temp.uid('bm1')))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
-- Cấp quyền SAU khi tạo c, mon, mkclass: các ca dưới chạy bằng vai authenticated.
grant execute on function pg_temp.c(text), pg_temp.mon(), pg_temp.mkclass(text, integer) to public;

-- ---------- Dựng đơn ----------
set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('a', 0);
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

-- Lớp «n»: học thứ 2 đến thứ 6, 40 buổi, để trong một tháng có hơn 8 buổi sắp tới và vẫn còn buổi ngoài một tháng.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
do $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627', 'subject_code', 'TOAN',
    'grade_code', 'K09', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', pg_temp.mon(), 'total_sessions', 40,
    'slots', (select jsonb_agg(jsonb_build_object('weekday', d, 'start_time', '08:00', 'end_time', '09:30', 'repeat_weeks', 1,
                                                  'first_date', pg_temp.mon() + (d - 1), 'teacher_id', pg_temp.uid('bm1')) order by d)
                from generate_series(1, 5) d)));
  insert into cl values ('n', (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
create temp table up as
  select u.value ->> 'date' as d
    from jsonb_array_elements(app.enrollment_matching_classes(pg_temp.pkg('LC-TOAN-K09'), (select id from app.branch where code = 'CS1'))) c,
         jsonb_array_elements(c.value -> 'upcoming') u
   where (c.value ->> 'id')::uuid = pg_temp.c('n');
grant select on up to authenticated;
-- Tạo bằng quyền chủ (như pg_temp.pkg) để đếm đủ buổi, không phụ thuộc quyền đọc của người đang giả.
select pg_temp.sudo($sql$create function pg_temp.expected() returns bigint language sql stable security definer as $f$
  select count(*) from (select s.session_date, row_number() over (order by s.session_date, s.start_time) as rn
      from app.class_session s where s.class_id = pg_temp.c('n') and s.status_code in ('NHAP', 'DA_CHOT')
       and s.session_date >= (now() at time zone 'Asia/Ho_Chi_Minh')::date) x
   where x.rn <= 8 or x.session_date <= ((now() at time zone 'Asia/Ho_Chi_Minh')::date + interval '1 month')::date $f$$sql$);
select pg_temp.sudo($$grant execute on function pg_temp.expected() to public$$);
select is((select count(*) from up), pg_temp.expected(), 'Lịch buổi sắp tới: ít nhất 8 buổi và đủ mọi buổi trong một tháng');
select cmp_ok((select count(*) from up), '>', 8::bigint, 'Lớp học dày: trả nhiều hơn 8 buổi');
select cmp_ok((select count(*) from up), '<', 40::bigint, 'Không trả cả khoá');

-- ================= Lập đơn từ cơ hội =================
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err(format($q$select app.create_order_from_opportunity(%L, %L::jsonb)$q$, pg_temp.oid('0900007001'),
    jsonb_build_array(pg_temp.line(pg_temp.ps('0900007001', 1), 'LC-TOAN-K09', 'OFF', 10)
      || jsonb_build_object('class_id', pg_temp.c('a'), 'enrol_start_date', pg_temp.mon() + 1)))),
  'HMT_NGAY_VAO_LOP_SAI', 'R-GD-06: lập đơn với ngày không phải buổi của lớp bị chặn');
insert into os select 'd1', (app.create_order_from_opportunity(pg_temp.oid('0900007001'),
    jsonb_build_array(pg_temp.line(pg_temp.ps('0900007001', 1), 'LC-TOAN-K09', 'OFF', 10)
      || jsonb_build_object('class_id', pg_temp.c('a'), 'enrol_start_date', pg_temp.mon() + 7))) ->> 'id')::uuid;
select is((select enrol_start_date from app.sales_order_line where order_id = pg_temp.o('d1') and line_no = 1), pg_temp.mon() + 7,
  'R-GD-06: ngày là một buổi sắp tới thì lập đơn được, lưu đúng ngày');

-- ================= Thêm dòng khi sửa đơn Nháp =================
select is(pg_temp.err(format($q$select app.edit_order(%L, %L::jsonb)$q$, pg_temp.o('d1'),
    jsonb_build_array(jsonb_build_object('add', pg_temp.line(pg_temp.ps('0900007001', 1), 'LC-TOAN-K09', 'OFF', 5)
      || jsonb_build_object('class_id', pg_temp.c('a'), 'enrol_start_date', pg_temp.mon() + 1))))),
  'HMT_NGAY_VAO_LOP_SAI', 'R-GD-06: thêm dòng với ngày không phải buổi của lớp bị chặn');
select lives_ok(format($q$select app.edit_order(%L, %L::jsonb)$q$, pg_temp.o('d1'),
    jsonb_build_array(jsonb_build_object('add', pg_temp.line(pg_temp.ps('0900007001', 1), 'LC-TOAN-K09', 'OFF', 5)
      || jsonb_build_object('class_id', pg_temp.c('a'), 'enrol_start_date', pg_temp.mon())))), 'R-GD-06: ngày đúng thì thêm dòng được');
select lives_ok(format($q$select app.edit_order(%L, %L::jsonb)$q$, pg_temp.o('d1'),
    jsonb_build_array(jsonb_build_object('add', pg_temp.line(pg_temp.ps('0900007001', 1), 'LC-TOAN-K09', 'OFF', 5)))),
  'Dòng không chọn lớp không cần ngày');

select * from finish();
rollback;
