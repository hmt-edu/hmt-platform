-- Migration 841 (nhóm hàm 2 cổng Giáo viên): hồ sơ học sinh: so sánh 9 tiêu chí, hoạt động gần đây, so với kỳ trước. Phần dựng chép từ bài 830. Dữ liệu giả.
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
reset role;
update app.class_session set assistant_id = null where class_id = pg_temp.c('q');
-- Điểm danh giả: em 1 có mặt cả 3 buổi; em 2 có mặt buổi 1 rồi vắng; em 3 vắng cả 3 buổi; buổi 3 còn Nháp nên chỉ tính buổi 1, 2 => chuyên cần 3/6.
update app.session_attendance sa set teacher_status_code = case
    when sa.student_id = pg_temp.st(1) then 'CO_MAT'
    when sa.student_id = pg_temp.st(2) and s.session_no = 1 then 'CO_MAT'
    else 'VANG_KHONG_PHEP' end,
  teacher_marked_at = now()
  from app.class_session s where s.id = sa.session_id and s.class_id = pg_temp.c('p') and sa.is_active;
-- BTVN giao ở buổi 1: em 1 và em 2 đã làm (Đã chấm); em 3 chưa có kết quả.
insert into app.homework_result (session_id, branch_id, student_id, status_code, score) values
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.st(1), 'DA_CHAM', 4),
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.st(2), 'DA_CHAM', 2);
-- Nhận xét buổi 1: em 1 mọi tiêu chí mức 4, em 2 mức 3 (TB lớp 3,5).
select pg_temp.sudo($$insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select pg_temp.s('p', 1), pg_temp.cs('CS1'), rc.id, rc.group_code, rc.name, rc.sort_order from app.review_criteria_for_subject('TOAN') rc
  on conflict (session_id, criterion_id) do nothing$$);
select pg_temp.sudo($$insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select rc.session_id, rc.branch_id, rc.id, sa.id, 'DA_DANH_GIA', case when sa.student_id = pg_temp.st(1) then 4 else 3 end
    from app.session_review_criterion rc
    join app.session_attendance sa on sa.session_id = rc.session_id and sa.student_id in (pg_temp.st(1), pg_temp.st(2))
   where rc.session_id = pg_temp.s('p', 1) and rc.enabled
  on conflict (session_criterion_id, attendance_id) do update set state = 'DA_DANH_GIA', score = excluded.score$$);
create function pg_temp.cc(p_student integer) returns jsonb language sql stable as $$ select app.student_criteria_compare(pg_temp.c('p'), pg_temp.st(p_student)) $$;
create function pg_temp.ac(p_student integer, p_limit integer default 10) returns jsonb language sql stable as $$ select app.teacher_student_activity(pg_temp.c('p'), pg_temp.st(p_student), p_limit) $$;
create function pg_temp.kinds(p jsonb) returns text language sql stable as $$ select string_agg(distinct x ->> 'kind', ',' order by x ->> 'kind') from jsonb_array_elements(p) x $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- ================= student_criteria_compare =================
select ok(jsonb_array_length(pg_temp.cc(1)) > 0, '841: có tiêu chí của bộ đang dùng');
select is(pg_temp.cc(1) -> 0 ->> 'own_avg', '4.00', '841: điểm của em 1 theo tiêu chí');
select is(pg_temp.cc(1) -> 0 ->> 'class_avg', '3.50', '841: TB lớp = (4+3)/2, em vắng không tính (R-GV-04)');
select is(pg_temp.cc(1) -> 0 ->> 'band', 'CAO_HON', '841: em 1 hơn lớp 0,5 > mức tương đương 0,2');
select is(pg_temp.cc(2) -> 0 ->> 'band', 'THAP_HON', '841: em 2 kém lớp 0,5');
select pg_temp.sudo($$update app.setting_def set value = '1' where key = 'student_compare_tolerance'$$);
select is(pg_temp.cc(1) -> 0 ->> 'band', 'TUONG_DUONG', '841: mức tương đương lấy từ tham số, không viết cứng (đặt 1)');
select pg_temp.sudo($$update app.setting_def set value = '0.2' where key = 'student_compare_tolerance'$$);
select is(pg_temp.cc(3) -> 0 -> 'own_avg', 'null'::jsonb, '841: em vắng không có điểm: own_avg null');
select is(pg_temp.cc(3) -> 0 -> 'band', 'null'::jsonb, '841: thiếu điểm của em thì band null');
select ok(pg_temp.cc(1)::text !~ '0900738001|phone|tuition', '841 R-GV-13: không SĐT, học phí');

