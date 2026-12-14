-- S05 (migration 872): ghi chú điểm danh của giáo viên và ghi chú gửi giáo viên của vận hành.
-- Luật: R-DD-05, R-GV-08, R-GV-13, R-GV-23. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@s05.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, case u.key when 'ta1' then 'Lê Thu Hà (giả)' else 'Giả ' || u.key end, u.key || '@s05.hoamatoan.invalid',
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
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHS05A', 'Phụ huynh giả S05', '0900105002', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSS05' || n, (select id from app.parent where code = 'PHS05A'), 'Em giả S05 ' || n, 2012, (select id from app.branch where code = 'CS1') from generate_series(1, 3) n$$);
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
select pg_temp.sudo($$insert into se values ('chot', pg_temp.mk(101, 'DA_CHOT', 'CHINH')), ('nhap', pg_temp.mk(102, 'NHAP', 'CHINH', '14:00', '15:30')), ('done', pg_temp.mk(103, 'DONE', 'CHINH', '16:00', '17:30'))$$);
create function pg_temp.sid(p_key text) returns uuid language sql stable as $$ select id from se where key = p_key $$;
create function pg_temp.stid(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSS05' || p_n $$;
-- Dòng điểm danh: buổi chốt và buổi done có em 1, 2, 3 (em 3 là học thử); buổi nháp chưa có dòng.
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id, is_trial)
  select pg_temp.sid(k), (select id from cl), (select id from app.branch where code = 'CS1'), pg_temp.stid(n), n = 3
    from unnest(array['chot', 'done']) k, generate_series(1, 3) n$$);
create function pg_temp.marked(p_n integer) returns text language sql stable security definer as $$
  select teacher_marked_at::text from app.session_attendance where session_id = pg_temp.sid('chot') and student_id = pg_temp.stid(p_n) $$;
create function pg_temp.status(p_n integer) returns text language sql stable security definer as $$
  select teacher_status_code from app.session_attendance where session_id = pg_temp.sid('chot') and student_id = pg_temp.stid(p_n) $$;

grant execute on all functions in schema pg_temp to public;

-- ================= Đọc bảng điểm danh =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
-- ================= Ghi chú điểm danh S05 (migration 872) =================
-- Vận hành (Admin) ghi «Ghi chú gửi giáo viên» và ops_note riêng (liên hệ phụ huynh) cho em 1.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(app.set_attendance_ops_visible_note(pg_temp.sid('chot'), jsonb_build_array(jsonb_build_object('student_id', pg_temp.stid(1), 'note', '  Em hay đến muộn  '))), 1,
  'R-DD-05: vận hành ghi Ghi chú gửi giáo viên (cắt khoảng trắng)');
select is(pg_temp.err($$select app.set_attendance_ops_visible_note(pg_temp.sid('done'), '[]')$$), 'HMT_BUOI_CHUA_CHOT', 'Buổi Done: vận hành không ghi ghi chú gửi giáo viên');
select is(pg_temp.err($$select app.set_attendance_ops_visible_note(pg_temp.sid('chot'), jsonb_build_array(jsonb_build_object('student_id', gen_random_uuid(), 'note', 'x')))$$),
  'HMT_EM_KHONG_TRONG_DANH_SACH', 'Em không trong danh sách: chặn');
select is(pg_temp.err(format($$select app.set_attendance_ops_visible_note(pg_temp.sid('chot'), jsonb_build_array(jsonb_build_object('student_id', %L, 'note', repeat('a', 501))))$$, pg_temp.stid(1))),
  'HMT_GHI_CHU_QUA_DAI', 'Ghi chú quá 500 ký tự: chặn');
reset role;
select pg_temp.sudo($$update app.session_attendance set ops_note = 'SDT phụ huynh 0900000000', contact_reason_code = null where session_id = pg_temp.sid('chot') and student_id = pg_temp.stid(1)$$);

-- Giáo viên: thấy ghi chú vận hành, không thấy ops_note, không gọi được hàm của vận hành.
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is((select x ->> 'ops_visible_note' from jsonb_array_elements(app.teacher_attendance_sheet(pg_temp.sid('chot')) -> 'students') x
            where x ->> 'student_id' = pg_temp.stid(1)::text), 'Em hay đến muộn', 'R-DD-05: giáo viên xem được Ghi chú gửi giáo viên');
select is((select count(*) from jsonb_array_elements(app.teacher_attendance_sheet(pg_temp.sid('chot')) -> 'students') x
            where x ? 'ops_note' or x ? 'contact_reason_code' or x ? 'phone'), 0::bigint, 'R-GV-13: giáo viên không thấy ops_note, lý do liên hệ, số điện thoại');
select is(pg_temp.err($$select app.set_attendance_ops_visible_note(pg_temp.sid('chot'), '[]')$$), 'HMT_KHONG_CO_QUYEN', 'R-DD-05: giáo viên không sửa cột của vận hành');
select is(pg_temp.err($$select ops_note from app.session_attendance limit 1$$), '42501', 'R-GV-13: giáo viên không đọc thẳng cột ops_note (mig 763 vẫn đúng)');
-- Giáo viên ghi ghi chú của mình.
select is(app.set_attendance_teacher_note(pg_temp.sid('chot'), jsonb_build_array(jsonb_build_object('student_id', pg_temp.stid(2), 'note', 'Cần ôn lại phân số'))), 1,
  'R-DD-05: giáo viên ghi ghi chú của mình');
select is((select x ->> 'teacher_note' from jsonb_array_elements(app.teacher_attendance_sheet(pg_temp.sid('chot')) -> 'students') x
            where x ->> 'student_id' = pg_temp.stid(2)::text), 'Cần ôn lại phân số', 'Ghi chú của giáo viên hiện lại ở bảng');
select is(app.set_attendance_teacher_note(pg_temp.sid('chot'), jsonb_build_array(jsonb_build_object('student_id', pg_temp.stid(2), 'note', ' '))), 1, 'Ghi chú rỗng = xoá');
select is((select x ->> 'teacher_note' from jsonb_array_elements(app.teacher_attendance_sheet(pg_temp.sid('chot')) -> 'students') x
            where x ->> 'student_id' = pg_temp.stid(2)::text), null, 'Đã xoá ghi chú');
select is(pg_temp.err($$select app.set_attendance_teacher_note(pg_temp.sid('done'), '[]')$$), 'HMT_BUOI_DA_DONE', 'R-GV-23: buổi Done giáo viên không sửa ghi chú');
select is(pg_temp.err($$select app.set_attendance_teacher_note(pg_temp.sid('nhap'), '[]')$$), 'HMT_BUOI_CHUA_CHOT', 'Buổi Nháp: chưa ghi chú được');
select is(pg_temp.err(format($$select app.set_attendance_teacher_note(pg_temp.sid('chot'), jsonb_build_array(jsonb_build_object('student_id', %L, 'note', repeat('a', 501))))$$, pg_temp.stid(1))),
  'HMT_GHI_CHU_QUA_DAI', 'Ghi chú quá 500 ký tự: chặn');
reset role;

-- Giáo viên khác: chặn.
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.set_attendance_teacher_note(pg_temp.sid('chot'), '[]')$$), 'HMT_KHONG_CO_QUYEN', 'R-GV-08: giáo viên không được phân công không ghi được');
reset role;

select * from finish();
rollback;
