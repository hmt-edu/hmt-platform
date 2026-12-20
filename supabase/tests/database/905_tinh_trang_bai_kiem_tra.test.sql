-- Mig 905 (KHO 10.1, Q-58): tình trạng bài kiểm tra từng em (Đã làm bài, Kiểm tra bù, Vắng); chấm chỉ còn điểm tổng.
-- Luật: R-V2-20, R-GV-04, R-GV-08. Dữ liệu giả; ngày tính từ hôm nay.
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

create function pg_temp.lydo(p_s integer default 3) returns text language sql stable security definer as $$
  select array_to_string(app.session_review_missing(x), ' ') from app.class_session x where x.id = pg_temp.s('p', p_s) $$;
create function pg_temp.tiendo(p_s integer default 3) returns text language sql stable security definer as $$
  select (p ->> 'review_done') || '/' || (p ->> 'review_total') || ' xuất ' || (p ->> 'exported_total')
    from app.class_session x, lateral app.session_progress(x) p where x.id = pg_temp.s('p', p_s) $$;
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


-- Buổi 2, 3 là buổi Kiểm tra; em 1 Có mặt, em 2 Đi muộn, em 3 Vắng có phép (từ phần dựng chung).
create function pg_temp.em(p_n integer, p_s integer default 3) returns jsonb language sql stable as $$
  select e from jsonb_array_elements(app.exam_grading_sheet(pg_temp.s('p', p_s)) -> 'students') e where e ->> 'student_id' = pg_temp.st(p_n)::text $$;
create function pg_temp.luu(p_n integer, p_item jsonb, p_s integer default 3) returns text language plpgsql as $$
begin
  return pg_temp.err(format('select app.save_exam_grading(%L, %L, %L, false)', pg_temp.s('p', p_s),
                            jsonb_build_array(p_item || jsonb_build_object('student_id', pg_temp.st(p_n))), '[]'));
end $$;
create function pg_temp.diemdanh(p_n integer, p_code text) returns void language sql as $$
  select app.set_attendance_teacher(pg_temp.s('p', 3), jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(p_n), 'status_code', p_code)), false) $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.set_exam_config(pg_temp.s('p', 3), 'Chương 3', 10, 'TONG', 0, 0, 0);
select app.set_exam_config(pg_temp.s('p', 2), 'Chương 2', 10, 'NHOM', 3, 4, 3);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- ================= Suy từ điểm danh =================
select is(pg_temp.em(1) ->> 'exam_status_code', 'DA_LAM', 'Chưa chọn: em Có mặt là Đã làm bài');
select is(pg_temp.em(2) ->> 'exam_status_code', 'DA_LAM', 'Chưa chọn: em Đi muộn là Đã làm bài');
select is(pg_temp.em(3) ->> 'exam_status_code', 'VANG', 'Chưa chọn: em vắng ở điểm danh là Vắng');
select is(pg_temp.em(3) -> 'exam_status_by_attendance', 'true'::jsonb, 'Màn biết tình trạng đang theo điểm danh');
select is(pg_temp.em(3) -> 'score', 'null'::jsonb, 'Em Vắng không có điểm, không tự nhận 0 (R-GV-04)');
select is(pg_temp.em(1) -> 'is_trial', 'false'::jsonb, 'Màn có cờ Học thử');
select is(pg_temp.lydo(), 'Giáo viên chưa chấm điểm kiểm tra 2 em.', 'Buổi còn 2 em Đã làm bài chưa có điểm');
select is(pg_temp.tiendo(), '0/2 xuất 2', 'Tiến độ chấm 0/2');

-- ================= Chấm điểm tổng, ô trống khác 0 =================
select is(pg_temp.luu(1, '{"total": 8.5, "status_code": "DA_LAM"}'), null, 'Đúng: chấm 8,5 cho em Đã làm bài');
select is((pg_temp.em(1) -> 'score' ->> 'total')::numeric, 8.5, 'Điểm đã lưu');
select is(pg_temp.luu(2, '{"total": 10.5}'), 'HMT_DIEM_VUOT_TOI_DA', 'Chặn: điểm trên điểm tối đa');
select is(pg_temp.luu(2, '{"total": -1}'), 'HMT_DIEM_VUOT_TOI_DA', 'Chặn: điểm âm');
select is(pg_temp.luu(2, '{"total": 0}'), null, 'Đúng: điểm 0 hợp lệ (nộp giấy trắng)');
select is(pg_temp.em(2) -> 'score' -> 'graded', 'true'::jsonb, 'Điểm 0 là Đã chấm');
select is(pg_temp.lydo(), '', 'Chấm đủ thì buổi không còn thiếu điểm');
select is(pg_temp.luu(2, '{"total": null, "status_code": "DA_LAM"}'), null, 'Đúng: xoá trắng ô điểm');
select is(pg_temp.em(2) -> 'score' -> 'graded', 'false'::jsonb, 'Ô trống là Chưa chấm, khác điểm 0');
select is(pg_temp.lydo(), 'Giáo viên chưa chấm điểm kiểm tra 1 em.', 'Xoá điểm thì buổi lại thiếu một em');
select is(pg_temp.luu(2, '{}'), 'HMT_DIEM_KHONG_HOP_LE', 'Chặn: lời gọi không có tình trạng thì phải có điểm tổng');
select is(pg_temp.luu(2, '{"memory": 1, "understand": 1, "apply": 1}'), 'HMT_DIEM_KHONG_HOP_LE', 'Chặn: bỏ nhập theo 3 nhóm');

