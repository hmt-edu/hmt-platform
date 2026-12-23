-- Migration 784: bộ lọc và cột «Lệch lịch» ở app.enrollment_list, app.enrollment_group_counts, app.list_classes, app.class_group_counts.
-- Cờ lưu sẵn ở app.enrollment_class (mig 781). Luật: phạm vi cơ sở, R-GV-13. Dữ liệu giả.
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
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh1'), ('cskh5'), ('sales1'), ('gv1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@gd784.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@gd784.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key = 'cskh5' then 'CS5' else 'CS1' end), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case u.key when 'admin' then 'ADMIN' when 'cskh1' then 'CSKH' when 'cskh5' then 'CSKH' when 'sales1' then 'SALES' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
grant execute on all functions in schema pg_temp to public;

-- Hồ sơ giả: phụ huynh, 3 học sinh CS1 và 1 học sinh CS5.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values
  ('PHG784A', 'Phụ huynh giả 784 A', '0900784001', pg_temp.cs('CS1')), ('PHG784B', 'Phụ huynh giả 784 B', '0900784002', pg_temp.cs('CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSG784' || n, (select id from app.parent where code = 'PHG784A'), 'Em giả 784 ' || chr(64 + n), 2012, pg_temp.cs('CS1') from generate_series(1, 3) n$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HSG7844', (select id from app.parent where code = 'PHG784B'), 'Em giả 784 D', 2012, pg_temp.cs('CS5'))$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, delivery_mode_code, status_code, purchased_hours, gifted_hours)
  select v.code, st.id, st.parent_id, st.branch_id, 'TOAN', 'OFF', 'DANG_HOC', 24, 0
    from (values ('GD784A', 'HSG7841'), ('GD784B', 'HSG7842'), ('GD784C', 'HSG7843'), ('GD784D', 'HSG7844')) v (code, student)
    join app.student st on st.code = v.student$$);
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
  select v.code, pg_temp.cs('CS1'), '2627', 'TOAN', 'K08', 'CB', 'A', current_date, 5 from (values ('LOP784A'), ('LOP784B')) v(code)$$);
-- A: đang lệch (HUY_BUOI) ở lớp A; B: xếp lớp A không lệch; C: lệch nhưng đã gỡ cờ (TU_HET), ở lớp B; D (CS5): không có dòng xếp lớp.
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, schedule_off_at, schedule_off_reason, schedule_off_resolved_at, schedule_off_resolve_kind)
  select e.id, c.id, e.branch_id, current_date, v.off_at, v.reason, v.res_at, v.kind
    from (values ('GD784A', 'LOP784A', now(), 'HUY_BUOI', null::timestamptz, null::text),
                 ('GD784B', 'LOP784A', null::timestamptz, null::text, null::timestamptz, null::text),
                 ('GD784C', 'LOP784B', now(), 'DOI_BUOI', now(), 'TU_HET')) v (ecode, ccode, off_at, reason, res_at, kind)
    join app.enrollment e on e.code = v.ecode join app.class c on c.code = v.ccode$$);

select pg_temp.claims(pg_temp.uid('admin'), 'aal1');
set local role authenticated;
select is((select string_agg(r ->> 'code', ',' order by r ->> 'code') from jsonb_array_elements(app.enrollment_list('{"q": "GD784", "schedule_off": true}') -> 'rows') r),
          'GD784A', '784: lọc «Lệch lịch» chỉ ra ghi danh đang lệch (đã gỡ cờ không tính)');
select is((app.enrollment_list('{"q": "GD784", "schedule_off": true}') ->> 'total')::int, 1, '784: tổng khớp bộ lọc lệch');
select is((select string_agg(r ->> 'code', ',' order by r ->> 'code') from jsonb_array_elements(app.enrollment_list('{"q": "GD784", "schedule_off": false}') -> 'rows') r),
          'GD784B,GD784C,GD784D', '784: lọc «không lệch» gồm cả ghi danh đã gỡ cờ và ghi danh chưa có lớp');
select is((app.enrollment_list('{"q": "GD784"}') ->> 'total')::int, 4, '784: không đặt bộ lọc thì không lọc theo cờ');
select is((select (r ->> 'schedule_off')::boolean || '/' || coalesce(r ->> 'schedule_off_reason', '-') from jsonb_array_elements(app.enrollment_list('{"q": "GD784A"}') -> 'rows') r),
          'true/HUY_BUOI', '784: dòng trả cờ và lý do lệch');
select is((select (r ->> 'schedule_off')::boolean || '/' || coalesce(r ->> 'schedule_off_reason', '-') from jsonb_array_elements(app.enrollment_list('{"q": "GD784C"}') -> 'rows') r),
          'false/-', '784: cờ đã gỡ thì dòng báo không lệch');
select is((app.enrollment_group_counts('{"q": "GD784", "schedule_off": true}', array['status']) ->> 'total')::int, 1, '784: số đếm theo nhóm cùng bộ lọc lệch');
select is((app.enrollment_group_counts('{"q": "GD784", "schedule_off": false}', array['status']) ->> 'total')::int, 3, '784: số đếm nhóm khớp bộ lọc «không lệch»');
select is((select string_agg(r ->> 'code', ',' order by r ->> 'code') from jsonb_array_elements(app.list_classes('{"schedule_off": true}') -> 'rows') r),
          'LOP784A', '784: lớp có em lệch');
select is((select string_agg(r ->> 'code', ',' order by r ->> 'code') from jsonb_array_elements(app.list_classes('{"schedule_off": false}') -> 'rows') r where r ->> 'code' like 'LOP784%'),
          'LOP784B', '784: lớp không có em lệch (cờ đã gỡ không tính)');
select is((select (r ->> 'schedule_off_count')::int from jsonb_array_elements(app.list_classes('{"schedule_off": true}') -> 'rows') r where r ->> 'code' = 'LOP784A'),
          1, '784: cột «Em lệch lịch» đếm đúng một em');
select is((select (r ->> 'schedule_off_count')::int from jsonb_array_elements(app.list_classes('{}') -> 'rows') r where r ->> 'code' = 'LOP784B'),
          0, '784: lớp có cờ đã gỡ đếm 0');
select is((app.class_group_counts('{"schedule_off": true}', array['subject']) ->> 'total')::int, 1, '784: số đếm nhóm lớp cùng bộ lọc lệch');
reset role;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
set local role authenticated;
select is((app.enrollment_list('{"q": "GD784", "schedule_off": true}') ->> 'total')::int, 0, '784: cơ sở khác không thấy ghi danh lệch của CS1');
reset role;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.enrollment_list('{"schedule_off": true}')$$), 'HMT_KHONG_CO_QUYEN', '784: giáo viên không đọc được danh sách ghi danh (R-GV-13)');
reset role;

select * from finish();
rollback;
