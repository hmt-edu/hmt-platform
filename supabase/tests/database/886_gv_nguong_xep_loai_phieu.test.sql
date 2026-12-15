-- pgTAP mig 886 (Chat 23:55 15/12, anh OK bộ ngưỡng 23:26): nhãn xếp loại theo ngưỡng tham số trên ba phiếu gửi phụ huynh.
-- app.grade_label: đúng ngưỡng, dưới ngưỡng, điểm trống, loại sai; app.session_parent_reports trả nhãn đúng, đổi tham số thì nhãn đổi;
-- quyền giữ như mig 885, hàm nội bộ không gọi thẳng được. Dữ liệu giả, dựng như bài 748/885.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
create function pg_temp.rev_avg(p uuid) returns numeric language sql security definer as $$ select app.review_average(p) $$;
create function pg_temp.rc_count(p text, p_like text default null) returns integer language sql security definer as $$ select count(*)::int from app.review_criteria_for_subject(p) where p_like is null or code like p_like $$;

-- Migration 577: hàm trợ giúp không cấp cho authenticated; bài kiểm gọi qua hàm bọc chạy bằng quyền chủ (pg_temp).
create function pg_temp.session_pending_reason(p uuid) returns text language sql security definer as $$ select app.session_pending_reason(p) $$;
grant execute on function pg_temp.session_pending_reason(uuid) to public;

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
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('noone');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('noone', 'CS1')) as v (key, cs) on v.key = u.key;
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
-- Thứ Hai đầu tiên của tháng trước (ba buổi hằng tuần và buổi +21 ngày đều nằm trong tháng trước, đã qua).
create function pg_temp.past() returns date language sql stable as $$
  select (date_trunc('week', (date_trunc('month', current_date) - interval '1 month')::date + 6))::date $$;
create function pg_temp.pm() returns date language sql stable as $$ select (date_trunc('month', current_date) - interval '1 month')::date $$;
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
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSC3005' || p_n $$;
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
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHC3008', 'Phụ huynh giả GV207', '0900738001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSC3005' || n, (select id from app.parent where code = 'PHC3008'), 'Em giả GV207 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 3) n$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
-- Lớp p: gv1 dạy 3 buổi; lớp q: gv2 dạy, gv1 trợ giảng, 1 buổi (không em nào).
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 3);
select pg_temp.mkclass('q', 'CB', pg_temp.past() + 21, 1, 'gv2');
select pg_temp.sudo($$update app.class_session set assistant_id = pg_temp.uid('gv1') where class_id = pg_temp.c('q')$$);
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

-- Giờ bắt đầu, kết thúc của buổi (giờ Việt Nam).
create function pg_temp.st0(p uuid) returns timestamptz language sql stable security definer as $$
  select ((session_date + start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') from app.class_session where id = p $$;
create function pg_temp.en0(p uuid) returns timestamptz language sql stable security definer as $$
  select ((session_date + end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') from app.class_session where id = p $$;
grant execute on all functions in schema pg_temp to public;


-- ---------- Dữ liệu buổi ----------
-- Điểm danh: buổi 1, 2 đủ ba em; buổi 3: a Có mặt, b Đi muộn, c Vắng có phép.
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = case
    when session_id = pg_temp.s('p', 3) and student_id = pg_temp.st(2) then 'DI_MUON'
    when session_id = pg_temp.s('p', 3) and student_id = pg_temp.st(3) then 'VANG_CO_PHEP' else 'CO_MAT' end
  where session_id in (pg_temp.s('p', 1), pg_temp.s('p', 2), pg_temp.s('p', 3))$$);
-- Nội dung: buổi 1, 2 giao BTVN; buổi 3 có nội dung, nhận xét chung, BTVN mới.
select pg_temp.sudo($$insert into app.session_content (session_id, branch_id, homework_text, class_comment) values
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), 'Bài 1 đến 5', null),
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), 'Bài 6 đến 8', null),
  (pg_temp.s('p', 3), pg_temp.cs('CS1'), 'Bài 9', 'Cả lớp làm tốt')$$);
select pg_temp.sudo($$insert into app.session_content_line (session_id, branch_id, sort_order, line_text) values
  (pg_temp.s('p', 3), pg_temp.cs('CS1'), 2, 'Phương pháp thế'),
  (pg_temp.s('p', 3), pg_temp.cs('CS1'), 1, 'Hệ phương trình')$$);
