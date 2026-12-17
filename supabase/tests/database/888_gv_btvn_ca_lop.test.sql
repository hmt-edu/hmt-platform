-- pgTAP mig 888 (Chat 02:00 16/12, anh chốt 00:17): bước Chấm BTVN cũ liệt kê cả lớp, em vắng hôm nay đặt sẵn Nộp sau, chấm được cả khi chưa điểm danh.
-- Dựng dữ liệu như bài 121 (dữ liệu giả).
-- Luật: R-GV-10, R-GV-11 (thang 10, mig 875), R-GV-12, R-GV-08, R-GV-13, R-GIO-06. Dữ liệu giả; ngày tính từ hôm nay.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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
create function pg_temp.mkclass(p_key text, p_type text, p_first date, p_total integer, p_teacher text default 'gv1') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', p_type, 'level_code', case when p_type = 'LR' then null else 'A' end, 'max_students', 0, 'start_date', p_first,
    'total_sessions', p_total,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
-- Buổi thứ n (theo ngày) của lớp.
create function pg_temp.s(p_key text, p_n integer) returns uuid language sql stable security definer as $$
  select id from app.class_session where class_id = pg_temp.c(p_key) and session_no = p_n and status_code not in ('HUY_KHONG_PHI', 'DA_THAY') $$;
create temp table en (key text primary key, id uuid);
grant all on en to public;
create function pg_temp.e(p_key text) returns uuid language sql stable as $$ select id from en where key = p_key $$;
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSD1C0' || p_n $$;
-- Ghi danh giả; p_old = true thì lùi ngày tạo 60 ngày (tắt tạm trigger điền cột chuẩn) để vào được danh sách buổi quá khứ (R-GIO-02).
create function pg_temp.mke(p_key text, p_n integer, p_old boolean, p_hours numeric) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDC' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  if p_old then
    alter table app.enrollment disable trigger enrollment_fill_standard;
    update app.enrollment set created_at = now() - interval '60 days' where id = v_id;
    alter table app.enrollment enable trigger enrollment_fill_standard;
  end if;
  insert into en values (p_key, v_id);
  if p_hours <> 0 then
    perform app.add_opening_hours(v_id, p_hours, 'DOT-D1C');
  end if;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;

-- ---------- Hồ sơ giả ----------
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1C01', 'Phụ huynh giả D2', '0900101002', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1C0' || n, (select id from app.parent where code = 'PHD1C01'), 'Em giả D2 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 6) n$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 3);
select pg_temp.sudo($$select pg_temp.mke('a', 1, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('b', 2, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('c', 3, true, 10)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('a'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('b'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('c'), pg_temp.c('p'), pg_temp.past());
select app.close_session(pg_temp.s('p', 1));
select app.close_session(pg_temp.s('p', 2));
select app.close_session(pg_temp.s('p', 3));
-- Buổi 2 và 3 là buổi Kiểm tra (R-V2-18, Q-176).
select pg_temp.sudo($$update app.class_session set type_code = 'KIEM_TRA' where id in (pg_temp.s('p', 2), pg_temp.s('p', 3))$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select app.set_attendance_teacher(pg_temp.s('p', n), jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(1), 'status_code', 'CO_MAT'),
  jsonb_build_object('student_id', pg_temp.st(2), 'status_code', 'DI_MUON'), jsonb_build_object('student_id', pg_temp.st(3), 'status_code', 'VANG_CO_PHEP')))
  from generate_series(1, 3) n;

-- Buổi 1 (giao bài): em 1, em 3 có mặt, em 2 vắng. Buổi 2 (chấm): em 1, em 2 có mặt, em 3 vắng có phép.
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'VANG_KHONG_PHEP' where session_id = pg_temp.s('p', 1) and student_id = pg_temp.st(2)$$);
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'CO_MAT' where session_id = pg_temp.s('p', 1) and student_id = pg_temp.st(3)$$);
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'CO_MAT' where session_id = pg_temp.s('p', 2) and student_id = pg_temp.st(2)$$);
select app.save_session_content(pg_temp.s('p', 1), array['Phương trình bậc nhất'], 'Bài 1 đến bài 5 trang 42');
create function pg_temp.row_of(p_session uuid, p_n integer) returns jsonb language sql as $$
  select x from jsonb_array_elements(app.homework_grading_sheet(p_session) -> 'class_students') x where x ->> 'student_id' = pg_temp.st(p_n)::text $$;
create function pg_temp.prog(p_session uuid) returns text language sql as $$
  select concat_ws('/', app.homework_grading_sheet(p_session) ->> 'done', app.homework_grading_sheet(p_session) ->> 'present') $$;
create function pg_temp.gr(p_session uuid) returns text language sql as $$
  select concat_ws('/', app.homework_grading_sheet(p_session) ->> 'graded', app.homework_grading_sheet(p_session) ->> 'present') $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Danh sách cả lớp, trạng thái đặt sẵn =================
