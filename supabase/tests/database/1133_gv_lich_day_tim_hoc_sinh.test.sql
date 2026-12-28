-- Migration 1133 (Chat 22:51 28/12): Lịch dạy cổng GV tìm buổi theo tên học sinh. Luật: R-GV-08 (chỉ buổi của mình), R-GV-13 (chỉ mã buổi).
-- Dữ liệu giả, dựng như bài 741.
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
insert into u (key) values ('bm1'), ('cskh1'), ('gv1'), ('gv2'), ('norole');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@n1133.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@n1133.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('bm1', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER')) as v (key, role) on v.key = u.key;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.fut() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.mkclass(p_key text, p_teacher text, p_start text, p_end text) returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', pg_temp.fut(), 'total_sessions', 2,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', p_start, 'end_time', p_end, 'repeat_weeks', 1,
                                                  'first_date', pg_temp.fut(), 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSN11330' || p_n $$;
create function pg_temp.mke(p_n integer) returns uuid language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDN1133' || p_n, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  return v_id;
end $$;
-- Các buổi của một lớp (mảng mã buổi, như màn gửi lên).
create function pg_temp.ids(p_key text) returns uuid[] language sql stable security definer as $$
  select array_agg(id order by session_date, id) from app.class_session where class_id = pg_temp.c(p_key) $$;
create function pg_temp.find(p_ids uuid[], p_q text) returns integer language sql stable as $$
  select cardinality(app.teacher_sessions_by_student(p_ids, p_q)) $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHN113301', 'Phụ huynh giả N1133', '0900113301', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id) values
  ('HSN113301', (select id from app.parent where code = 'PHN113301'), 'Đặng Thị Ánh Giả', 2012, pg_temp.cs('CS1')),
  ('HSN113302', (select id from app.parent where code = 'PHN113301'), 'Lê Văn Bình Giả', 2012, pg_temp.cs('CS1'))$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('f', 'gv1', '18:00', '19:30');   -- lớp của gv1, có em Ánh
select pg_temp.mkclass('g', 'gv2', '18:00', '19:30');   -- lớp của gv2, có em Bình
create temp table en (n integer primary key, id uuid);
grant all on en to public;
select pg_temp.sudo($$insert into en select n, pg_temp.mke(n) from generate_series(1, 2) n$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class((select id from en where n = 1), pg_temp.c('f'), pg_temp.fut());
select app.assign_enrollment_class((select id from en where n = 2), pg_temp.c('g'), pg_temp.fut());

-- ================= Chữ ký, quyền =================
select is(has_function_privilege('anon', 'app.teacher_sessions_by_student(uuid[],text)', 'execute'), false, 'Chặn: người chưa đăng nhập không gọi được');
select is(has_function_privilege('authenticated', 'app.teacher_sessions_by_student(uuid[],text)', 'execute'), true, 'Người đăng nhập gọi được (quyền kiểm bên trong)');
select pg_temp.claims(pg_temp.uid('norole'), 'aal1');
select is(pg_temp.err($$select app.teacher_sessions_by_student(pg_temp.ids('f'), 'anh')$$), 'HMT_KHONG_CO_QUYEN',
  'Chặn: tài khoản không có quyền xem buổi dạy không gọi được');

-- ================= Tìm theo tên trong buổi của mình =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.find(pg_temp.ids('f'), 'Ánh'), cardinality(pg_temp.ids('f')), 'Tìm «Ánh»: mọi buổi của lớp có em Ánh');
select is(pg_temp.find(pg_temp.ids('f'), 'dang thi anh'), cardinality(pg_temp.ids('f')), 'Tìm bỏ dấu, chữ thường: «dang thi anh» khớp «Đặng Thị Ánh»');
select is(pg_temp.find(pg_temp.ids('f'), '  ĐẶNG  '), cardinality(pg_temp.ids('f')), 'Tìm chữ hoa, có khoảng trắng hai đầu vẫn khớp');
select is(pg_temp.find(pg_temp.ids('f'), 'Bình'), 0, 'Tên em không học lớp này: không buổi nào');
select is(pg_temp.find(pg_temp.ids('f'), ''), 0, 'Chữ tìm trống: mảng rỗng');
select is(pg_temp.find(pg_temp.ids('f'), '%'), 0, 'Ký tự % không thành ký tự đại diện');
select is(pg_temp.find(null, 'anh'), 0, 'Không gửi buổi nào: mảng rỗng');
select is(pg_temp.err($$select app.teacher_sessions_by_student(array(select gen_random_uuid() from generate_series(1, 101)), 'anh')$$),
  'HMT_THAM_SO_SAI', 'Chặn: quá một trang buổi trong một lần tìm');

-- ================= R-GV-08: giáo viên lớp khác không dò được tên =================
select is(pg_temp.find(pg_temp.ids('g'), 'Bình'), 0, 'Chặn: gv1 gửi buổi của lớp gv2 dò tên «Bình» thì không thấy gì (R-GV-08)');
select is(pg_temp.find(pg_temp.ids('f') || pg_temp.ids('g'), 'Giả'), cardinality(pg_temp.ids('f')),
  'Gửi lẫn buổi lớp khác: chỉ trả buổi của mình');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.find(pg_temp.ids('f'), 'Ánh'), 0, 'Chặn: gv2 không dò được em Ánh ở lớp gv1');
select is(pg_temp.find(pg_temp.ids('g'), 'binh'), cardinality(pg_temp.ids('g')), 'gv2 tìm được em Bình ở lớp của mình');

-- ================= Buổi đã có dòng điểm danh: theo danh sách của buổi, không theo lớp =================
-- Buổi đầu của lớp f có dòng điểm danh của riêng em Bình (dựng tay): buổi đó tìm theo Bình, các buổi còn lại theo em đang xếp lớp.
select pg_temp.sudo($$delete from app.session_attendance where session_id = (pg_temp.ids('f'))[1]$$);
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id)
  values ((pg_temp.ids('f'))[1], pg_temp.c('f'), pg_temp.cs('CS1'), pg_temp.st(2))$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(app.teacher_sessions_by_student(pg_temp.ids('f'), 'binh'), array[(pg_temp.ids('f'))[1]],
  'Buổi có dòng điểm danh: khớp em trong danh sách buổi');
select is(pg_temp.find(pg_temp.ids('f'), 'anh'), cardinality(pg_temp.ids('f')) - 1,
  'Buổi có dòng điểm danh không có em Ánh thì không khớp Ánh dù em đang xếp lớp');

select * from finish();
rollback;