-- BTVN giao ở buổi 2 (chấm ở buổi 3): a Đã chấm 5, b Không làm, c chưa có dòng.
select pg_temp.sudo($$insert into app.homework_result (session_id, branch_id, student_id, status_code, score, graded_session_id) values
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), pg_temp.st(1), 'DA_CHAM', 5, pg_temp.s('p', 3)),
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), pg_temp.st(2), 'KHONG_LAM', null, pg_temp.s('p', 3))$$);
-- Tiêu chí ba buổi; điểm: a buổi 1 mức 3, buổi 2 mức 4, buổi 3 mức 2; b buổi 3 mức 4; c buổi 3 mức 5 (đã chấm rồi đổi sang Vắng).
select pg_temp.sudo($$insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select s.id, pg_temp.cs('CS1'), rc.id, rc.group_code, rc.name, rc.sort_order
    from app.review_criteria_for_subject('TOAN') rc cross join (values (pg_temp.s('p', 1)), (pg_temp.s('p', 2)), (pg_temp.s('p', 3))) as s (id)
  on conflict (session_id, criterion_id) do nothing$$);
select pg_temp.sudo($$insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select rc.session_id, rc.branch_id, rc.id, sa.id, 'DA_DANH_GIA', v.score
    from (values (1, 1, 3), (2, 1, 4), (3, 1, 2), (3, 2, 4), (3, 3, 5)) as v (n, stu, score)
    join app.session_review_criterion rc on rc.session_id = pg_temp.s('p', v.n) and rc.enabled
    join app.session_attendance sa on sa.session_id = rc.session_id and sa.student_id = pg_temp.st(v.stu)
  on conflict (session_criterion_id, attendance_id) do update set state = 'DA_DANH_GIA', score = excluded.score$$);
select pg_temp.sudo($$insert into app.session_student_review (attendance_id, session_id, branch_id, teacher_comment, improvement_note)
  select sa.id, sa.session_id, pg_temp.cs('CS1'), 'Lời nhắn em ' || st.code, 'Cần luyện thêm'
    from app.session_attendance sa join app.student st on st.id = sa.student_id where sa.session_id = pg_temp.s('p', 3)$$);
select pg_temp.sudo($$insert into app.session_class_report (session_id, branch_id, last_exported_by, last_exported_at)
  values (pg_temp.s('p', 3), pg_temp.cs('CS1'), pg_temp.uid('gv1'), now())$$);
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true);
  update app.setting_def set value = '4' where key = 'teacher_report_compare_sessions';
  select set_config('hmt.migration', '', true)$$);


create function pg_temp.gl(p_kind text, p_score numeric) returns text language sql stable as $$ select app.grade_label(p_kind, p_score) $$;
create function pg_temp.x(p uuid) returns jsonb language sql as $$ select app.session_parent_reports(p) $$;
create function pg_temp.em(p uuid, p_n integer) returns jsonb language sql as $$
  select y from jsonb_array_elements(app.session_parent_reports(p) -> 'students') y where (y ->> 'student_id')::uuid = pg_temp.st(p_n) $$;
grant execute on all functions in schema pg_temp to public;

-- ================= app.grade_label: biên ngưỡng (tham số mặc định), gọi như giáo viên đã đăng nhập =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.gl('KIEM_TRA', 8.0), 'Giỏi', 'Kiểm tra: đúng ngưỡng Giỏi 8,0 là Giỏi');
select is(pg_temp.gl('KIEM_TRA', 7.99), 'Khá', 'Kiểm tra: dưới ngưỡng Giỏi là Khá');
select is(pg_temp.gl('KIEM_TRA', 6.5), 'Khá', 'Kiểm tra: đúng ngưỡng Khá 6,5 là Khá');
select is(pg_temp.gl('KIEM_TRA', 6.49), 'Trung bình', 'Kiểm tra: dưới ngưỡng Khá là Trung bình');
select is(pg_temp.gl('KIEM_TRA', 5.0), 'Trung bình', 'Kiểm tra: đúng ngưỡng Trung bình 5,0 là Trung bình');
select is(pg_temp.gl('KIEM_TRA', 4.99), 'Cần cố gắng', 'Kiểm tra: dưới 5,0 là Cần cố gắng');
select is(pg_temp.gl('KIEM_TRA', 0), 'Cần cố gắng', 'Kiểm tra: điểm 0 đã chấm vẫn xếp loại');
select is(pg_temp.gl('NHOM_TIEU_CHI', 4.5), 'Rất tốt', 'Nhóm tiêu chí: đúng ngưỡng 4,5 là Rất tốt');
select is(pg_temp.gl('NHOM_TIEU_CHI', 4.49), 'Tốt', 'Nhóm tiêu chí: dưới 4,5 là Tốt');
select is(pg_temp.gl('NHOM_TIEU_CHI', 4.0), 'Tốt', 'Nhóm tiêu chí: đúng ngưỡng 4,0 là Tốt');
select is(pg_temp.gl('NHOM_TIEU_CHI', 3.99), 'Khá', 'Nhóm tiêu chí: dưới 4,0 là Khá');
select is(pg_temp.gl('NHOM_TIEU_CHI', 3.0), 'Khá', 'Nhóm tiêu chí: đúng ngưỡng 3,0 là Khá');
select is(pg_temp.gl('NHOM_TIEU_CHI', 2.99), 'Cần cố gắng', 'Nhóm tiêu chí: dưới 3,0 là Cần cố gắng');
select is(pg_temp.gl('BTVN', 8), 'Tốt', 'BTVN: đúng ngưỡng 8 là Tốt');
select is(pg_temp.gl('BTVN', 7.99), 'Khá', 'BTVN: dưới 8 là Khá');
select is(pg_temp.gl('BTVN', 6.5), 'Khá', 'BTVN: đúng ngưỡng 6,5 là Khá');
select is(pg_temp.gl('BTVN', 6.49), 'Đạt', 'BTVN: dưới 6,5 là Đạt');
select is(pg_temp.gl('BTVN', 5), 'Đạt', 'BTVN: đúng ngưỡng 5 là Đạt');
select is(pg_temp.gl('BTVN', 4.99), 'Cần cố gắng', 'BTVN: dưới 5 là Cần cố gắng');
select is(pg_temp.gl('KIEM_TRA', null), null, 'Chặn: chưa có điểm thì không xếp loại (không coi là điểm thấp)');
select is(pg_temp.err($$select pg_temp.gl('KHAC', 5)$$), 'HMT_LOAI_XEP_LOAI_SAI', 'Chặn: loại xếp loại không có');

