-- Migration 1014 (R-GV-13): giáo viên không dò được SĐT phụ huynh qua mã cũ lớp riêng ở «Lớp của tôi»; các hàm buổi, điểm danh chặn giáo viên.
-- Dữ liệu giả. Dựng lớp như bài 1011.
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
insert into u (key) values ('bm1'), ('gv1'), ('sales1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1014.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1014.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('bm1', 'BRANCH_MANAGER'), ('gv1', 'TEACHER'), ('sales1', 'SALES')) v(key, role) on v.key = u.key;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.d() returns date language sql stable as $$ select app.vn_today() + 7 $$;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) values ('VAN_HANH_LOP', pg_temp.cs('CS1'), true)
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Dựng lớp bằng một người (mig 973): cho phép tự duyệt.
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'class_self_approval_allowed'$$);
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
create temp table cl as
select (app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
          'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', pg_temp.d(), 'total_sessions', 2,
          'slots', jsonb_build_array(jsonb_build_object('weekday', extract(isodow from pg_temp.d())::int, 'start_time', '18:00', 'end_time', '19:30',
                                                        'repeat_weeks', 1, 'first_date', pg_temp.d(), 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid as id;
grant select on cl to public;
select app.transition_class((select id from cl), 'DA_TRINH');
select app.transition_class((select id from cl), 'DA_XAC_NHAN');
select app.transition_class((select id from cl), 'DA_DUYET');
reset role;
-- Mã cũ lớp riêng nạp từ Sheet (số giả): search_text của lớp có SĐT này.
update app.class set legacy_ref = 'LR-0900101401|Em giả 1014|2014-01-02-TOAN' where id = (select id from cl);
create function pg_temp.code() returns text language sql stable security definer as $$ select code from app.class where id = (select id from cl) $$;
create function pg_temp.mine(p_search text) returns integer language sql as $$
  select count(*)::int from jsonb_array_elements(app.teacher_my_classes(p_search => p_search) -> 'rows') r where r ->> 'class_id' = (select id::text from cl) $$;
grant execute on all functions in schema pg_temp to public;
select ok((select search_text from app.class where id = (select id from cl)) like '%0900101401%', 'Dựng: search_text của lớp có SĐT trong mã cũ');

set local role authenticated;
-- ---- Giáo viên dạy lớp: «Lớp của tôi» ----
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.mine(null), 1, 'Đúng: giáo viên thấy lớp mình dạy');
select is(pg_temp.mine(pg_temp.code()), 1, 'Đúng: giáo viên tìm lớp theo mã lớp');
select is(pg_temp.mine('0900101401'), 0, 'Chặn: giáo viên gõ SĐT phụ huynh (trong mã cũ lớp riêng) không ra lớp');
select is(pg_temp.mine('2014-01-02'), 0, 'Chặn: giáo viên không tìm lớp theo mã cũ');
-- ---- Giáo viên không gọi được các hàm buổi, điểm danh (app.session_read_scope chặn phạm vi được phân công) ----
select is(pg_temp.err($$select app.session_list('{"q": "0900101401"}')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không gọi danh sách buổi');
select is(pg_temp.err($$select app.session_pending_list('{"q": "0900101401"}')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không gọi danh sách buổi chờ');
select is(pg_temp.err($$select app.attendance_board('{"q": "0900101401"}')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không gọi bảng điểm danh');

-- ---- Sale (phạm vi cơ sở, có Phụ huynh · Xem): danh sách buổi không đổi, tìm được theo mã lớp ----
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select ok((app.session_list(jsonb_build_object('q', pg_temp.code(), 'class_id', (select id from cl))) ->> 'total')::int >= 1,
          'Đúng: Sale tìm buổi theo mã lớp như cũ');

select * from finish();
rollback;
