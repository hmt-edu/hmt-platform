-- D-30-14 (migration 756): app.teacher_student_dashboard, số liệu Hồ sơ học sinh cổng Giáo viên. Phần dựng chép từ bài 745. Dữ liệu giả.
-- Luật: R-GV-04, R-GV-08, R-GV-12, R-GV-13, R-GV-22, R-GV-26, R-DD-05, R-V2-20.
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

-- Điểm danh: buổi 1 hai em có mặt, em c vắng; buổi 2, 3 đủ ba em.
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = case when session_id = pg_temp.s('p', 1) and student_id = pg_temp.st(3)
                        then 'VANG_KHONG_PHEP' else 'CO_MAT' end where session_id in (pg_temp.s('p', 1), pg_temp.s('p', 2), pg_temp.s('p', 3))$$);
-- Buổi 1 giao BTVN (buổi 2 phải chấm); kết quả BTVN của bài buổi 1: a Đã chấm 4, b Không làm, c Không áp dụng (R-GV-12).
select pg_temp.sudo($$insert into app.session_content (session_id, branch_id, homework_text) values (pg_temp.s('p', 1), pg_temp.cs('CS1'), 'Bài 1 đến 5')$$);
select pg_temp.sudo($$insert into app.homework_result (session_id, branch_id, student_id, status_code, score, graded_session_id) values
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.st(1), 'DA_CHAM', 4, pg_temp.s('p', 2)),
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.st(2), 'KHONG_LAM', null, pg_temp.s('p', 2)),
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.st(3), 'KHONG_AP_DUNG', null, pg_temp.s('p', 2))$$);
-- Nhận xét buổi 1: em a mọi tiêu chí đang bật mức 4.
select pg_temp.sudo($$insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select pg_temp.s('p', 1), pg_temp.cs('CS1'), rc.id, rc.group_code, rc.name, rc.sort_order from app.review_criteria_for_subject('TOAN') rc
  on conflict (session_id, criterion_id) do nothing$$);
select pg_temp.sudo($$insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select rc.session_id, rc.branch_id, rc.id, sa.id, 'DA_DANH_GIA', 4 from app.session_review_criterion rc
    join app.session_attendance sa on sa.session_id = rc.session_id and sa.student_id = pg_temp.st(1)
   where rc.session_id = pg_temp.s('p', 1) and rc.enabled
  on conflict (session_criterion_id, attendance_id) do update set state = 'DA_DANH_GIA', score = 4$$);
-- Done và giờ xong từng khâu (đặt thẳng, hàm đang kiểm chỉ đọc).
--   Buổi 1: điểm danh +5 phút (đúng hạn), nhận xét +1 giờ sau kết thúc (đúng hạn), xuất báo cáo lớp +20 giờ (trễ, hạn 12 giờ).
--   Buổi 2: điểm danh +30 phút (trễ), chưa nhận xét, chưa xuất (quá hạn), BTVN chấm +1 giờ (đúng hạn); buổi trễ 3,5 giờ.
--   Buổi 3: đúng hạn mọi khâu, xuất +2 giờ. Buổi q1: không em nào, điểm danh đúng hạn.
select pg_temp.sudo($$update app.class_session set status_code = 'DONE', completion_stamped_at = now(), completion_late = false, completion_late_hours = 0
                       where id in (pg_temp.s('p', 1), pg_temp.s('p', 3), pg_temp.s('q', 1))$$);
select pg_temp.sudo($$update app.class_session set status_code = 'DONE', completion_stamped_at = now(), completion_late = true, completion_late_hours = 3.5
                       where id = pg_temp.s('p', 2)$$);
select pg_temp.sudo($$update app.class_session set closed_at = null,
                            attendance_done_at = pg_temp.st0(id) + case when id = pg_temp.s('p', 2) then interval '30 minutes' else interval '5 minutes' end,
                            review_done_at = case when id = pg_temp.s('p', 2) then null else pg_temp.en0(id) + interval '1 hour' end,
                            homework_done_at = case when id = pg_temp.s('p', 2) then pg_temp.en0(id) + interval '1 hour' end
                       where id in (pg_temp.s('p', 1), pg_temp.s('p', 2), pg_temp.s('p', 3), pg_temp.s('q', 1))$$);
