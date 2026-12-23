-- C-27-30 (migration 717): Xuất danh sách, Group By báo giá, Xuất đơn nhận lọc theo phiếu tái tục như danh sách. Dữ liệu giả.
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
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
create function pg_temp.tid(p_code text) returns uuid language sql stable security definer as $$ select id from app.upsale_ticket where code = p_code $$;
create function pg_temp.tk(p_code text) returns app.upsale_ticket language sql stable security definer as $$ select t from app.upsale_ticket t where t.code = p_code $$;
create function pg_temp.pkg(p_code text) returns uuid language sql stable security definer as $$ select id from app.sales_package where code = p_code $$;
create function pg_temp.lines() returns jsonb language sql stable as $$
  select jsonb_build_array(jsonb_build_object('kind', 'ENROL', 'package_id', pg_temp.pkg('LC-TOAN-K09'), 'quantity', 10, 'discounts', '[]'::jsonb)) $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sales1'), ('cskh1'), ('ke1'), ('bm1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p717.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p717.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales1', 'SALES'), ('cskh1', 'CSKH'), ('ke1', 'ACCOUNTANT'), ('bm1', 'BRANCH_MANAGER')) as v (key, role) on v.key = u.key;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAN_HANG', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);

select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH717', 'Phụ huynh giả 717', '0900717001', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select s.code, p.id, s.name, 2012, p.branch_id from app.parent p, (values ('HS717A', 'Em A'), ('HS717B', 'Em B'), ('HS717C', 'Em C')) s (code, name) where p.code = 'PH717'$$);
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions, status_code, max_students)
  select 'LOP717', id, '2627', 'TOAN', 'K09', 'CB', 'A', current_date, 10, 'DA_DUYET', 0 from app.branch where code = 'CS1'$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, status_code, delivery_mode_code)
  select 'GD717' || right(s.code, 1), s.id, s.parent_id, s.branch_id, 'DANG_HOC', 'OFF' from app.student s where s.code in ('HS717A', 'HS717B')$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  select e.id, c.id, c.branch_id, current_date - 30 from app.enrollment e, app.class c where e.code in ('GD717A', 'GD717B') and c.code = 'LOP717'$$);
select pg_temp.sudo($$insert into app.class_session (class_id, branch_id, session_date, start_time, end_time)
  select c.id, c.branch_id, current_date + n, '18:00', '19:30' from app.class c, generate_series(1, 3) n where c.code = 'LOP717'$$);
-- Phiếu: A ở L6, B ở L1, C ở L6 nhưng không còn học ở lớp.
select pg_temp.sudo($$insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, origin_code, lost_reason_code)
  select v.code, s.branch_id, s.id, s.parent_id, c.id, v.st, null, 'TAY', case when v.st = 'L5' then 'KHAC' end
    from (values ('TT917171', 'HS717A', 'L5'), ('TT917172', 'HS717B', 'L1'), ('TT917173', 'HS717C', 'L6')) v (code, sc, st)
    join app.student s on s.code = v.sc, app.class c where c.code = 'LOP717'$$);

create function pg_temp.qline() returns jsonb language sql stable as $$
  select jsonb_build_array(jsonb_build_object('kind', 'ENROL', 'package_id', pg_temp.pkg('LC-TOAN-K09'), 'delivery_mode_code', 'OFF', 'quantity', 10, 'discounts', '[]'::jsonb)) $$;
create function pg_temp.qid(p_ticket text) returns uuid language sql stable security definer as $$
  select id from app.quotation where upsale_ticket_id = pg_temp.tid(p_ticket) order by code limit 1 $$;
grant execute on function pg_temp.qline(), pg_temp.qid(text) to public;
grant execute on function pg_temp.qline(), pg_temp.qid(text) to public;

set local role authenticated;
-- Báo giá chỉ cho phiếu TT917171; phiếu TT917172 không có chứng từ nào.
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.save_quotation(null, pg_temp.tid('TT917171'), pg_temp.qline());
select app.send_quotation(pg_temp.qid('TT917171'));
select app.change_upsale_stage(pg_temp.tid('TT917171'), 'L8', p_note => 'Quay lại để tạo đơn', p_substage => 'L8A');
select app.create_order_from_quotation(pg_temp.qid('TT917171'));

-- Group By báo giá lọc theo phiếu (lỗi Tester TS-27-29 ở #881).
select is(app.quotation_group_counts(jsonb_build_object('upsale_ticket_id', pg_temp.tid('TT917171')), array['status']) ->> 'total', '1', 'Group By báo giá: lọc phiếu có báo giá đếm 1');
select is(app.quotation_group_counts(jsonb_build_object('upsale_ticket_id', pg_temp.tid('TT917172')), array['status']) ->> 'total', '0', 'Group By báo giá: phiếu không có báo giá đếm 0, không lộ báo giá của phiếu khác');
-- Xuất (Kế toán có quyền Xuất).
select pg_temp.claims(pg_temp.uid('ke1'), 'aal2');
select is((app.export_quotations('{}'::jsonb) ->> 'exported')::int >= 1, true, 'Xuất báo giá không lọc: có dòng');
select is(app.export_quotations(jsonb_build_object('upsale_ticket_id', pg_temp.tid('TT917171'))) ->> 'total', '1', 'Xuất báo giá lọc phiếu có báo giá: 1 dòng');
select is(app.export_quotations(jsonb_build_object('upsale_ticket_id', pg_temp.tid('TT917172'))) ->> 'exported', '0', 'Xuất báo giá lọc phiếu không có báo giá: 0 dòng, không xuất báo giá phiếu khác');
select is((app.export_orders('{}'::jsonb) ->> 'exported')::int >= 1, true, 'Xuất đơn không lọc: có đơn của phiếu');
select is(app.export_orders(jsonb_build_object('upsale_ticket_id', pg_temp.tid('TT917171'))) ->> 'exported', '1', 'Xuất đơn lọc phiếu có đơn: 1 dòng');
select is(app.export_orders(jsonb_build_object('upsale_ticket_id', pg_temp.tid('TT917172'))) ->> 'exported', '0', 'Xuất đơn lọc phiếu không có đơn: 0 dòng, không xuất đơn phiếu khác');
select * from finish();
rollback;
