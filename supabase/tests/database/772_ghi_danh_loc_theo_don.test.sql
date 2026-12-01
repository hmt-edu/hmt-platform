-- Migration 772: bộ lọc order_id của app.enrollment_list và app.enrollment_group_counts (ô «Ghi danh» ở Phiếu thu, Đơn hàng).
-- Luật: R-GD-01 (ghi danh nối với dòng đơn), phạm vi cơ sở, R-GV-13. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@gd772.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@gd772.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key = 'cskh5' then 'CS5' else 'CS1' end), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case u.key when 'admin' then 'ADMIN' when 'cskh1' then 'CSKH' when 'cskh5' then 'CSKH' when 'sales1' then 'SALES' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
grant execute on all functions in schema pg_temp to public;

-- Hồ sơ giả: phụ huynh, 4 học sinh CS1 và 1 học sinh CS5.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values
  ('PHG772A', 'Phụ huynh giả 772 A', '0900772001', pg_temp.cs('CS1')), ('PHG772B', 'Phụ huynh giả 772 B', '0900772002', pg_temp.cs('CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSG772' || n, (select id from app.parent where code = 'PHG772A'), 'Em giả 772 ' || chr(64 + n), 2012, pg_temp.cs('CS1') from generate_series(1, 4) n$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HSG7725', (select id from app.parent where code = 'PHG772B'), 'Em giả 772 E', 2012, pg_temp.cs('CS5'))$$);


-- Ghi danh: A, B của đơn 1 (Chờ xếp lớp, Đang học), C của đơn 2, D không có đơn; E của đơn 1 nhưng ở CS5.
-- Bộ kiểm chỉ thử bộ lọc nên bỏ khoá ngoại order_id trong giao dịch (rollback cuối bài), khỏi dựng cơ hội và đơn.
select pg_temp.sudo('alter table app.enrollment drop constraint enrollment_order_id_fkey');
select pg_temp.sudo($$insert into app.enrollment (code, order_id, student_id, parent_id, branch_id, subject_code, delivery_mode_code, status_code, purchased_hours, gifted_hours)
  select v.code, v.ord::uuid, st.id, st.parent_id, st.branch_id, 'TOAN', 'OFF', v.status, 24, 0
    from (values ('GD772A', '00000000-0000-0000-0000-000000077201', 'HSG7721', 'CHO_XEP_LOP'),
                 ('GD772B', '00000000-0000-0000-0000-000000077201', 'HSG7722', 'DANG_HOC'),
                 ('GD772C', '00000000-0000-0000-0000-000000077202', 'HSG7723', 'CHO_XEP_LOP'),
                 ('GD772D', null, 'HSG7724', 'CHO_XEP_LOP'),
                 ('GD772E', '00000000-0000-0000-0000-000000077201', 'HSG7725', 'CHO_XEP_LOP')) v (code, ord, student, status)
    join app.student st on st.code = v.student$$);

select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is((app.enrollment_list('{"order_id": "00000000-0000-0000-0000-000000077201"}') ->> 'total')::int, 2, '772: lọc theo đơn chỉ ra ghi danh của đơn đó trong cơ sở mình');
select is((select string_agg(r ->> 'code', ',' order by r ->> 'code') from jsonb_array_elements(app.enrollment_list('{"order_id": "00000000-0000-0000-0000-000000077201"}') -> 'rows') r),
          'GD772A,GD772B', '772: đúng hai ghi danh, không lẫn đơn khác, ghi danh không có đơn, cơ sở khác');
select is((app.enrollment_list('{"order_id": "00000000-0000-0000-0000-000000077201", "status": ["DANG_HOC"]}') ->> 'total')::int, 1, '772: lọc theo đơn VÀ tình trạng');
select is((app.enrollment_list('{"q": "GD772", "order_id": ""}') ->> 'total')::int, 4, '772: order_id rỗng thì không lọc theo đơn');
select is((app.enrollment_list('{"order_id": "00000000-0000-0000-0000-000000077299"}') ->> 'total')::int, 0, '772: đơn không có ghi danh trả 0');
select is((app.enrollment_group_counts('{"order_id": "00000000-0000-0000-0000-000000077201"}', array['status']) ->> 'total')::int, 2, '772: số đếm theo nhóm cùng bộ lọc đơn');
reset role;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
set local role authenticated;
select is((app.enrollment_list('{"order_id": "00000000-0000-0000-0000-000000077201"}') ->> 'total')::int, 1, '772: cơ sở khác chỉ thấy ghi danh của cơ sở mình');
reset role;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.enrollment_list('{"order_id": "00000000-0000-0000-0000-000000077201"}')$$), 'HMT_KHONG_CO_QUYEN', '772: giáo viên không đọc được (R-GV-13)');
reset role;

select * from finish();
rollback;