select pg_temp.sudo($$insert into app.session_class_report_export (session_id, branch_id, exported_by, exported_at) values
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.uid('gv1'), pg_temp.en0(pg_temp.s('p', 1)) + interval '20 hours'),
  (pg_temp.s('p', 3), pg_temp.cs('CS1'), pg_temp.uid('gv1'), pg_temp.en0(pg_temp.s('p', 3)) + interval '2 hours')$$);
-- Đặt rõ tham số hạn (không dựa vào mặc định): điểm danh 15 phút, hoàn tất 8 giờ, xuất báo cáo lớp 12 giờ.
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true);
  update app.setting_def set value = case key when 'teacher_attendance_due_minutes' then '15' when 'teacher_session_complete_hours' then '8' else '12' end
   where key in ('teacher_attendance_due_minutes', 'teacher_session_complete_hours', 'teacher_parent_send_due_hours');
  select set_config('hmt.migration', '', true)$$);


-- ---------- Dữ liệu thêm ----------
-- Em c: có mặt buổi 1 bị đổi thành vắng không phép ở trên; buổi 2, 3 vắng có phép (chuỗi vắng 3). Em b vắng buổi 1 trở thành Đi muộn để có đủ loại.
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'VANG_CO_PHEP'
                       where session_id in (pg_temp.s('p', 2), pg_temp.s('p', 3)) and student_id = pg_temp.st(3)$$);
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'DI_MUON', ops_note = 'BI_MAT_VAN_HANH'
                       where session_id = pg_temp.s('p', 1) and student_id = pg_temp.st(2)$$);
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'CO_MAT'
                       where session_id in (pg_temp.s('p', 2), pg_temp.s('p', 3)) and student_id in (pg_temp.st(1), pg_temp.st(2))$$);
-- Nhận xét: em a mức 4 ở buổi 1, 2 và mức 2 ở buổi 3; em b mức 3 ở buổi 1.
select pg_temp.sudo($$insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select s.id, pg_temp.cs('CS1'), rc.id, rc.group_code, rc.name, rc.sort_order
    from app.review_criteria_for_subject('TOAN') rc cross join (values (pg_temp.s('p', 1)), (pg_temp.s('p', 2)), (pg_temp.s('p', 3))) as s (id)
  on conflict (session_id, criterion_id) do nothing$$);
select pg_temp.sudo($$insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select rc.session_id, rc.branch_id, rc.id, sa.id, 'DA_DANH_GIA',
         case when sa.student_id = pg_temp.st(2) then 3 when rc.session_id = pg_temp.s('p', 3) then 2 else 4 end
    from app.session_review_criterion rc
    join app.session_attendance sa on sa.session_id = rc.session_id
     and (sa.student_id = pg_temp.st(1) or (sa.student_id = pg_temp.st(2) and rc.session_id = pg_temp.s('p', 1)))
   where rc.session_id in (pg_temp.s('p', 1), pg_temp.s('p', 2), pg_temp.s('p', 3))
  on conflict (session_criterion_id, attendance_id) do update set state = 'DA_DANH_GIA', score = excluded.score$$);
-- Buổi 2 và 3 là bài kiểm tra thang 10. Buổi 2: a 7, b 8. Buổi 3: a 9, b 9 (đồng hạng). Em c vắng nhưng có dòng điểm: không được tính.
select pg_temp.sudo($$update app.class_session set type_code = 'KIEM_TRA' where id in (pg_temp.s('p', 2), pg_temp.s('p', 3))$$);
select pg_temp.sudo($$insert into app.session_exam (session_id, branch_id, scope_text, max_score, entry_mode) values
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), 'Chương giả 1', 10, 'TONG'), (pg_temp.s('p', 3), pg_temp.cs('CS1'), 'Chương giả 2', 10, 'TONG')$$);
select pg_temp.sudo($$insert into app.exam_score (attendance_id, session_id, branch_id, total_score, graded)
  select sa.id, sa.session_id, sa.branch_id, v.score, true
    from (values (2, 1, 7), (2, 2, 8), (3, 1, 9), (3, 2, 9), (3, 3, 10)) as v (n, stu, score)
    join app.session_attendance sa on sa.session_id = pg_temp.s('p', v.n) and sa.student_id = pg_temp.st(v.stu)$$);
