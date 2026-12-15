-- Bài tập cần chấm (migration 887): app.teacher_my_homework_to_grade.
-- Luật: R-GV-08 (giáo viên, trợ giảng của buổi), R-GV-11 (trạng thái BTVN), R-V2-35 (buổi không giao không có bài), R-GV-13 (chỉ số đếm). Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@bt887.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, case u.key when 'ta1' then 'Lê Thu Hà (giả)' else 'Giả ' || u.key end, u.key || '@bt887.hoamatoan.invalid',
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
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHBT887', 'Phụ huynh giả BT887', '0900105092', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSBT887' || n, (select id from app.parent where code = 'PHBT887'), 'Em giả BT887 ' || n, 2012, (select id from app.branch where code = 'CS1') from generate_series(1, 4) n$$);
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
-- p_days: buổi cách đây mấy ngày (buổi sau có ngày muộn hơn); hai buổi cùng giáo viên khác ngày nên không trùng giờ.
create function pg_temp.mkc(p_no integer, p_days integer, p_hw text, p_mode text) returns uuid language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, assistant_id, status_code, type_code)
  values ((select id from cl), (select id from app.branch where code = 'CS1'), p_no, current_date - p_days, '18:00', '19:30', pg_temp.uid('gv1'), pg_temp.uid('ta1'), 'DA_CHOT', 'CHINH')
  returning id into v_id;
  insert into app.session_content (session_id, branch_id, homework_text, homework_mode)
  values (v_id, (select id from app.branch where code = 'CS1'), p_hw, p_mode);
  return v_id;
end $$;
-- Chuỗi buổi: giao (có BTVN) → khong (Không giao) → chua (chưa ghi nội dung) → cuoi (buổi cuối, không buổi kế).
-- Cặp có bài để chấm duy nhất: giao → khong (buổi «khong» là buổi CHẤM, đích của nút).
select pg_temp.sudo($$insert into se values ('giao', pg_temp.mkc(101, 4, 'Bài 1 trang 10', 'GIAO')), ('khong', pg_temp.mkc(102, 3, null, 'KHONG_GIAO')),
  ('chua', pg_temp.mkc(103, 2, null, null)), ('cuoi', pg_temp.mkc(104, 1, null, null))$$);
create function pg_temp.sid(p_key text) returns uuid language sql stable as $$ select id from se where key = p_key $$;
create function pg_temp.stid(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSBT887' || p_n $$;
-- Điểm danh: buổi giao em 1, 2 Có mặt, em 3 Đi muộn, em 4 vắng; các buổi sau cả bốn em Có mặt.
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id, teacher_status_code)
  select s.id, (select id from cl), (select id from app.branch where code = 'CS1'), pg_temp.stid(n),
         case when s.key = 'giao' and n = 4 then 'VANG_KHONG_PHEP' when s.key = 'giao' and n = 3 then 'DI_MUON' else 'CO_MAT' end
    from se s, generate_series(1, 4) n$$);
-- Kết quả buổi giao: em 1 Không làm, em 2 Nộp sau (đã có trạng thái). Em 3 chưa chấm. Em 4 vắng buổi giao → Không áp dụng đặt sẵn (mig 888).
select pg_temp.sudo($$insert into app.homework_result (session_id, branch_id, student_id, status_code)
  values (pg_temp.sid('giao'), (select id from app.branch where code = 'CS1'), pg_temp.stid(1), 'KHONG_LAM'),
         (pg_temp.sid('giao'), (select id from app.branch where code = 'CS1'), pg_temp.stid(2), 'NOP_SAU')$$);
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is((app.teacher_my_homework_to_grade() ->> 'total')::int, 1,
  'R-V2-35: chỉ cặp có BTVN và có buổi kế; buổi Không giao, buổi chưa ghi nội dung, buổi cuối (chưa có buổi chấm) không có bài để chấm');
select is((app.teacher_my_homework_to_grade() ->> 'pending_total')::int, 1,
  'R-GV-11: em đã có trạng thái (Không làm, Nộp sau) và em vắng buổi giao (Không áp dụng đặt sẵn) không tính là chưa chấm; chỉ còn em đi muộn');
select is(app.teacher_my_homework_to_grade() -> 'rows' -> 0 -> 'to_grade', '1'::jsonb, 'Dòng cặp giao → chấm: 1 em chưa chấm');
select is(app.teacher_my_homework_to_grade() -> 'rows' -> 0 -> 'total', '4'::jsonb, 'Mẫu số là danh sách buổi chấm (cả lớp), dùng chung app.homework_roster của mig 888');
select is(app.teacher_my_homework_to_grade() -> 'rows' -> 0 ->> 'session_id', pg_temp.sid('khong')::text, 'Dòng trỏ tới buổi CHẤM (buổi kế), không phải buổi giao bài');
select is(app.teacher_my_homework_to_grade() -> 'rows' -> 0 ->> 'given_session_no', '101', 'Dòng ghi rõ bài giao ở buổi 101');
select ok(not (app.teacher_my_homework_to_grade()::text ~ 'Em giả BT887'), 'R-GV-13: chỉ số đếm, không có tên em');
select is(jsonb_array_length(app.teacher_my_homework_to_grade(1, 5) -> 'rows'), 0, 'Phân trang ở máy chủ: trang quá cuối không có dòng');
reset role;

-- Trợ giảng cũng thấy (R-GV-08).
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
set local role authenticated;
select is((app.teacher_my_homework_to_grade() ->> 'pending_total')::int, 1, 'R-GV-08: trợ giảng của buổi thấy bài cần chấm');
reset role;

-- Giáo viên khác lớp: không thấy gì.
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
set local role authenticated;
select is((app.teacher_my_homework_to_grade() ->> 'total')::int, 0, 'R-GV-08: giáo viên không được phân công không thấy bài của lớp khác');
reset role;

-- Em 3 vắng buổi chấm: hệ thống đặt sẵn Nộp sau (mig 888, Chat 02:00), không còn là chưa chấm.
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'VANG_KHONG_PHEP' where session_id = pg_temp.sid('khong') and student_id = pg_temp.stid(3)$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is((app.teacher_my_homework_to_grade() ->> 'total')::int, 0, 'Em vắng buổi chấm có Nộp sau đặt sẵn: không tính chưa chấm, 0 bài thì không trả dòng');
reset role;

-- Em 3 có mặt lại, được chấm xong: buổi biến mất khỏi danh sách.
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'CO_MAT' where session_id = pg_temp.sid('khong') and student_id = pg_temp.stid(3)$$);
select pg_temp.sudo($$insert into app.homework_result (session_id, branch_id, student_id, status_code, score)
  values (pg_temp.sid('giao'), (select id from app.branch where code = 'CS1'), pg_temp.stid(3), 'DA_CHAM', 5)$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is((app.teacher_my_homework_to_grade() ->> 'total')::int, 0, 'Em được chấm xong: buổi không còn trong danh sách');
reset role;

select * from finish();
rollback;