-- ================= Phiếu: buổi kiểm tra thang 20 (quy về thang 10) =================
select pg_temp.sudo($$update app.class_session set review_form = 'DIEM' where id = pg_temp.s('p', 2)$$);
select pg_temp.sudo($$insert into app.session_exam (session_id, branch_id, scope_text, max_score, entry_mode)
  values (pg_temp.s('p', 2), pg_temp.cs('CS1'), 'Chương giả', 20, 'TONG')$$);
select pg_temp.sudo($$insert into app.exam_score (attendance_id, session_id, branch_id, total_score, graded)
  select sa.id, sa.session_id, sa.branch_id, v.total, true
    from (values (1, 16), (2, 12.98)) as v (stu, total)
    join app.session_attendance sa on sa.session_id = pg_temp.s('p', 2) and sa.student_id = pg_temp.st(v.stu)$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.em(pg_temp.s('p', 2), 1) ->> 'exam_label', 'Giỏi', 'Phiếu kiểm tra: 16/20 = 8,0 đúng ngưỡng Giỏi');
select is(pg_temp.em(pg_temp.s('p', 2), 2) ->> 'exam_label', 'Trung bình', 'Phiếu kiểm tra: 12,98/20 = 6,49 dưới ngưỡng Khá');
select is(pg_temp.em(pg_temp.s('p', 2), 3) -> 'exam_label', 'null'::jsonb, 'Chặn: em chưa chấm hoặc vắng không có xếp loại');
select is(pg_temp.em(pg_temp.s('p', 3), 1) -> 'exam_label', 'null'::jsonb, 'Buổi thường: không có xếp loại kiểm tra');

-- ================= Phiếu: TB nhóm tiêu chí và BTVN =================
select is((select count(*)::int from jsonb_array_elements(pg_temp.x(pg_temp.s('p', 3)) -> 'class_review' -> 'groups') g
            where g ->> 'label' is distinct from pg_temp.gl('NHOM_TIEU_CHI', (g ->> 'avg')::numeric)), 0,
          'Báo cáo lớp: mỗi nhóm có nhãn đúng ngưỡng theo TB của nhóm');
select ok((select bool_and(g ? 'label') from jsonb_array_elements(pg_temp.x(pg_temp.s('p', 3)) -> 'class_review' -> 'groups') g),
          'Báo cáo lớp: nhóm nào cũng có ô nhãn');
select is((select count(*)::int from jsonb_array_elements(pg_temp.x(pg_temp.s('p', 3)) -> 'students') y
            where y ->> 'homework_label' is distinct from
                  pg_temp.gl('BTVN', (y -> 'prev_homework' ->> 'score')::numeric / app.get_setting_numeric('homework_max_score') * 10)), 0,
          'Phiếu em: nhãn BTVN theo điểm quy về thang 10; không có điểm thì không có nhãn');

-- ================= Đổi tham số thì nhãn đổi (không viết cứng ngưỡng) =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.set_setting('grade_exam_gioi_min', '9');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.em(pg_temp.s('p', 2), 1) ->> 'exam_label', 'Khá', 'Nâng ngưỡng Giỏi lên 9 thì 8,0 thành Khá');

-- ================= Quyền =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select ok(pg_temp.em(pg_temp.s('p', 2), 1) ? 'exam_label', 'CSKH đọc được nhãn');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select app.session_parent_reports(pg_temp.s('p', 3))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: Sales vẫn không đọc được');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.session_parent_reports_base(pg_temp.s('p', 3))$$), '42501', 'Chặn: hàm nội bộ không gọi thẳng được');
reset role;
set local role anon;
select is(pg_temp.err($$select app.grade_label('KIEM_TRA', 5)$$), '42501', 'Chặn: chưa đăng nhập không gọi được hàm xếp loại');

select * from finish();
rollback;