-- Phiếu: buổi 1 do giáo viên xuất, buổi 2 do CSKH xuất thay.
select pg_temp.sudo($$insert into app.session_student_review (attendance_id, session_id, branch_id, teacher_comment, exported, exported_by, exported_at)
  select sa.id, sa.session_id, sa.branch_id, 'Lời nhắn giả ' || v.n, true, pg_temp.uid(v.who), now()
    from (values (1, 'gv1'), (2, 'cskh1')) as v (n, who)
    join app.session_attendance sa on sa.session_id = pg_temp.s('p', v.n) and sa.student_id = pg_temp.st(1)
  on conflict (attendance_id) do update set teacher_comment = excluded.teacher_comment, exported = true,
    exported_by = excluded.exported_by, exported_at = excluded.exported_at$$);

create function pg_temp.d(p_n integer, p_from date default null, p_to date default null) returns jsonb language sql as $$
  select app.teacher_student_dashboard(pg_temp.c('p'), pg_temp.st(p_n), p_from, p_to) $$;
create function pg_temp.ds(p_n integer, p_session integer) returns jsonb language sql as $$
  select x from jsonb_array_elements(pg_temp.d(p_n) -> 'sessions') x where (x ->> 'session_id')::uuid = pg_temp.s('p', p_session) $$;
create function pg_temp.ex(p_n integer, p_session integer) returns jsonb language sql as $$
  select x from jsonb_array_elements(pg_temp.d(p_n) -> 'exams' -> 'rows') x where (x ->> 'session_id')::uuid = pg_temp.s('p', p_session) $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- ================= Điểm danh =================
select is(jsonb_array_length(pg_temp.d(1) -> 'sessions'), 3, 'Ba buổi của em, trong phạm vi');
select is(pg_temp.d(1) -> 'sessions' -> 0 ->> 'session_id', pg_temp.s('p', 1)::text, 'Buổi cũ đứng trước');
select is(pg_temp.d(3) -> 'attendance_counts' -> 'VANG_CO_PHEP' ->> 'count', '2', 'Đếm vắng có phép');
select is(pg_temp.d(3) -> 'attendance_counts' -> 'VANG_CO_PHEP' -> 'session_nos', '[2, 3]'::jsonb, 'Số buổi vắng, cũ trước');
select is(pg_temp.d(3) -> 'absent_streak', '{"count": 3, "session_nos": [1, 2, 3]}'::jsonb, 'Chuỗi vắng liên tiếp gồm cả hai loại vắng');
select is(pg_temp.d(1) -> 'absent_streak', '{"count": 0, "session_nos": []}'::jsonb, 'Buổi gần nhất có mặt: không có chuỗi vắng');
-- Vắng, đi học, rồi lại vắng: chuỗi chỉ tính từ sau lần đi học.
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'CO_MAT' where session_id = pg_temp.s('p', 2) and student_id = pg_temp.st(3)$$);
select is(pg_temp.d(3) -> 'absent_streak', '{"count": 1, "session_nos": [3]}'::jsonb, 'Chuỗi vắng đứt ở buổi đi học');
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'VANG_CO_PHEP' where session_id = pg_temp.s('p', 2) and student_id = pg_temp.st(3)$$);
select is(pg_temp.d(3, pg_temp.past() + 14) -> 'absent_streak' ->> 'count', '3', 'Chuỗi vắng không bị khoảng lọc cắt');
select is(jsonb_array_length(pg_temp.d(3, pg_temp.past() + 14) -> 'sessions'), 1, 'Khoảng lọc áp cho danh sách buổi');
select is(pg_temp.ds(1, 1) -> 'class_attendance', '{"present": 2, "total": 3, "rate": 66.7}'::jsonb, 'Tỷ lệ đi học của lớp theo buổi (R-GV-26)');

-- ================= Nhận xét =================
select is((pg_temp.ds(1, 1) -> 'groups' -> 'own' ->> 'THAI_DO')::numeric, 4.00, 'Điểm nhóm của em');
select is((pg_temp.ds(1, 1) -> 'groups' -> 'class' ->> 'THAI_DO')::numeric, 3.50, 'Điểm nhóm của lớp');
select is(pg_temp.ds(3, 1) -> 'groups' -> 'own' ->> 'THAI_DO', null, 'Em vắng không có điểm nhóm (R-GV-04)');
-- Xu hướng (migration 752): N đặt rõ trong bài, không dựa vào mặc định. Em a: 4, 4, 2 (cũ trước).
create function pg_temp.trend_set(p_window text) returns void language plpgsql as $$
begin
  perform pg_temp.sudo(format($q$select set_config('hmt.migration', 'on', true);
    update app.setting_def set value = case key when 'teacher_trend_review_window' then %L else '0.1' end
     where key in ('teacher_trend_review_window', 'teacher_trend_review_delta');
    select set_config('hmt.migration', '', true)$q$, p_window));
