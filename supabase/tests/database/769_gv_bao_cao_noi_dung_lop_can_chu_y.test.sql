-- B-30-35 (migration 769): app.teacher_report_content_attention, GV2-07 «Báo cáo của tôi»: khâu «Nội dung buổi» (đúng hạn, trễ, chưa xong, trễ TB)
-- và thẻ «Lớp cần chú ý» (ngưỡng tham số QT-09, mặc định 70% chuyên cần, 70% làm BTVN). Dựng dữ liệu như bài 768. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d769.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d769.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSB7690' || p_n $$;
-- Ghi danh giả; p_old = true thì lùi ngày tạo 60 ngày (tắt tạm trigger điền cột chuẩn) để vào được danh sách buổi quá khứ (R-GIO-02).
create function pg_temp.mke(p_key text, p_n integer, p_old boolean, p_hours numeric) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDB769' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  if p_old then
    alter table app.enrollment disable trigger enrollment_fill_standard;
    update app.enrollment set created_at = now() - interval '60 days' where id = v_id;
    alter table app.enrollment enable trigger enrollment_fill_standard;
  end if;
  insert into en values (p_key, v_id);
  if p_hours <> 0 then
    perform app.add_opening_hours(v_id, p_hours, 'DOT-D769');
  end if;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;

-- ---------- Hồ sơ giả ----------
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHB7691', 'Phụ huynh giả GV769', '0900769001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSB7690' || n, (select id from app.parent where code = 'PHB7691'), 'Em giả GV769 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 3) n$$);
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

create function pg_temp.x(p_class uuid default null) returns jsonb language sql as $$ select app.teacher_report_content_attention(pg_temp.pm(), p_class, null) $$;
-- Ghi giờ lưu nội dung đầu tiên của buổi (tắt tạm trigger điền cột chuẩn để đặt created_at). Gọi qua pg_temp.sudo.
create function pg_temp.content_at(p_session uuid, p_at timestamptz) returns void language plpgsql as $$
begin
  insert into app.session_content (session_id, branch_id) values (p_session, pg_temp.cs('CS1')) on conflict (session_id) do nothing;
  alter table app.session_content disable trigger session_content_fill_standard;
  update app.session_content set created_at = p_at where session_id = p_session;
  alter table app.session_content enable trigger session_content_fill_standard;
end $$;
create function pg_temp.set_num(p_key text, p_value text) returns void language plpgsql as $$
begin
  perform set_config('hmt.migration', 'on', true);
  update app.setting_def set value = p_value where key = p_key;
  perform set_config('hmt.migration', '', true);
end $$;
grant execute on all functions in schema pg_temp to public;

-- Nội dung buổi (hạn = kết thúc + 8 giờ): buổi 1 lưu +1 giờ (đúng hạn), buổi 2 lưu +10 giờ (trễ 2 giờ), buổi 3 và q1 chưa có (quá hạn).
select pg_temp.sudo($$select pg_temp.content_at(pg_temp.s('p', 1), pg_temp.en0(pg_temp.s('p', 1)) + interval '1 hour')$$);
select pg_temp.sudo($$select pg_temp.content_at(pg_temp.s('p', 2), pg_temp.en0(pg_temp.s('p', 2)) + interval '10 hours')$$);

select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
-- ================= Khâu «Nội dung buổi» =================
select is(pg_temp.x() -> 'content_stage', '{"on_time": 1, "late": 1, "missing": 2, "pending": 0, "late_avg_hours": 2.0}'::jsonb,
          'Nội dung buổi: 1 đúng hạn, 1 trễ (TB 2,0 giờ), 2 chưa xong (buổi 3 lớp p, buổi trợ giảng q)');
select is(pg_temp.x(pg_temp.c('q')) -> 'content_stage', '{"on_time": 0, "late": 0, "missing": 1, "pending": 0, "late_avg_hours": null}'::jsonb,
          'Nội dung buổi: lọc lớp q chỉ còn buổi q1');
-- Buổi Kiểm tra: nội dung Tuỳ chọn, chưa có thì không tính; có thì tính như thường.
select pg_temp.sudo($$update app.class_session set review_form = 'DIEM' where id = pg_temp.s('p', 3)$$);
select is((pg_temp.x() -> 'content_stage' ->> 'missing')::int, 1, 'Nội dung buổi: buổi Kiểm tra chưa có nội dung thì không tính');
select pg_temp.sudo($$select pg_temp.content_at(pg_temp.s('p', 3), pg_temp.en0(pg_temp.s('p', 3)) + interval '2 hours')$$);
select is((pg_temp.x() -> 'content_stage' ->> 'on_time')::int, 2, 'Nội dung buổi: buổi Kiểm tra đã có nội dung thì tính đúng hạn');
-- Buổi không có giờ xong từng việc (Done trước mig 722): không áp dụng, như ba khâu của giáo viên.
select pg_temp.sudo($$update app.class_session set attendance_done_at = null where id = pg_temp.s('q', 1)$$);
select is((pg_temp.x() -> 'content_stage' ->> 'missing')::int, 0, 'Nội dung buổi: buổi không có giờ xong từng việc thì không áp dụng');
select pg_temp.sudo($$update app.class_session set attendance_done_at = pg_temp.st0(id) + interval '5 minutes' where id = pg_temp.s('q', 1)$$);

