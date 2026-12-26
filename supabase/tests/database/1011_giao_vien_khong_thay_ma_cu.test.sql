-- Migration 1011 (R-GV-13): giáo viên, trợ giảng (DUOC_PHAN_CONG) nhận mã cũ đã cắt phần cá nhân và không tìm theo mã cũ.
-- Mã cũ nạp từ Sheet có SĐT phụ huynh (học sinh «SĐT|tên|ngày sinh», lớp riêng «LR-SĐT|tên|ngày sinh-môn»). Dữ liệu giả.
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('cskh1'), ('gv1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1011.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1011.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'), ('gv1', 'TEACHER')) v(key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) values ('VAN_HANH_LOP', pg_temp.cs('CS1'), true)
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Bài này dựng lớp bằng một người (mig 973): cho phép tự duyệt.
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'class_self_approval_allowed'$$);
-- Học sinh tìm theo số giả: chữ tìm đặt riêng cho bài, không trùng dữ liệu mẫu.
create function pg_temp.codes(p_filters jsonb) returns jsonb language sql as $$
  select coalesce(jsonb_agg(r ->> 'code' order by r ->> 'code'), '[]'::jsonb)
    from jsonb_array_elements(app.list_students(p_filters) -> 'rows') r where r ->> 'code' like 'HST1011%' $$;
grant execute on all functions in schema pg_temp to public;

-- Hàm đọc lớp tạo trước bảng cl: tắt kiểm thân hàm lúc tạo.
set local check_function_bodies = off;
create function pg_temp.class_codes(p_filters jsonb) returns jsonb language sql as $$
  select coalesce(jsonb_agg(r ->> 'code' order by r ->> 'code'), '[]'::jsonb)
    from jsonb_array_elements(app.list_classes(p_filters) -> 'rows') r where r ->> 'id' = (select id::text from cl) $$;
create function pg_temp.st_ref() returns text language sql as $$
  select r ->> 'legacy_ref' from jsonb_array_elements(app.list_students('{"search": "em gia 1011"}') -> 'rows') r where r ->> 'code' = 'HST1011A' $$;
create function pg_temp.cl_ref() returns text language sql as $$
  select r ->> 'legacy_ref' from jsonb_array_elements(app.list_classes('{}') -> 'rows') r where r ->> 'id' = (select id::text from cl) $$;

reset check_function_bodies;
grant execute on all functions in schema pg_temp to public;

-- Luật cắt mã cũ (cùng luật maCuHienThi ở giao diện).
select is(app.legacy_ref_safe('0900101101|Em giả|2014-01-02'), null, 'Đúng: mã cũ học sinh «SĐT|tên|ngày sinh» cắt hết');
select is(app.legacy_ref_safe('LR-0900101101|Em giả|2014-01-02-TOAN'), 'LR', 'Đúng: mã cũ lớp riêng chỉ giữ tiền tố LR');
select is(app.legacy_ref_safe('8H2'), '8H2', 'Đúng: mã lớp chung là mã thật, giữ nguyên');
select is(app.legacy_ref_safe('0900101101'), null, 'Đúng: mã cũ là SĐT cắt hết');
select is(app.legacy_ref_safe('20140102'), null, 'Đúng: dãy 8 số liền (ngày sinh viết liền) cắt hết');
select is(app.legacy_ref_safe('  '), null, 'Đúng: mã cũ trống trả null');

select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values
  ('PHT1011A', 'Phụ huynh giả 1011 A', '0900101101', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id, legacy_ref) values
  ('HST1011A', (select id from app.parent where code = 'PHT1011A'), 'Em giả 1011 A', 2014, pg_temp.cs('CS1'), '0900101101|Em giả 1011 A|2014-01-02')$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