end $$;
grant execute on function pg_temp.trend_set(text) to public;
select pg_temp.trend_set('1');
select is((pg_temp.d(1) -> 'review_change' ->> 'diff')::numeric, -2.0, 'Xu hướng N=1: buổi gần nhất so với buổi trước');
select is(pg_temp.d(1) -> 'review_change' ->> 'trend', 'GIAM', 'Xu hướng: giảm');
select pg_temp.trend_set('2');
select is((pg_temp.d(1) -> 'review_change' ->> 'diff')::numeric, -1.0, 'Xu hướng N=2: đợt trước chỉ có một buổi thì lấy số đang có');
select is(
  pg_temp.d(1) -> 'review_change' ->> 'diff',
  (select r ->> 'trend_diff' from jsonb_array_elements(app.teacher_class_student_stats(pg_temp.c('p')) -> 'rows') r
    where (r ->> 'student_id')::uuid = pg_temp.st(1)),
  'Mức chênh khớp tab Học sinh');
select pg_temp.trend_set('5');
select is(pg_temp.d(1) -> 'review_change' ->> 'diff', null, 'Chưa có đợt trước: không có mức chênh');
select is(pg_temp.d(3) -> 'review_change', '{"diff": null, "trend": null, "window": 5}'::jsonb, 'Em không có điểm nhận xét: để trống');
select ok(jsonb_array_length(pg_temp.d(1) -> 'criteria') > 0, 'Có từng tiêu chí');
select is((select (x ->> 'own_avg')::numeric from jsonb_array_elements(pg_temp.d(1) -> 'criteria') x limit 1), 3.33, 'Tiêu chí: TB của em (4, 4, 2)');
select is((select (x ->> 'class_avg')::numeric from jsonb_array_elements(pg_temp.d(1) -> 'criteria') x limit 1), 3.25, 'Tiêu chí: TB lớp (4, 4, 2, 3)');
-- Đối chiếu với nơi định nghĩa chung: TB các ô theo tiêu chí phải bằng TB nhận xét của teacher_class_student_stats.
select is(
  (select round(avg((x ->> 'own_avg')::numeric), 1) from jsonb_array_elements(pg_temp.d(1) -> 'criteria') x),
  (select round((r ->> 'review_avg')::numeric, 1) from jsonb_array_elements(app.teacher_class_student_stats(pg_temp.c('p')) -> 'rows') r
    where (r ->> 'student_id')::uuid = pg_temp.st(1)),
  'Từng tiêu chí khớp điểm nhận xét TB chung');

-- ================= BTVN =================
select is(pg_temp.ds(1, 1) -> 'homework' ->> 'status_code', 'DA_CHAM', 'BTVN của em ở buổi giao');
select is((pg_temp.ds(1, 1) -> 'homework' ->> 'class_avg')::numeric, 4.00, 'BTVN: Không làm không kéo điểm TB lớp (R-GV-12)');

-- ================= Kiểm tra =================
select is(jsonb_array_length(pg_temp.d(1) -> 'exams' -> 'rows'), 2, 'Hai bài kiểm tra');
select is(pg_temp.ex(1, 2) ->> 'rank', '2', 'Hạng 2 khi một em cao hơn');
select is(pg_temp.ex(1, 3) ->> 'rank', '1', 'Đồng điểm thì đồng hạng');
select is(pg_temp.ex(2, 3) ->> 'rank', '1', 'Đồng hạng cho cả hai em');
select is(pg_temp.ex(1, 3) ->> 'graded_count', '2', 'Điểm của em vắng không được đếm (R-GV-04)');
select is((pg_temp.ex(1, 3) ->> 'class_avg')::numeric, 9.00, 'TB lớp không gồm điểm của em vắng');
select is((pg_temp.ex(1, 2) ->> 'diff')::numeric, -0.50, 'So với lớp');
select is(pg_temp.ex(3, 3) ->> 'score', null, 'Em vắng buổi kiểm tra không có điểm');
select is(pg_temp.ex(3, 3) ->> 'rank', null, 'Em vắng không có hạng');
select is((pg_temp.d(1) -> 'exams' -> 'summary' ->> 'avg')::numeric, 8.00, 'Điểm kiểm tra TB của em');
select is(pg_temp.d(1) -> 'exams' -> 'distribution' ->> 'own_bin', '5', 'Phổ điểm: em ở khoảng 9 đến 10');
select is(pg_temp.d(1) -> 'exams' -> 'distribution' -> 'bins' -> 4 ->> 'count', '2', 'Phổ điểm: đếm số em, không trả tên');
select pg_temp.sudo($$update app.session_exam set max_score = 20 where session_id = pg_temp.s('p', 3)$$);
select is(pg_temp.d(1) -> 'exams' -> 'summary' ->> 'avg', null, 'Khác thang điểm: không tự quy đổi');
select is(pg_temp.d(1) -> 'exams' -> 'distribution', 'null'::jsonb, 'Bài gần nhất không phải thang 10: không có phổ điểm');
select pg_temp.sudo($$update app.session_attendance set is_trial = true where session_id = pg_temp.s('p', 2) and student_id = pg_temp.st(2)$$);
select is(pg_temp.ex(1, 2) ->> 'rank', '1', 'Học thử không vào xếp hạng');
select is(pg_temp.ex(2, 2) ->> 'rank', null, 'Em học thử không có hạng');

