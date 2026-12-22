-- Mig 995 (Soi UX Đào tạo dòng 27): Học sinh của lớp, ghi danh không ghi hình thức học thì lấy theo lớp (Offline/Online); lớp OMO để trống. Dựng theo test 614b.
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
create function pg_temp.sid(p_code text) returns uuid language sql stable security definer as $$ select id from app.student where code = p_code $$;
create function pg_temp.cid(p_code text) returns uuid language sql stable security definer as $$ select id from app.class where code = p_code $$;
create function pg_temp.tid(p_code text) returns uuid language sql stable security definer as $$ select id from app.upsale_ticket where code = p_code $$;
create function pg_temp.stage(p_code text) returns text language sql stable security definer as $$ select stage_code from app.upsale_ticket where code = p_code $$;
create function pg_temp.evs(p_code text) returns text language sql stable security definer as $$
  select string_agg(event_type, ',' order by seq) from app.upsale_ticket_event where ticket_id = pg_temp.tid(p_code) $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh1'), ('cskh5'), ('bm1'), ('ke1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p995.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p995.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('cskh1', 'CS1'), ('cskh5', 'CS5'), ('bm1', 'CS1'), ('ke1', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('cskh1', 'CSKH'), ('cskh5', 'CSKH'), ('bm1', 'BRANCH_MANAGER'), ('ke1', 'ACCOUNTANT')) as v (key, role) on v.key = u.key;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAN_HANG', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);

-- Dữ liệu: lớp Toán LOP995 (Offline, mặc định của lớp) có em A (ghi danh không ghi hình thức) và em B (ghi danh Online); lớp LOP995M (OMO) có em C không ghi hình thức.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH995', 'Phụ huynh giả 995', '0900995001', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select s.code, p.id, s.name, 2012, p.branch_id from app.parent p, (values ('HS995A', 'Em A'), ('HS995B', 'Em B'), ('HS995C', 'Em C')) s (code, name) where p.code = 'PH995'$$);
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions, delivery_mode_code)
  select v.code, b.id, '2627', 'TOAN', 'K09', 'CB', 'A', current_date, 10, v.mode from app.branch b, (values ('LOP995', 'OFF'), ('LOP995M', 'OMO')) v (code, mode) where b.code = 'CS1'$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, delivery_mode_code)
  select 'GD995' || right(s.code, 1), s.id, s.parent_id, s.branch_id, case when s.code = 'HS995B' then 'ONL' end from app.student s where s.code like 'HS995_'$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  select e.id, c.id, c.branch_id, current_date from app.enrollment e join app.class c on c.code = case when e.code = 'GD995C' then 'LOP995M' else 'LOP995' end
   where e.code like 'GD995_'$$);
create function pg_temp.mode(p_class text, p_student text) returns text language sql stable as $$
  select r ->> 'delivery_mode_code' from jsonb_array_elements(app.list_class_students(pg_temp.cid(p_class)) -> 'rows') r where r ->> 'student_code' = p_student $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
-- Được: lấy theo lớp khi ghi danh không ghi riêng.
select is(pg_temp.mode('LOP995', 'HS995A'), 'OFF', '995: ghi danh không ghi hình thức, lớp Offline: hiện Offline');
-- Giữ nguyên: ghi danh đã ghi riêng thì dùng của ghi danh.
select is(pg_temp.mode('LOP995', 'HS995B'), 'ONL', '995: ghi danh ghi Online thì giữ Online dù lớp Offline');
-- Chặn đoán: lớp OMO nhận cả hai hình thức, để trống.
select is(pg_temp.mode('LOP995M', 'HS995C'), null, '995: lớp OMO không đoán hình thức của em, để trống');
-- Lọc và Group By cùng một cách.
select is((app.list_class_students(pg_temp.cid('LOP995'), '{"delivery": ["OFF"]}') ->> 'total')::int, 1, '995: lọc Offline ra em lấy theo lớp');
select is((select (g ->> 'count')::int from jsonb_array_elements(app.class_student_group_counts(pg_temp.cid('LOP995'), '{}'::jsonb, array['delivery']) -> 'groups') g
            where g ->> 'k1' = 'OFF'), 1, '995: nhóm Offline đếm em lấy theo lớp');
select is((select (g ->> 'count')::int from jsonb_array_elements(app.class_student_group_counts(pg_temp.cid('LOP995M'), '{}'::jsonb, array['delivery']) -> 'groups') g
            where g ->> 'k1' = ''), 1, '995: lớp OMO vào nhóm «Chưa có»');
-- Không ghi đè dữ liệu ghi danh.
select is((select delivery_mode_code from app.enrollment where code = 'GD995A'), null, '995: không ghi đè hình thức của ghi danh');
-- Quyền giữ nguyên; hàm trong không gọi thẳng được.
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select is(pg_temp.err($$select app.list_class_students(pg_temp.cid('LOP995'))$$), 'HMT_KHONG_CO_QUYEN', '995 chặn: CSKH cơ sở khác không xem học sinh của lớp CS1');
select is(pg_temp.err($$select app.class_study_mode('OFF')$$), '42501', '995 chặn: không gọi thẳng hàm trong');
reset role;

select * from finish();
rollback;
