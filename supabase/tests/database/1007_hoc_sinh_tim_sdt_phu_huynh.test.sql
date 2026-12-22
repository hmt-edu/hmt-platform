-- Migration 1007 (Ra soát 02:59 23/12): danh sách Học sinh tìm được bằng SĐT 1, SĐT 2 của phụ huynh, gõ có dấu cách vẫn ra.
-- Giáo viên (DUOC_PHAN_CONG) không tìm theo SĐT phụ huynh (R-GV-13). Số đếm Group By khớp danh sách. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1007.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1007.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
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
    from jsonb_array_elements(app.list_students(p_filters) -> 'rows') r where r ->> 'code' like 'HST1007%' $$;
grant execute on all functions in schema pg_temp to public;

-- Phụ huynh A: SĐT 1 0900100701, SĐT 2 0900100702; con HST1007A (không mã cũ, như em tạo trên hệ thống mới hoặc em CS5).
-- Phụ huynh B: SĐT 0900100703; con HST1007B.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, phone_2, branch_id) values
  ('PHT1007A', 'Phụ huynh giả 1007 A', '0900100701', '0900100702', pg_temp.cs('CS1')),
  ('PHT1007B', 'Phụ huynh giả 1007 B', '0900100703', null, pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id) values
  ('HST1007A', (select id from app.parent where code = 'PHT1007A'), 'Em giả 1007 A', 2014, pg_temp.cs('CS1')),
  ('HST1007B', (select id from app.parent where code = 'PHT1007B'), 'Em giả 1007 B', 2014, pg_temp.cs('CS1'))$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.codes('{"search": "0900100701"}'), '["HST1007A"]'::jsonb, 'Đúng: tìm bằng SĐT 1 của phụ huynh ra em (em không có mã cũ)');
select is(pg_temp.codes('{"search": "0900100702"}'), '["HST1007A"]'::jsonb, 'Đúng: tìm bằng SĐT 2 của phụ huynh ra em');
select is(pg_temp.codes('{"search": "900100701"}'), '["HST1007A"]'::jsonb, 'Đúng: gõ 9 số (bỏ số 0 đầu) vẫn ra');
select is(pg_temp.codes('{"search": "0900 100 701"}'), '["HST1007A"]'::jsonb, 'Đúng: gõ có dấu cách vẫn ra');
select is(pg_temp.codes('{"search": "0900.100-701"}'), '["HST1007A"]'::jsonb, 'Đúng: gõ có dấu chấm, gạch vẫn ra');
select is(pg_temp.codes('{"search": "0900100703"}'), '["HST1007B"]'::jsonb, 'Chặn: SĐT phụ huynh B chỉ ra con của B');
select is(pg_temp.codes('{"search": "0900100799"}'), '[]'::jsonb, 'Chặn: số không của phụ huynh nào thì không ra em nào');
select is(pg_temp.codes('{"search": "Phụ huynh giả 1007 A"}'), '[]'::jsonb, 'Chặn: tên phụ huynh không khớp học sinh (chỉ SĐT mới tìm qua phụ huynh)');
select is(pg_temp.codes('{"search": "em gia 1007"}'), '["HST1007A", "HST1007B"]'::jsonb, 'Đúng: tìm theo tên em như cũ');
-- Group By đếm cùng bộ lọc.
select is((app.student_group_counts('{"search": "0900 100 702"}', array['branch']) ->> 'total')::int,
          (app.list_students('{"search": "0900 100 702"}') ->> 'total')::int, 'Đúng: Group By đếm khớp danh sách khi tìm bằng SĐT phụ huynh');
select ok((app.student_group_counts('{"search": "0900100702"}', array['branch']) ->> 'total')::int >= 1, 'Đúng: Group By đếm được em tìm bằng SĐT 2');

-- Giáo viên được phân công lớp có em A: tìm theo tên ra, theo SĐT phụ huynh không ra (R-GV-13).
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
create temp table cl as
select (app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
          'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', current_date + 7, 'total_sessions', 2,
          'slots', jsonb_build_array(jsonb_build_object('weekday', extract(isodow from current_date + 7)::int, 'start_time', '18:00', 'end_time', '19:30',
                                                        'repeat_weeks', 1, 'first_date', current_date + 7, 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid as id;
select app.transition_class((select id from cl), 'DA_TRINH');
select app.transition_class((select id from cl), 'DA_XAC_NHAN');
select app.transition_class((select id from cl), 'DA_DUYET');
reset role;
insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
select 'GDT1007A', s.id, s.parent_id, s.branch_id, 'TOAN' from app.student s where s.code = 'HST1007A';
select app.add_opening_hours((select id from app.enrollment where code = 'GDT1007A'), 10, 'DOT-T1007');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class((select id from app.enrollment where code = 'GDT1007A'), (select id from cl), current_date + 7);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.codes('{"search": "em gia 1007"}'), '["HST1007A"]'::jsonb, 'Đúng: giáo viên tìm theo tên thấy em trong lớp mình');
select is(pg_temp.codes('{"search": "0900100701"}'), '[]'::jsonb, 'Chặn: giáo viên không tìm học sinh theo SĐT phụ huynh (R-GV-13)');
select is((app.student_group_counts('{"search": "0900100701"}', array['branch']) ->> 'total')::int, 0,
          'Chặn: Group By của giáo viên cũng không đếm theo SĐT phụ huynh');

-- Hàm phụ không mở cho API.
select is(pg_temp.err($$select app.search_phone_digits('0900100701')$$), '42501', 'Chặn: người dùng không gọi thẳng app.search_phone_digits');
reset role;
select is(app.search_phone_digits('0900 100.701'), '0900100701', 'Đúng: chữ tìm dạng số điện thoại trả riêng chữ số');
select is(app.search_phone_digits('HS003144'), null, 'Chặn: chữ tìm có chữ cái không coi là số điện thoại');
select is(app.search_phone_digits('  '), null, 'Chặn: chữ tìm trống trả null');

select * from finish();
rollback;
