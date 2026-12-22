-- Migration 950 (Q-124): khối của học sinh tính từ năm sinh (app.student_grade), lọc khối bằng năm sinh, hàm đọc trả khối tính. Dữ liệu giả.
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
  return 'KHONG_LOI';
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.today() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1'), ('cskh1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@kt950.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@kt950.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case u.key when 'admin' then 'ADMIN' when 'gv1' then 'TEACHER' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable as $$ select id from app.branch where code = p_code $$;
create function pg_temp.y(p_grade integer) returns integer language sql stable security definer as $$
  select app.student_birth_year_for_grade(p_grade::smallint, (select id from app.branch where code = 'CS1')) $$;
grant execute on all functions in schema pg_temp to public;

-- ===== Công thức =====
select is(app.student_grade(pg_temp.y(1), pg_temp.cs('CS1')), 1::smallint, 'Khối 1: năm sinh = năm bắt đầu năm học − tuổi vào lớp 1');
select is(app.student_grade(pg_temp.y(12), pg_temp.cs('CS1')), 12::smallint, 'Khối 12');
select is(app.student_grade(pg_temp.y(1) + 1, pg_temp.cs('CS1')), null::smallint, 'Chưa vào lớp 1: không có khối');
select is(app.student_grade(pg_temp.y(12) - 1, pg_temp.cs('CS1')), null::smallint, 'Đã hết lớp 12: không có khối');
select is(pg_temp.y(1) - pg_temp.y(9), 8, 'Mỗi năm sinh sớm hơn một năm là cao hơn một khối');
select is(extract(year from app.school_year_start(pg_temp.cs('CS1')))::int - pg_temp.y(1), app.get_setting_int('school_entry_age', null)::int,
          'Tuổi vào lớp 1 đọc từ tham số school_entry_age');
select ok(pg_temp.y(8) = any (app.grade_birth_years(8::smallint)), 'Các năm sinh của một khối gồm năm sinh ở cơ sở');
select is(app.grade_birth_years(null), '{}'::integer[], 'Không chọn khối: mảng rỗng');
-- Luật quyền: hàm khối chỉ dùng trong hàm đọc.
select ok(not has_function_privilege('authenticated', 'app.student_grade(integer, uuid)', 'execute'), 'Chặn: người dùng không gọi thẳng hàm khối');

-- ===== Hàm đọc =====
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH950', 'Phụ huynh giả 950', '0900950001', (select id from app.branch where code = 'CS1'))$$);
-- Cột grade cũ ghi sai cố ý (3) để chắc hàm đọc không còn lấy cột này.
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, grade, branch_id) values
  ('HS9501', (select id from app.parent where code = 'PH950'), 'Em giả 950 A', pg_temp.y(8), 3, (select id from app.branch where code = 'CS1')),
  ('HS9502', (select id from app.parent where code = 'PH950'), 'Em giả 950 B', pg_temp.y(5), 3, (select id from app.branch where code = 'CS1')),
  ('HS9503', (select id from app.parent where code = 'PH950'), 'Em giả 950 C', 1990, 3, (select id from app.branch where code = 'CS1'))$$);

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is((select (r ->> 'grade')::int from jsonb_array_elements(app.list_students('{"search": "em gia 950"}'::jsonb) -> 'rows') r
            where r ->> 'code' = 'HS9501'), 8, 'Danh sách học sinh: khối tính từ năm sinh, không lấy cột cũ');
select is((app.list_students('{"search": "em gia 950", "grade": "8"}'::jsonb) ->> 'total')::int, 1, 'Lọc khối 8: đúng một em');
select is((select r ->> 'code' from jsonb_array_elements(app.list_students('{"search": "em gia 950", "grade": "5"}'::jsonb) -> 'rows') r), 'HS9502',
          'Lọc khối 5: đúng em sinh năm của khối 5');
select is((app.list_students('{"search": "em gia 950", "grade": "3"}'::jsonb) ->> 'total')::int, 0, 'Lọc khối 3: cột cũ không còn tính');
select is((select (g ->> 'count')::int from jsonb_array_elements(app.student_group_counts('{"search": "em gia 950"}'::jsonb, array['grade']) -> 'groups') g
            where g ->> 'k1' = '8'), 1, 'Group By khối: nhóm khối 8 có một em');
select is((select (g ->> 'count')::int from jsonb_array_elements(app.student_group_counts('{"search": "em gia 950"}'::jsonb, array['grade']) -> 'groups') g
            where g ->> 'l1' = 'Chưa có'), 1, 'Group By khối: em đã hết lớp 12 vào nhóm «Chưa có»');
select is((app.student_group_counts('{"search": "em gia 950", "grade": "8"}'::jsonb, array['grade']) ->> 'total')::int,
          (app.list_students('{"search": "em gia 950", "grade": "8"}'::jsonb) ->> 'total')::int, 'Số đếm khớp danh sách khi lọc khối');
select is((app.get_student_record((select id from app.student where code = 'HS9502')) ->> 'grade')::int, 5,
          'Hồ sơ học sinh: khối tính từ năm sinh');
select is((select (c ->> 'grade')::int from jsonb_array_elements(app.get_parent_record((select id from app.parent where code = 'PH950')) -> 'children') c
            where c ->> 'code' = 'HS9501'), 8, 'Hồ sơ phụ huynh: danh sách con có khối tính');
reset role;

-- Tester 16:07: hàm trả nhiều dòng tính khối bằng năm gốc mỗi cơ sở (app.grade_base_map, app.grade_of); phải ra cùng khối với
-- app.student_grade ở mọi cơ sở, mọi năm sinh quanh khoảng 1..12 (cả hai mép ngoài).
select is((select count(*)::int
             from app.branch b, generate_series(0, 20) d -- allow-number: dải năm sinh thử, phủ cả ngoài 1..12
            where app.grade_of((app.grade_base_map() ->> b.id::text)::int,
                               app.student_birth_year_for_grade(1::smallint, b.id) - d + 1)
                  is distinct from app.student_grade(app.student_birth_year_for_grade(1::smallint, b.id) - d + 1, b.id)),
          0, 'Năm gốc khối (tính một lần mỗi cơ sở) ra cùng khối với app.student_grade');
select ok(not has_function_privilege('authenticated', 'app.grade_base_map()', 'execute')
          and not has_function_privilege('authenticated', 'app.grade_of(integer, integer)', 'execute'),
          'Chặn: người dùng không gọi thẳng hàm năm gốc khối');

select * from finish();
rollback;
