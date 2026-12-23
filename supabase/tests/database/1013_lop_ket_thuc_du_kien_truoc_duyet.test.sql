-- Mig 1013 (Soi UX Đào tạo dòng 109): hồ sơ lớp chưa sinh buổi (Nháp, Đã trình…) có «Kết thúc dự kiến» tính từ Time Table, như xem trước. Setup chép từ 139; dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@dkt.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@dkt.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Q-198: đặt rõ nhánh Bật (không dựa vào mặc định): Done cần nhận xét, điểm.
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'session_done_requires_review'$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
-- Thứ Hai 4 tuần trước (buổi quá khứ để Done được) và thứ Hai 2 tuần sau (buổi tương lai).
create function pg_temp.past() returns date language sql stable as $$ select (date_trunc('week', current_date) - interval '28 days')::date $$;
create function pg_temp.fut() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.slots() returns jsonb language sql stable as $$
  select jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                              'first_date', pg_temp.fut(), 'teacher_id', pg_temp.uid('gv1'))) $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp Toán Nháp, 6 buổi, thứ Hai hằng tuần từ thứ Hai 2 tuần sau.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
insert into cl select 'n', (app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN',
  'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', pg_temp.fut(), 'total_sessions', 6,
  'slots', pg_temp.slots())) ->> 'id')::uuid;
select is((select status_code from app.class where id = pg_temp.c('n')), 'NHAP', 'Lớp mới ở Nháp');
select is((select count(*)::int from app.class_session where class_id = pg_temp.c('n')), 0, 'Lớp Nháp chưa sinh buổi');
-- Được: hồ sơ lớp có ngày kết thúc dự kiến, trùng xem trước lúc tạo.
select isnt((app.get_class_record(pg_temp.c('n')) ->> 'expected_end_date'), null, '1013: lớp Nháp có Time Table thì có Kết thúc dự kiến');
select is((app.get_class_record(pg_temp.c('n')) ->> 'expected_end_date')::date,
          app.preview_class_end_date(pg_temp.cs('CS1'), pg_temp.fut(), 6, pg_temp.slots()),
          '1013: Kết thúc dự kiến trùng với xem trước lúc tạo lớp');
-- Không ghi vào bảng (chỉ đọc).
select is((select expected_end_date from app.class where id = pg_temp.c('n')), null::date, '1013: không ghi ngày vào bảng lớp');
-- Đã sinh buổi (duyệt) thì dùng ngày đã lưu như cũ.
select app.transition_class(pg_temp.c('n'), 'DA_TRINH');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.transition_class(pg_temp.c('n'), 'DA_XAC_NHAN');
select app.transition_class(pg_temp.c('n'), 'DA_DUYET');
select is((app.get_class_record(pg_temp.c('n')) ->> 'expected_end_date')::date, (select expected_end_date from app.class where id = pg_temp.c('n')),
          '1013: lớp đã có buổi dùng ngày kết thúc đã lưu');
-- Hàm trong không gọi thẳng được.
select ok(not has_function_privilege('authenticated', 'app.class_projected_end_date(app.class)', 'execute'), '1013 chặn: người dùng không gọi thẳng hàm trong');

select * from finish();
rollback;
