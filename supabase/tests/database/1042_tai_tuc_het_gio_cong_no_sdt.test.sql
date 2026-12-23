-- Migration 1042: (1) phiếu tái tục: ngày hết giờ dự kiến theo lịch buổi thật, lịch chưa đủ thì ước tính Time Table (như mig 980);
-- đợt quét sinh phiếu không đổi. (2) Công nợ: SĐT phụ huynh chỉ cho người xem được hồ sơ phụ huynh. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('cskh1'), ('ke'), ('sales1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1042.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1042.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('cskh1', 'CSKH'), ('ke', 'ACCOUNTANT'), ('sales1', 'SALES')) as v (key, role) on v.key = u.key;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.tid(p_code text) returns uuid language sql stable security definer as $$ select id from app.upsale_ticket where code = p_code $$;
create function pg_temp.end_of(p_code text) returns date language sql stable as $$
  select (app.get_upsale_ticket(pg_temp.tid(p_code)) -> 'ticket' ->> 'expected_end_date')::date $$;
create function pg_temp.today() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;
-- Đợt quét sinh phiếu (hàm trong): ngày của em ở lớp.
create function pg_temp.cand_end(p_student text, p_class text) returns date language sql stable security definer as $$
  select c.expected_end_date from app.upsale_candidates() c
   where c.student_id = (select id from app.student where code = p_student) and c.class_id = (select id from app.class where code = p_class) $$;
grant execute on all functions in schema pg_temp to public;

-- Hồ sơ giả: một phụ huynh, ba em.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH1042', 'Phụ huynh giả 1042', '0900104201', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select s.code, p.id, s.name, 2012, p.branch_id from app.parent p, (values ('HS1042A', 'Em A'), ('HS1042B', 'Em B'), ('HS1042C', 'Em C')) s (code, name) where p.code = 'PH1042'$$);
-- Lớp T: Time Table 1,5 giờ mỗi tuần, mới sinh MỘT buổi (như lớp nạp từ hệ thống cũ). Lớp K: không Time Table, không buổi.
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
  select v.code, b.id, '2627', 'TOAN', 'K09', 'CB', 'A', current_date - 60, 40 from app.branch b, (values ('LOP1042T'), ('LOP1042K')) v (code) where b.code = 'CS1'$$);
select pg_temp.sudo($$insert into app.class_slot (class_id, branch_id, weekday, start_time, end_time, first_date)
  select c.id, c.branch_id, extract(isodow from current_date)::int, '18:00', '19:30', current_date from app.class c where c.code = 'LOP1042T'$$);
select pg_temp.sudo($$insert into app.class_session (class_id, branch_id, session_date, start_time, end_time, status_code)
  select c.id, c.branch_id, current_date + 7, '18:00', '19:30', 'NHAP' from app.class c where c.code = 'LOP1042T'$$);
-- Em A ở lớp T còn 20 giờ; em B ở lớp K còn 10 giờ; em C ở lớp T đã hết giờ.
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, status_code)
  select 'GD' || substr(s.code, 3), s.id, s.parent_id, s.branch_id, 'DANG_HOC' from app.student s where s.code like 'HS1042%'$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  select e.id, c.id, c.branch_id, current_date - 30
    from (values ('GD1042A', 'LOP1042T'), ('GD1042B', 'LOP1042K'), ('GD1042C', 'LOP1042T')) v (ec, cc)
    join app.enrollment e on e.code = v.ec join app.class c on c.code = v.cc$$);
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours)
  select e.id, e.branch_id, 'CAP_MUA', v.h from (values ('GD1042A', 20), ('GD1042B', 10), ('GD1042C', 4.5), ('GD1042C', -4.5)) v (ec, h)
    join app.enrollment e on e.code = v.ec$$);  -- em C: mua rồi đảo hết, còn 0 giờ
