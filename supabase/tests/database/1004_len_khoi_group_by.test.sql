-- Migration 1004 (Soi UX Đào tạo dòng 78, KH-08 Lên khối): Group By Cơ sở, Khối hiện tại ở máy chủ (app.grade_promotion_group_counts)
-- và bộ lọc khối hiện tại (old_grade) của app.preview_grade_promotion. Luật: chỉ Admin; trường nhóm cho phép; số nhóm khớp danh sách.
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
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sales1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@lk1004.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@lk1004.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales1', 'SALES')) as v (key, role) on v.key = u.key;

-- Học sinh giả đang học: CS1 hai em khối 8, một em khối 9; CS2 một em khối 8. Mã chung tiền tố để lọc q.
insert into app.parent (code, full_name, phone, branch_id) values ('PHLK1004', 'Phụ huynh LK1004', '0991801004', (select id from app.branch where code = 'CS1'));
insert into app.student (code, parent_id, full_name, birth_year, branch_id, grade)
select c.code, (select id from app.parent where code = 'PHLK1004'), c.name, 2012, (select id from app.branch where code = c.branch), c.grade
  from (values ('HS981001', 'Em LK A', 8, 'CS1'), ('HS981002', 'Em LK B', 8, 'CS1'), ('HS981003', 'Em LK C', 9, 'CS1'), ('HS981004', 'Em LK D', 8, 'CS2'))
       as c (code, name, grade, branch);
insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, status_code)
select 'GDLK1004' || right(s.code, 1), s.id, s.parent_id, s.branch_id, 'TOAN', 'DANG_HOC' from app.student s where s.code like 'HS98100%';

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;

create temp table g1 as select app.grade_promotion_group_counts('{"q":"HS98100"}'::jsonb, array['old_grade']) as r;
select is((select r ->> 'total' from g1), '4', '1004: nhóm theo khối: tổng bằng số em đủ điều kiện của bộ lọc');
select is((select jsonb_agg(jsonb_build_array(x ->> 'l1', (x ->> 'count')::int)) from g1, jsonb_array_elements(r -> 'groups') x),
          '[["Khối 8", 3], ["Khối 9", 1]]'::jsonb, '1004: nhóm theo khối: nhãn «Khối n», xếp theo khối, số đúng');
select is((select count(*)::int from jsonb_array_elements((app.grade_promotion_group_counts('{"q":"HS98100"}'::jsonb, array['branch', 'old_grade'])) -> 'groups')),
          3, '1004: hai cấp cơ sở › khối: CS1 khối 8, CS1 khối 9, CS2 khối 8');
select is((select x ->> 'l1' from jsonb_array_elements((app.grade_promotion_group_counts(
             jsonb_build_object('q', 'HS98100', 'branch_id', (select id from app.branch where code = 'CS2')), array['branch'])) -> 'groups') x),
          'CS2', '1004: bộ lọc cơ sở áp cho đếm nhóm; nhãn cơ sở là mã');
-- Mở nhóm: preview lọc theo old_grade khớp số đếm.
select is(app.preview_grade_promotion('{"q":"HS98100","old_grade":"8"}'::jsonb) ->> 'total', '3', '1004: xem trước lọc khối hiện tại 8: total khớp nhóm');
select is((select count(*)::int from jsonb_array_elements(app.preview_grade_promotion('{"q":"HS98100","old_grade":"9"}'::jsonb) -> 'rows')),
          1, '1004: xem trước lọc khối 9: một dòng');
select is((app.preview_grade_promotion('{"q":"HS98100","old_grade":"9"}'::jsonb) ->> 'eligible')::int
          = (app.preview_grade_promotion('{"q":"HS98100"}'::jsonb) ->> 'eligible')::int, true,
          '1004: lọc khối không đổi số tóm tắt (eligible) của phạm vi chạy');
select is(pg_temp.err($$select app.grade_promotion_group_counts('{}'::jsonb, array['full_name'])$$), 'HMT_NHOM_SAI', '1004: chặn: trường nhóm lạ');
select is(pg_temp.err($$select app.grade_promotion_group_counts('{}'::jsonb, array['branch', 'branch'])$$), 'HMT_NHOM_SAI', '1004: chặn: hai cấp trùng nhau');
reset role;

select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
set local role authenticated;
select isnt(pg_temp.err($$select app.grade_promotion_group_counts('{}'::jsonb, array['branch'])$$), null, '1004: chặn: không phải Admin không đếm nhóm được');
reset role;

select * from finish();
rollback;