-- ================= teacher_student_activity =================
select is(pg_temp.kinds(pg_temp.ac(1)), 'BTVN,DIEM_DANH,NHAN_XET', '841: gộp điểm danh, BTVN, nhận xét của em 1');
select is(pg_temp.kinds(pg_temp.ac(3)), 'DIEM_DANH', '841: em 3 chỉ có điểm danh (vắng, chưa BTVN, chưa nhận xét)');
select is(jsonb_array_length(pg_temp.ac(1, 2)), 2, '841: giới hạn số dòng');
select is((select x ->> 'score' from jsonb_array_elements(pg_temp.ac(1)) x where x ->> 'kind' = 'NHAN_XET'), '4.00', '841: điểm nhận xét trung bình của chính em');
select is((select x ->> 'code' from jsonb_array_elements(pg_temp.ac(2)) x where x ->> 'kind' = 'BTVN'), 'DA_CHAM', '841: mã trạng thái BTVN');
select ok(pg_temp.ac(1)::text !~ '0900738001|phone|Em giả GV207 2', '841 R-GV-13: không SĐT, không tên hay điểm em khác');

-- ================= teacher_student_dashboard: khoá compare =================
select is(app.teacher_student_dashboard(pg_temp.c('p'), pg_temp.st(1)) -> 'compare', 'null'::jsonb, '841: không có khoảng ngày thì không so sánh (compare = null)');
select ok(app.teacher_student_dashboard(pg_temp.c('p'), pg_temp.st(1)) ? 'criteria', '841: khoá cũ giữ nguyên');
select is(app.teacher_student_dashboard(pg_temp.c('p'), pg_temp.st(1), pg_temp.past(), pg_temp.past() + 6) -> 'compare' -> 'current' ->> 'attendance_rate', '100.0', '841: kỳ hiện tại: buổi 1 em 1 có mặt 1/1');
select is(app.teacher_student_dashboard(pg_temp.c('p'), pg_temp.st(1), pg_temp.past(), pg_temp.past() + 6) -> 'compare' -> 'prev' -> 'attendance_rate', 'null'::jsonb, '841: kỳ liền trước chưa có buổi: null, không phải 0');
select is(app.teacher_student_dashboard(pg_temp.c('p'), pg_temp.st(1), pg_temp.past() + 7, pg_temp.past() + 13) -> 'compare' -> 'prev' ->> 'attendance_rate', '100.0', '841: kỳ liền trước = tuần buổi 1');
select is(app.teacher_student_dashboard(pg_temp.c('p'), pg_temp.st(1), pg_temp.past() + 7, pg_temp.past() + 13) -> 'compare' -> 'prev' ->> 'review_avg', '4.00', '841: điểm nhận xét kỳ trước');

-- ================= chặn =================
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select pg_temp.cc(1)$$), 'HMT_KHONG_CO_QUYEN', '841: chặn giáo viên khác lớp (so sánh)');
select is(pg_temp.err($$select pg_temp.ac(1)$$), 'HMT_KHONG_CO_QUYEN', '841: chặn giáo viên khác lớp (hoạt động)');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.err($$select pg_temp.ac(1)$$), 'HMT_KHONG_CO_QUYEN', '841: chặn quản lý cơ sở khác');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSC3005X', (select id from app.parent where code = 'PHC3008'), 'Em lạ GV207', 2012, pg_temp.cs('CS1')$$);
select is(pg_temp.err($$select app.teacher_student_activity(pg_temp.c('p'), (select id from app.student where code = 'HSC3005X'))$$), 'HMT_KHONG_CO_QUYEN', '841 R-GV-13: em không thuộc lớp thì chặn');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select pg_temp.cc(1)$$), 'HMT_KHONG_CO_QUYEN', '841: chặn người không có quyền Lớp · Xem');
reset role;
set local role anon;
select is(pg_temp.err($$select app.student_criteria_compare(gen_random_uuid(), gen_random_uuid())$$), '42501', '841: chặn chưa đăng nhập (so sánh)');
select is(pg_temp.err($$select app.teacher_student_activity(gen_random_uuid(), gen_random_uuid())$$), '42501', '841: chặn chưa đăng nhập (hoạt động)');

select * from finish();
rollback;