-- RS-30-44 (1): bài kiểm tra nhận theo form điểm (app.session_is_exam), nên gồm cả giữa kỳ, cuối kỳ (mig 305).
select pg_temp.sudo($$update app.class_session set type_code = 'KT_GIUA_KY' where id = pg_temp.s('p', 2)$$);
select is(pg_temp.ex(1, 2) ->> 'session_id', pg_temp.s('p', 2)::text, 'Bài kiểm tra giữa kỳ có trong danh sách');
select pg_temp.sudo($$update app.class_session set type_code = 'KT_CUOI_KY' where id = pg_temp.s('p', 3)$$);
select is(pg_temp.ex(1, 3) ->> 'session_id', pg_temp.s('p', 3)::text, 'Bài kiểm tra cuối kỳ có trong danh sách');
select is(jsonb_array_length(pg_temp.d(1) -> 'exams' -> 'rows'), 2, 'Buổi thường (form 9 tiêu chí) không tính là bài kiểm tra');

-- ================= Lời nhắn =================
select is(jsonb_array_length(pg_temp.d(1) -> 'messages'), 2, 'Chỉ buổi đã xuất phiếu (R-GV-22)');
select is(pg_temp.d(1) -> 'messages' -> 0 ->> 'exported_by_name', 'Giả cskh1', 'Mới trước, có tên người xuất');
select is(pg_temp.d(1) -> 'messages' -> 0 ->> 'is_substitute', 'true', 'CSKH xuất là xuất thay');
select is(pg_temp.d(1) -> 'messages' -> 1 ->> 'is_substitute', 'false', 'Giáo viên của buổi xuất không phải xuất thay');
select is(pg_temp.d(2) -> 'messages', '[]'::jsonb, 'Em chưa được xuất phiếu: không có lời nhắn');

-- ================= Không lộ dữ liệu (R-GV-13, R-DD-05) =================
select ok(pg_temp.d(2)::text !~* '(BI_MAT_VAN_HANH|ops_note|contact_reason|phone|parent_id|0900738001|Phụ huynh giả|tuition|balance|price)', 'Không có ghi chú vận hành, phụ huynh, số điện thoại, tiền');
select ok(pg_temp.d(1)::text not like '%Em giả GV207 2%' and pg_temp.d(1)::text not like '%' || pg_temp.st(2)::text || '%', 'Không có tên hay mã của em khác');

-- ================= Quyền =================
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select pg_temp.d(1)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: người không có quyền xem lớp');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select pg_temp.d(1)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không được phân công lớp');
select is(pg_temp.err($$select app.teacher_student_dashboard(pg_temp.c('q'), pg_temp.st(1))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: em không thuộc lớp mình dạy');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.student_exams('00000000-0000-0000-0000-000000000000', '{}')$$), '42501', 'Chặn: hàm nội bộ không cấp cho người dùng');
select is(pg_temp.err($$select * from app.session_exam_graded('00000000-0000-0000-0000-000000000000')$$), '42501', 'Chặn: không đọc được điểm thô của lớp');
set local role anon;
select is(pg_temp.err($$select app.teacher_student_dashboard('00000000-0000-0000-0000-000000000000', '00000000-0000-0000-0000-000000000000')$$), '42501', 'Chặn: chưa đăng nhập');

select * from finish();
rollback;