select pg_temp.sudo($$insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, stage_code, origin_code)
  select v.code, s.branch_id, s.id, s.parent_id, c.id, 'L7', 'TAY'
    from (values ('TT1042A', 'HS1042A', 'LOP1042T'), ('TT1042B', 'HS1042B', 'LOP1042K'), ('TT1042C', 'HS1042C', 'LOP1042T')) v (code, sc, cc)
    join app.student s on s.code = v.sc join app.class c on c.code = v.cc$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
-- ---- (1) Hết giờ dự kiến của phiếu ----
select is(pg_temp.end_of('TT1042A'), pg_temp.today() + ceil(20 / 1.5 * 7)::integer,
          '1042: lịch đã sinh chưa đủ giờ còn thì ước tính theo Time Table (20 giờ / 1,5 giờ mỗi tuần)');
select is((select (r ->> 'expected_end_date')::date from jsonb_array_elements(app.list_upsale_tickets('{"q": "TT1042A"}'::jsonb, 50, 0) -> 'rows') r),
          pg_temp.end_of('TT1042A'), '1042: danh sách phiếu ra cùng ngày với hồ sơ phiếu');
select is(pg_temp.end_of('TT1042B'), null, '1042: lớp không có lịch, không có Time Table thì trống');
select is(pg_temp.end_of('TT1042C'), null, '1042: đã hết giờ thì trống (giao diện ghi «Đã hết giờ»)');
select is((app.get_upsale_ticket(pg_temp.tid('TT1042C')) -> 'ticket' ->> 'hours_left')::numeric, 0::numeric, '1042: phiếu đã hết giờ: giờ còn 0');
-- Đợt quét sinh phiếu không đổi: vẫn chỉ theo lịch buổi thật.
select is(pg_temp.cand_end('HS1042A', 'LOP1042T'), null, '1042: đợt quét sinh phiếu giữ nguyên, không ước tính Time Table');

-- ---- (2) Công nợ: SĐT phụ huynh ----
reset role;
-- Đơn giả Đã duyệt có một đợt quá hạn (dựng như bài 122: tắt trigger để không phải đi đủ luồng đơn).
create function pg_temp.mkorder() returns void language plpgsql security definer as $$
begin
  set local session_replication_role = 'replica';
  insert into app.sales_order (code, branch_id, renewal_ticket_id, parent_id, status_code, priced_on, total_amount, created_by)
  select 'DH-1042', p.branch_id, gen_random_uuid(), p.id, 'DA_DUYET', pg_temp.today(), 500000, (select id from u where key = 'sales1')
    from app.parent p where p.code = 'PH1042';
  insert into app.sales_order_installment (order_id, branch_id, seq, due_days, amount, due_date)
  select o.id, o.branch_id, 1, 0, 500000, pg_temp.today() - 3 from app.sales_order o where o.code = 'DH-1042';
  set local session_replication_role = 'origin';
end $$;
select pg_temp.mkorder();
create function pg_temp.phone_of() returns text language sql stable as $$
  select r ->> 'parent_phone' from jsonb_array_elements(app.list_receivables('{"q": "dh-1042"}'::jsonb) -> 'rows') r $$;
grant execute on function pg_temp.phone_of() to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select is(pg_temp.phone_of(), '0900104201', '1042: Kế toán xem được hồ sơ phụ huynh thì thấy SĐT ở Công nợ');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.phone_of(), '0900104201', '1042: Sale cơ sở mình thấy SĐT');
-- Vai không có quyền Xem phụ huynh (tắt tạm trong giao dịch thử): vẫn thấy dòng công nợ, SĐT để trống.
select pg_temp.sudo($$update app.permission set is_active = false where role_code = 'SALES' and module_code = 'PARENT' and action_code = 'XEM'$$);
select is((app.list_receivables('{"q": "dh-1042"}'::jsonb) ->> 'total')::int, 1, '1042: không xem được phụ huynh vẫn thấy dòng công nợ');
select is(pg_temp.phone_of(), null, '1042: chặn: không có quyền Xem phụ huynh thì không trả SĐT');

select * from finish();
rollback;