-- ================= Kiểm tra bù =================
select is(pg_temp.luu(2, '{"total": 5, "status_code": "KIEM_TRA_BU"}'), 'HMT_EM_CHUA_LAM_BAI', 'Chặn: Kiểm tra bù mà gửi kèm điểm');
select is(pg_temp.luu(2, '{"status_code": "KIEM_TRA_BU"}'), null, 'Đúng: chọn Kiểm tra bù');
select is(pg_temp.em(2) ->> 'exam_status_code', 'KIEM_TRA_BU', 'Tình trạng đã lưu');
select is(pg_temp.lydo(), '', 'Em Kiểm tra bù không chặn buổi chấm xong');
select is(pg_temp.tiendo(), '1/1 xuất 2', 'Tiến độ chấm không tính em Kiểm tra bù; số xuất vẫn theo em có mặt');
select is((app.session_overview(pg_temp.s('p', 3)) ->> 'grading_done')::int, 1, 'Màn Buổi dạy đếm cùng cách');
select is(pg_temp.luu(2, '{"total": 5}'), 'HMT_EM_CHUA_LAM_BAI', 'Chặn: em Kiểm tra bù chưa chuyển sang Đã làm bài thì không nhập điểm');
select lives_ok($$select app.save_exam_grading(pg_temp.s('p', 3), '[]', jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(2), 'comment', 'Hẹn kiểm tra bù buổi 17')), false)$$, 'Đúng: ghi nhận xét hẹn ngày cho em Kiểm tra bù');
select is(pg_temp.luu(1, '{"status_code": "KIEM_TRA_BU"}'), null, 'Đúng: em đã có điểm chuyển sang Kiểm tra bù');
select is((select concat_ws('|', es.total_score, es.graded, es.work_status_code) from app.exam_score es join app.session_attendance sa on sa.id = es.attendance_id
            where es.session_id = pg_temp.s('p', 3) and sa.student_id = pg_temp.st(1)), 'f|KIEM_TRA_BU', 'Chuyển sang Kiểm tra bù thì bỏ điểm');
select is(pg_temp.tiendo(), '0/0 xuất 2', 'Không còn em nào phải chấm');
select is(pg_temp.luu(1, '{"status_code": "DA_LAM"}'), null, 'Đúng: đổi lại Đã làm bài, chưa nhập điểm');
select is(pg_temp.lydo(), 'Giáo viên chưa chấm điểm kiểm tra 1 em.', 'Đổi lại Đã làm bài thì em này phải chấm');
select is(pg_temp.luu(1, '{"total": 7}'), null, 'Đúng: chấm lại');
select is(pg_temp.luu(1, '{"status_code": "DA_LAM"}'), null, 'Đúng: gửi lại Đã làm bài, không gửi ô điểm');
select is((pg_temp.em(1) -> 'score' ->> 'total')::numeric, 7::numeric, 'Không gửi ô điểm thì điểm đang có giữ nguyên');

-- ================= Vắng sang Đã làm bài, Có mặt sang Vắng =================
select is(pg_temp.luu(3, '{"total": 6}'), 'HMT_EM_KHONG_CO_MAT', 'Chặn: em vắng ở điểm danh, chưa chọn Đã làm bài thì không nhập điểm');
select is(pg_temp.luu(3, '{"total": 6, "status_code": "DA_LAM"}'), null, 'Đúng: thầy cô đổi em Vắng sang Đã làm bài và chấm');
select is(pg_temp.em(3) -> 'exam_status_by_attendance', 'false'::jsonb, 'Tình trạng do thầy cô chọn, không còn theo điểm danh');
select is(pg_temp.tiendo(), '2/2 xuất 2', 'Em vắng đã làm bài được tính vào tiến độ chấm');
select pg_temp.sudo($$create temp table g as select * from app.session_exam_graded(pg_temp.s('p', 3))$$);
select pg_temp.sudo($$grant select on g to public$$);
select is((select count(*)::int || '|' || sum(total_score) from g), '2|13.00', 'Trung bình, hạng tính cả em vắng đã làm bài, không tính em Kiểm tra bù');
select is(pg_temp.luu(3, '{"status_code": "VANG"}'), null, 'Đúng: trả về Vắng');
select is(pg_temp.em(3) ->> 'exam_status_code' || '|' || (pg_temp.em(3) ->> 'exam_status_by_attendance'), 'VANG|true', 'Trùng mức suy ra thì không lưu riêng, đi theo điểm danh');
select is(pg_temp.luu(2, '{"status_code": "VANG"}'), null, 'Đúng: em có mặt nhưng không làm bài, thầy cô chọn Vắng');
select is(pg_temp.em(2) ->> 'exam_status_code', 'VANG', 'Em có mặt chọn Vắng được');

