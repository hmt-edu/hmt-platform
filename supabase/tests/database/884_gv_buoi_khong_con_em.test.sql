-- S05 lớp không còn em để điểm danh (migration 884): app.teacher_attendance_sheet trả số em bị loại theo lý do ('excluded').
-- Luật: R-GIO-03 (em bị loại lúc chốt: hết giờ, bảo lưu…), R-GV-08 (chỉ người được phân công), R-GV-13 (chỉ số đếm, không tên em).
-- Anh Trường 09:14 15/12, Chat 09:30. Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1'), ('ta1'), ('gv2');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@s05x.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, case u.key when 'ta1' then 'Lê Thu Hà (giả)' else 'Giả ' || u.key end, u.key || '@s05x.hoamatoan.invalid',
       (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case u.key when 'admin' then 'ADMIN' when 'ta1' then 'TA' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp (tạo bằng hàm nghiệp vụ, bắt đầu 2 tuần sau để không sinh buổi trong quá khứ), rồi chèn buổi và dòng điểm danh thẳng bằng quyền cao.
create temp table cl (id uuid);
grant all on cl to public;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
insert into cl select (app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627',
  'subject_code', 'TOAN', 'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0,
  'start_date', (date_trunc('week', current_date) + interval '14 days')::date, 'total_sessions', 5,
  'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
     'first_date', (date_trunc('week', current_date) + interval '14 days')::date, 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid;
reset role;
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHS05X', 'Phụ huynh giả S05X', '0900105092', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSS05X' || n, (select id from app.parent where code = 'PHS05X'), 'Em giả S05X ' || n, 2012, (select id from app.branch where code = 'CS1') from generate_series(1, 3) n$$);
-- p_start, p_end: giờ buổi; ba buổi cùng ngày cùng người dạy nên để giờ khác nhau (808: tránh trùng giờ giáo viên).
create function pg_temp.mk(p_no integer, p_status text, p_type text, p_start time default '18:00', p_end time default '19:30') returns uuid language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, assistant_id, status_code, type_code)
  values ((select id from cl), (select id from app.branch where code = 'CS1'), p_no, current_date - 1, p_start, p_end, pg_temp.uid('gv1'), pg_temp.uid('ta1'), p_status, p_type)
  returning id into v_id;
  return v_id;
end $$;

create temp table se (key text primary key, id uuid);
grant all on se to public;
select pg_temp.sudo($$insert into se values ('chot', pg_temp.mk(101, 'DA_CHOT', 'CHINH')), ('het', pg_temp.mk(102, 'DA_CHOT', 'CHINH', '14:00', '15:30')),
  ('rong', pg_temp.mk(103, 'DA_CHOT', 'CHINH', '16:00', '17:30'))$$);
create function pg_temp.sid(p_key text) returns uuid language sql stable as $$ select id from se where key = p_key $$;
create function pg_temp.stid(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSS05X' || p_n $$;
-- Buổi «chot»: ba em đang học. Buổi «het»: ba em bị loại lúc chốt (em 1, 2 hết giờ; em 3 bảo lưu). Buổi «rong»: không dòng nào.
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id)
  select pg_temp.sid('chot'), (select id from cl), (select id from app.branch where code = 'CS1'), pg_temp.stid(n) from generate_series(1, 3) n$$);
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id, is_active, excluded_reason)
  select pg_temp.sid('het'), (select id from cl), (select id from app.branch where code = 'CS1'), pg_temp.stid(n), false,
         case when n = 3 then 'BAO_LUU' else 'HET_GIO' end from generate_series(1, 3) n$$);
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(jsonb_array_length(app.teacher_attendance_sheet(pg_temp.sid('het')) -> 'students'), 0,
  'R-GIO-03: em bị loại lúc chốt không nằm trong danh sách điểm danh');
select is(app.teacher_attendance_sheet(pg_temp.sid('het')) -> 'excluded',
  '[{"count": 1, "reason_code": "BAO_LUU"}, {"count": 2, "reason_code": "HET_GIO"}]'::jsonb,
  'R-GIO-03: giáo viên thấy số em bị loại theo từng lý do (hết giờ 2, bảo lưu 1)');
select ok(not (app.teacher_attendance_sheet(pg_temp.sid('het'))::text ~ 'Em giả S05X'),
  'R-GV-13: phần em bị loại chỉ có số đếm, không có tên em');
select is(app.teacher_attendance_sheet(pg_temp.sid('rong')) -> 'excluded', '[]'::jsonb,
  'Lớp chưa ai ghi danh: không có em bị loại (giao diện báo lớp chưa có học sinh)');
select is(app.teacher_attendance_sheet(pg_temp.sid('chot')) -> 'excluded', '[]'::jsonb, 'Buổi có đủ em: không có em bị loại');
select is(jsonb_array_length(app.teacher_attendance_sheet(pg_temp.sid('chot')) -> 'students'), 3, 'Buổi có đủ em: vẫn trả ba em như cũ');
-- Xuất báo cáo lớp (Chat 10:26): buổi không còn em nào thì không ghi cờ «đã xuất».
select is(pg_temp.err($$select app.mark_class_report_exported(pg_temp.sid('het'))$$), 'HMT_BUOI_KHONG_CO_HOC_SINH',
  'Mọi em bị loại: chặn ghi cờ đã xuất báo cáo lớp rỗng');
select is(pg_temp.err($$select app.mark_class_report_exported(pg_temp.sid('rong'))$$), 'HMT_BUOI_KHONG_CO_HOC_SINH',
  'Lớp chưa ai ghi danh: chặn ghi cờ đã xuất báo cáo lớp rỗng');
select is((app.mark_class_report_exported(pg_temp.sid('chot')) ->> 'export_count')::int, 1, 'Buổi có em: vẫn xuất và ghi cờ như cũ');
reset role;

-- Giáo viên khác: không đọc được, kể cả số em bị loại.
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.teacher_attendance_sheet(pg_temp.sid('het'))$$), 'HMT_KHONG_CO_QUYEN',
  'R-GV-08: giáo viên không được phân công không đọc được số em bị loại');
reset role;

select * from finish();
rollback;