-- ================= Thẻ «Lớp cần chú ý» =================
-- Lớp p: chuyên cần 8/9 = 88,9%; BTVN 1/2 = 50,0% (em c Không áp dụng không tính). Lớp q: chưa có số liệu.
select is((pg_temp.x() -> 'attention' ->> 'attendance_rate_min')::numeric, 70::numeric, 'Lớp cần chú ý: ngưỡng chuyên cần mặc định 70%');
select is((pg_temp.x() -> 'attention' ->> 'homework_rate_min')::numeric, 70::numeric, 'Lớp cần chú ý: ngưỡng làm BTVN mặc định 70%');
select is(pg_temp.x() -> 'attention' -> 'classes',
          jsonb_build_array(jsonb_build_object('class_id', pg_temp.c('p'), 'class_code', (select code from app.class where id = pg_temp.c('p')),
                                               'attendance_rate', 88.9, 'homework_rate', 50.0, 'reasons', jsonb_build_array('BTVN_THAP'))),
          'Lớp cần chú ý: lớp p vì làm BTVN 50% dưới 70%; lớp q chưa có số liệu thì không gắn');
select pg_temp.sudo($$select pg_temp.set_num('teacher_class_attention_attendance_min', '90')$$);
select is(pg_temp.x() -> 'attention' -> 'classes' -> 0 -> 'reasons', '["CHUYEN_CAN_THAP", "BTVN_THAP"]'::jsonb,
          'Lớp cần chú ý: Admin nâng ngưỡng chuyên cần lên 90% thì thêm lý do chuyên cần thấp');
select pg_temp.sudo($$select pg_temp.set_num('teacher_class_attention_attendance_min', '70')$$);
select pg_temp.sudo($$select pg_temp.set_num('teacher_class_attention_homework_min', '40')$$);
select is(pg_temp.x() -> 'attention' -> 'classes', '[]'::jsonb, 'Lớp cần chú ý: hạ ngưỡng BTVN xuống 40% thì không còn lớp nào');
select pg_temp.sudo($$select pg_temp.set_num('teacher_class_attention_homework_min', '70')$$);
select is(pg_temp.x(pg_temp.c('q')) -> 'attention' -> 'classes', '[]'::jsonb, 'Lớp cần chú ý: lọc lớp q thì không có lớp p');

-- ================= Admin sửa ngưỡng trên màn Tham số (QT-09, app.set_setting) =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.set_setting('teacher_class_attention_homework_min', '40')$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn: giáo viên không sửa được ngưỡng Lớp cần chú ý');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err($$select app.set_setting('teacher_class_attention_homework_min', '101')$$), 'HMT_CAI_DAT_NGOAI_KHOANG',
          'Chặn: ngưỡng làm BTVN ngoài 0–100');
select is(pg_temp.err($$select app.set_setting('teacher_class_attention_attendance_min', '-1')$$), 'HMT_CAI_DAT_NGOAI_KHOANG',
          'Chặn: ngưỡng chuyên cần ngoài 0–100');
select is(pg_temp.err($$select app.set_setting('teacher_class_attention_homework_min', '40')$$), null, 'Admin sửa ngưỡng làm BTVN thành 40%');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.x() -> 'attention' -> 'classes', '[]'::jsonb, 'Hàm báo cáo đọc ngưỡng Admin vừa sửa: không còn lớp nào dưới 40%');
select is((pg_temp.x() -> 'attention' ->> 'homework_rate_min')::numeric, 40::numeric, 'Hàm báo cáo trả ngưỡng đang dùng 40%');
select pg_temp.sudo($$select pg_temp.set_num('teacher_class_attention_homework_min', '70')$$);

-- ================= R-GV-13 =================
select is(pg_temp.x()::text ~ '0900769001|Phụ huynh giả', false, 'R-GV-13: không trả SĐT, tên phụ huynh');

-- ================= Chỉ của mình, quyền =================
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.x() -> 'content_stage', '{"on_time": 0, "late": 0, "missing": 1, "pending": 0, "late_avg_hours": null}'::jsonb,
          'Chỉ của mình: gv2 chỉ thấy buổi q1');
select is(pg_temp.x() -> 'attention' -> 'classes', '[]'::jsonb, 'Chỉ của mình: gv2 không thấy lớp p');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is((pg_temp.x() -> 'content_stage' ->> 'missing')::int, 0, 'Chỉ của mình: quản lý cơ sở không dạy thì trống');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select pg_temp.x()$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: không có quyền Điểm danh · Xem');
reset role;
select is(has_function_privilege('anon', 'app.teacher_report_content_attention(date, uuid, text)', 'execute'), false, 'Chặn: anon không gọi được');

select * from finish();
rollback;