-- ================= R-GV-04: đổi điểm danh của em đã chấm =================
select pg_temp.diemdanh(2, 'CO_MAT');
select is(pg_temp.em(2) ->> 'exam_status_code', 'VANG', 'Thầy cô đã chọn khác điểm danh thì đổi điểm danh không đặt lại lựa chọn đó');
select pg_temp.diemdanh(2, 'DI_MUON');
select pg_temp.diemdanh(1, 'VANG_KHONG_PHEP');
select is(pg_temp.em(1) ->> 'exam_status_code', 'VANG', 'Đổi điểm danh sang vắng thì tình trạng đi theo');
select is(pg_temp.em(1) -> 'score', 'null'::jsonb, 'Điểm giữ trong dữ liệu nhưng không hiện, không tính');
select pg_temp.diemdanh(1, 'CO_MAT');
select is((pg_temp.em(1) -> 'score' ->> 'total')::numeric, 7::numeric, 'Về Có mặt thì điểm hiện lại');
select pg_temp.diemdanh(1, null);
select is(pg_temp.em(1) ->> 'exam_status_code', 'DA_LAM', 'Em chưa điểm danh hiện như Đã làm bài');
select is(pg_temp.luu(1, '{"total": 9}'), 'HMT_EM_KHONG_CO_MAT', 'Chặn: em chưa điểm danh thì chưa chấm được');
select pg_temp.diemdanh(1, 'CO_MAT');

-- ================= Mã sai, ràng buộc bảng, quyền =================
select is(pg_temp.luu(1, '{"status_code": "KHAC"}'), 'HMT_TINH_TRANG_BAI_SAI', 'Chặn: tình trạng ngoài ba mức');
select is(pg_temp.err($$select pg_temp.sudo($q$update app.exam_score set work_status_code = 'KIEM_TRA_BU' where graded$q$)$$), '23514', 'Bảng không cho em Kiểm tra bù có điểm');
select is(pg_temp.err($$select app.exam_work_status('CO_MAT', null)$$), '42501', 'Hàm nội bộ không gọi được từ ngoài');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.luu(1, '{"status_code": "KIEM_TRA_BU"}'), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không được phân công không đổi tình trạng (R-GV-08)');

-- ================= Dữ liệu cũ chấm theo 3 nhóm =================
select pg_temp.sudo($$insert into app.exam_score (attendance_id, session_id, branch_id, total_score, memory_score, understand_score, apply_score, graded)
  select id, session_id, (select branch_id from app.class_session where id = session_id), 8, 2, 3, 3, true from app.session_attendance
   where session_id = pg_temp.s('p', 2) and student_id = pg_temp.st(1)$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.em(1, 2) -> 'score' ->> 'total', '8.00', 'Bài cũ chấm theo 3 nhóm: đọc theo điểm tổng');
select is(app.exam_grading_sheet(pg_temp.s('p', 2)) -> 'exam' ->> 'entry_mode', 'TONG', 'Buổi cũ đặt Theo 3 nhóm: màn chấm nhập điểm tổng');
select is(pg_temp.luu(1, '{"total": 8}', 2), null, 'Lưu lại đúng tổng cũ');
select is((select memory_score from app.exam_score where session_id = pg_temp.s('p', 2)), 2.00::numeric, 'Tổng không đổi thì điểm nhóm cũ còn nguyên');
select is(pg_temp.luu(1, '{"total": 9}', 2), null, 'Đổi tổng của bài cũ');
select is((select memory_score from app.exam_score where session_id = pg_temp.s('p', 2)), null, 'Tổng đổi thì bỏ điểm nhóm đã lệch');

-- ================= Sau Done =================
select is(pg_temp.luu(2, '{"status_code": "KIEM_TRA_BU"}'), null, 'Em 2 hẹn kiểm tra bù');
select pg_temp.sudo($$update app.class_session set status_code = 'DONE' where id = pg_temp.s('p', 3)$$);
select is(pg_temp.luu(2, '{"status_code": "DA_LAM"}'), 'HMT_BUOI_DA_DONE', 'Chặn: buổi Done thì giáo viên không đổi tình trạng (R-V2-21)');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.err($$select app.correct_exam_score_after_done(pg_temp.s('p', 3), pg_temp.st(3), '{"total": 6}', 'SUA_SAI_DANH_SACH_DIEM_DANH')$$), 'HMT_EM_KHONG_CO_MAT', 'Chặn: sau Done không nhập điểm cho em Vắng');
select lives_ok($$select app.correct_exam_score_after_done(pg_temp.s('p', 3), pg_temp.st(2), '{"total": 6}', 'SUA_SAI_DANH_SACH_DIEM_DANH')$$, 'Đúng: em kiểm tra bù xong, quản lý nhập điểm sau Done');
select is(pg_temp.em(2) ->> 'exam_status_code' || '|' || (pg_temp.em(2) -> 'score' ->> 'total'), 'DA_LAM|6.00', 'Có điểm thì thành Đã làm bài');

select * from finish();
rollback;