select is(jsonb_array_length(app.homework_grading_sheet(pg_temp.s('p', 2)) -> 'class_students'), 3, 'Cả lớp: 3 em, kể cả em vắng hôm nay');
select is(pg_temp.row_of(pg_temp.s('p', 2), 3) ->> 'absent_today', 'true', 'Em 3 vắng hôm nay có cờ «Vắng hôm nay»');
select is(pg_temp.row_of(pg_temp.s('p', 2), 3) ->> 'default_status', 'NOP_SAU', 'Em 3 có mặt buổi giao bài, vắng buổi chấm: đặt sẵn Nộp sau (Chat 02:00)');
select is(pg_temp.row_of(pg_temp.s('p', 2), 2) ->> 'default_status', 'KHONG_AP_DUNG', 'Em 2 vắng buổi giao bài: đặt sẵn Không áp dụng (R-GV-11)');
select is(pg_temp.row_of(pg_temp.s('p', 2), 1) -> 'default_status', 'null'::jsonb, 'Em 1 có mặt cả hai buổi: không đặt sẵn, giáo viên phải chọn');
select is(jsonb_array_length(app.homework_grading_sheet(pg_temp.s('p', 2)) -> 'students'), 2, 'Khoá cũ students giữ em có mặt hôm nay cho màn hiện tại');
select is(pg_temp.prog(pg_temp.s('p', 2)), '2/3',
          'Đủ = mỗi em có một trạng thái: em đặt sẵn không tính thiếu, chỉ em 1 thiếu');
select is(app.session_overview(pg_temp.s('p', 2)) -> 'homework_missing', to_jsonb(array['Em giả D2 1']), 'Tên em còn thiếu: chỉ em chưa có trạng thái');
-- Mig 892: graded chỉ đếm trạng thái chốt (để hiển thị «Đã chấm n/N»); done vẫn là điều kiện hoàn tất buổi.
select is(pg_temp.gr(pg_temp.s('p', 2)), '1/3', 'Đã chấm (hiển thị): chỉ em 2 Không áp dụng; Nộp sau đặt sẵn và chưa chọn chưa tính');
select is(app.session_overview(pg_temp.s('p', 2)) ->> 'homework_graded', '1', 'Tổng quan buổi có homework_graded');

-- ================= Chấm em vắng hôm nay (nộp qua bạn, Zalo) =================
select is(app.save_homework_grading(pg_temp.s('p', 2), jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(3), 'status_code', 'DA_CHAM', 'score', 8))), 1,
          'Em vắng hôm nay vẫn chấm được (anh chốt 00:17)');
select is(pg_temp.row_of(pg_temp.s('p', 2), 3) -> 'result' ->> 'status_code', 'DA_CHAM', 'Trạng thái giáo viên chọn thay trạng thái đặt sẵn');
select is(pg_temp.row_of(pg_temp.s('p', 2), 3) -> 'default_status', 'null'::jsonb, 'Đã có dòng kết quả thì không còn đặt sẵn');
select is(app.save_homework_grading(pg_temp.s('p', 2), jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(1), 'status_code', 'NOP_SAU'))), 1, 'Em 1 chọn Nộp sau');
select is(pg_temp.prog(pg_temp.s('p', 2)), '3/3',
          'Nộp sau cũng là một trạng thái: đủ cả lớp');
select is(pg_temp.gr(pg_temp.s('p', 2)), '2/3',
          'Đã chấm (hiển thị) vẫn 2/3: Nộp sau chưa tính là đã chấm dù done đã đủ 3/3 (mig 892)');
select is(pg_temp.err($$select app.save_homework_grading(pg_temp.s('p', 2), jsonb_build_array(jsonb_build_object('student_id', gen_random_uuid(), 'status_code', 'KHONG_LAM')))$$),
          'HMT_EM_KHONG_TRONG_DANH_SACH', 'Chặn: em không có trong danh sách buổi');

-- ================= Chấm trước khi điểm danh (mở từ đầu giờ) =================
-- Buổi 2 giao bài; buổi 3 chưa điểm danh em nào.
select app.save_session_content(pg_temp.s('p', 2), array['Ôn tập'], 'Bài 6 đến bài 9 trang 43');
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = null where session_id = pg_temp.s('p', 3)$$);
select is(jsonb_array_length(app.homework_grading_sheet(pg_temp.s('p', 3)) -> 'class_students'), 3, 'Chưa điểm danh vẫn liệt kê cả lớp');
select is(pg_temp.row_of(pg_temp.s('p', 3), 1) ->> 'absent_today', 'false', 'Chưa điểm danh thì chưa coi là vắng');
select is(pg_temp.row_of(pg_temp.s('p', 3), 3) ->> 'default_status', 'KHONG_AP_DUNG', 'Em 3 vắng buổi giao bài (buổi 2): Không áp dụng');
select is(app.save_homework_grading(pg_temp.s('p', 3), jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(1), 'status_code', 'DA_CHAM', 'score', 9.5))), 1,
          'Chấm được khi buổi chưa điểm danh (anh chốt 00:17)');
select is(pg_temp.prog(pg_temp.s('p', 3)), '2/3',
          'Chưa điểm danh: em 2 chưa có trạng thái thì vẫn thiếu');

-- ================= Quyền =================
select is(pg_temp.err($$select * from app.homework_roster(pg_temp.s('p', 2), pg_temp.s('p', 1))$$), '42501', 'Chặn: hàm danh sách nội bộ không gọi thẳng được');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select app.save_homework_grading(pg_temp.s('p', 2), jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(3), 'status_code', 'KHONG_LAM')))$$),
          'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không được phân công không chấm được');

select * from finish();
rollback;