create temp table cl as
select (app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
          'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', current_date + 7, 'total_sessions', 2,
          'slots', jsonb_build_array(jsonb_build_object('weekday', extract(isodow from current_date + 7)::int, 'start_time', '18:00', 'end_time', '19:30',
                                                        'repeat_weeks', 1, 'first_date', current_date + 7, 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid as id;
grant select on cl to public;
select app.transition_class((select id from cl), 'DA_TRINH');
select app.transition_class((select id from cl), 'DA_XAC_NHAN');
select app.transition_class((select id from cl), 'DA_DUYET');
reset role;
update app.class set legacy_ref = 'LR-0900101101|Em giả 1011 A|2014-01-02-TOAN' where id = (select id from cl);
insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
select 'GDT1011A', s.id, s.parent_id, s.branch_id, 'TOAN' from app.student s where s.code = 'HST1011A';
select app.add_opening_hours((select id from app.enrollment where code = 'GDT1011A'), 10, 'DOT-T1011');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class((select id from app.enrollment where code = 'GDT1011A'), (select id from cl), current_date + 7);

-- CSKH (phạm vi cơ sở): mig 1115 (Chat 18:33 25/12) che mã cũ với mọi người không phải Quản trị; vẫn tìm được theo mã cũ.
select is(pg_temp.st_ref(), null, 'Mig 1115: CSKH không còn nhận mã cũ học sinh có SĐT, tên, ngày sinh');
select is(pg_temp.codes('{"search": "2014-01-02"}'), '["HST1011A"]'::jsonb, 'Đúng: CSKH vẫn tìm được học sinh theo mã cũ');

-- Giáo viên được phân công lớp có em: thấy em, lớp nhưng không thấy, không dò được SĐT trong mã cũ (R-GV-13).
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.codes('{"search": "em gia 1011"}'), '["HST1011A"]'::jsonb, 'Đúng: giáo viên tìm theo tên thấy em trong lớp mình');
select is(pg_temp.codes('{"search": "HST1011A"}'), '["HST1011A"]'::jsonb, 'Đúng: giáo viên tìm theo mã học sinh thấy em');
select is(pg_temp.st_ref(), null, 'Chặn: danh sách học sinh của giáo viên không có mã cũ chứa SĐT');
select is(app.get_student_record((select id from app.student where code = 'HST1011A')) ->> 'legacy_ref', null,
          'Chặn: hồ sơ học sinh của giáo viên không có mã cũ chứa SĐT');
select is(pg_temp.codes('{"search": "0900101101"}'), '[]'::jsonb, 'Chặn: giáo viên gõ SĐT phụ huynh (nằm trong mã cũ) không ra em');
select is(pg_temp.codes('{"search": "2014-01-02"}'), '[]'::jsonb, 'Chặn: giáo viên không tìm học sinh theo mã cũ');
select is((app.student_group_counts('{"search": "0900101101"}', array['branch']) ->> 'total')::int, 0,
          'Chặn: Group By của giáo viên không đếm theo SĐT trong mã cũ');
select is(pg_temp.cl_ref(), 'LR', 'Chặn: danh sách lớp của giáo viên chỉ có tiền tố LR của mã cũ');
select is(app.get_class_record((select id from cl)) ->> 'legacy_ref', 'LR', 'Chặn: hồ sơ lớp của giáo viên chỉ có tiền tố LR của mã cũ');
select is(pg_temp.class_codes('{"search": "0900101101"}'), '[]'::jsonb, 'Chặn: giáo viên gõ SĐT không ra lớp riêng theo mã cũ');
select is((app.class_group_counts('{"search": "0900101101"}', array['subject']) ->> 'total')::int, 0,
          'Chặn: Group By lớp của giáo viên không đếm theo SĐT trong mã cũ');
select is(jsonb_array_length(pg_temp.class_codes(jsonb_build_object('search', (select c.code from app.class c where c.id = (select id from cl))))), 1, 'Đúng: giáo viên tìm lớp theo mã lớp');

-- Hàm cắt không mở cho API.
select is(pg_temp.err($$select app.legacy_ref_safe('8H2')$$), '42501', 'Chặn: người dùng không gọi thẳng app.legacy_ref_safe');

select * from finish();
rollback;
