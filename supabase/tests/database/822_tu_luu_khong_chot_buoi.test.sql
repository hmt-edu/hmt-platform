-- Mig 822 (Chat 09/12/2026 02:48): tự lưu cổng Giáo viên gửi p_complete = false thì KHÔNG chốt buổi; gọi chốt (mặc định) thì Done như A-23-12. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m822.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m822.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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
-- p_start, p_end: giờ khung (808: tránh trùng giờ giáo viên).
create function pg_temp.mkclass(p_key text, p_type text, p_first date, p_total integer, p_teacher text default 'gv1', p_start text default '18:00', p_end text default '19:30') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', p_type, 'level_code', case when p_type = 'LR' then null else 'A' end, 'max_students', 0, 'start_date', p_first,
    'total_sessions', p_total,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', p_start, 'end_time', p_end, 'repeat_weeks', 1,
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
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSM822' || p_n $$;
-- Ghi danh giả; p_old = true thì lùi ngày tạo 60 ngày (tắt tạm trigger điền cột chuẩn) để vào được danh sách buổi quá khứ (R-GIO-02).
create function pg_temp.mke(p_key text, p_n integer, p_old boolean, p_hours numeric) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDM' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  if p_old then
    alter table app.enrollment disable trigger enrollment_fill_standard;
    update app.enrollment set created_at = now() - interval '60 days' where id = v_id;
    alter table app.enrollment enable trigger enrollment_fill_standard;
  end if;
  insert into en values (p_key, v_id);
  if p_hours <> 0 then
    perform app.add_opening_hours(v_id, p_hours, 'DOT-M822');
  end if;
end $$;
grant execute on all functions in schema pg_temp to public;

create function pg_temp.req(p_key text) returns uuid language sql stable security definer as $$ select id from app.session_request where coalesce(reason, note) = p_key $$;
grant execute on function pg_temp.req(text) to public;
-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).


-- Ba em giả (cần hồ sơ học sinh), hai em xếp vào lớp tương lai đã duyệt 'f' (giáo viên gv1).

-- D2 (migration 103): Done cần nhận xét 9 tiêu chí. Hàm giả này chụp tiêu chí, chấm mức 3 cho mọi em có mặt và thêm một dòng nội dung buổi (Q-231), để các bài D1c thử Done và trừ giờ.
create function pg_temp.fillreview(p_session uuid) returns void language plpgsql security definer as $$
begin
  insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select s.id, s.branch_id, rc.id, rc.group_code, rc.name, rc.sort_order
    from app.class_session s join app.class c on c.id = s.class_id
    join lateral app.review_criteria_for_subject(c.subject_code) rc on true
   where s.id = p_session
  on conflict do nothing;
  insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select sa.session_id, sa.branch_id, rc.id, sa.id, 'DA_DANH_GIA', 3
    from app.session_attendance sa join app.session_review_criterion rc on rc.session_id = sa.session_id
   where sa.session_id = p_session and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
  on conflict do nothing;
  -- GV (migration 107, Q-231): buổi thường cần ít nhất một dòng nội dung buổi mới Done được.
  insert into app.session_content_line (session_id, branch_id, sort_order, line_text)
  select s.id, s.branch_id, 1, 'Nội dung buổi giả' from app.class_session s where s.id = p_session
  on conflict do nothing;
  -- Mig 873 (14/12): buổi thường phải chọn Giao / Không giao BTVN mới đủ bước nội dung; bài này không bàn về BTVN nên chọn Không giao.
  insert into app.session_content (session_id, branch_id, homework_mode)
  select s.id, s.branch_id, 'KHONG_GIAO' from app.class_session s where s.id = p_session
  on conflict (session_id) do update set homework_mode = case when app.session_content.homework_text is null then 'KHONG_GIAO' else 'GIAO' end;
end $$;
grant execute on all functions in schema pg_temp to public;
-- Bốn em giả: 1 (1,5 giờ), 2 (10 giờ), 3 (1,5 giờ ghi danh cũ + 10 giờ ghi danh mới), 4 (1,5 giờ).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHM8221', 'Phụ huynh giả M822', '0900822001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSM822' || n, (select id from app.parent where code = 'PHM8221'), 'Em giả M822 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 6) n$$);
select pg_temp.sudo($$update app.setting_def set value = 'false' where key = 'session_done_requires_review'$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('g', 'CB', pg_temp.past(), 4);
select pg_temp.mkclass('h', 'CB', pg_temp.past(), 4, 'gv2');  -- 808: giáo viên khác, tránh trùng giờ gv1
select pg_temp.mkclass('k', 'CB', pg_temp.past(), 4, 'gv1', '20:00', '21:30');  -- 808: gv1 cần dạy lớp K, đổi giờ tránh trùng lớp G
select pg_temp.sudo($$select pg_temp.mke('a', 1, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('b', 2, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('c', 3, true, 1.5)$$);
select pg_temp.sudo($$select pg_temp.mke('d', 3, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('e', 4, true, 10)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('a'), pg_temp.c('g'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('b'), pg_temp.c('g'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('c'), pg_temp.c('h'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('d'), pg_temp.c('h'), pg_temp.past() + 7);
select app.assign_enrollment_class(pg_temp.e('e'), pg_temp.c('k'), pg_temp.past());

-- ================= Mig 822: tự lưu (p_complete = false) không chốt buổi =================
select is(app.close_session(pg_temp.s('g', 1)), 2, 'Chốt danh sách buổi 1 lớp G: hai em');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select app.save_session_content(pg_temp.s('g', 1), array['Dòng một'], null, null, null, false, 'KHONG_GIAO');
select app.save_attendance_teacher(pg_temp.s('g', 1), jsonb_build_array(
  jsonb_build_object('student_id', pg_temp.st(1), 'status_code', 'CO_MAT', 'base_marked_at', null),
  jsonb_build_object('student_id', pg_temp.st(2), 'status_code', 'CO_MAT', 'base_marked_at', null)), false);
select is((select status_code from app.class_session where id = pg_temp.s('g', 1)), 'DA_CHOT',
  'Tự lưu điểm danh đủ và nội dung (không chốt): buổi vẫn Đã chốt, chưa Done');
select is((select count(*)::integer from app.hour_ledger where session_id = pg_temp.s('g', 1) and entry_type = 'TRU_BUOI'), 0,
  'Tự lưu không chốt: chưa trừ giờ');
select lives_ok($$select app.save_session_content(pg_temp.s('g', 1), array['Dòng một', 'Dòng hai'], null, null, null, false, 'KHONG_GIAO')$$,
  'Gõ tiếp sau lần tự lưu trước: vẫn lưu được (buổi chưa bị khoá)');
select is((select count(*)::integer from app.session_content_line where session_id = pg_temp.s('g', 1) and is_active), 2,
  'Dòng gõ thêm đã vào');
-- Chốt buổi khi giáo viên bấm «Tiếp: Nhận xét»: danh sách rỗng, p_complete = true.
select is(app.save_attendance_teacher(pg_temp.s('g', 1), '[]'::jsonb, true) ->> 'saved', '0', 'Gọi chốt buổi: không ghi ô nào');
select is((select status_code from app.class_session where id = pg_temp.s('g', 1)), 'DONE', 'Gọi chốt buổi khi đủ bước: buổi Done như cũ');
select is((select count(*)::integer from app.hour_ledger where session_id = pg_temp.s('g', 1) and entry_type = 'TRU_BUOI'), 2,
  'Done do gọi chốt: trừ giờ mỗi em một dòng');

-- ================= Lời gọi cũ (không gửi p_complete) chốt buổi như trước =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(app.close_session(pg_temp.s('k', 1)), 1, 'Chốt danh sách buổi 1 lớp K: một em');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select app.save_attendance_teacher(pg_temp.s('k', 1), jsonb_build_array(
  jsonb_build_object('student_id', pg_temp.st(4), 'status_code', 'CO_MAT', 'base_marked_at', null)));
select is((select status_code from app.class_session where id = pg_temp.s('k', 1)), 'DA_CHOT', 'Điểm danh xong, chưa có nội dung: chưa Done');
select app.save_session_content(pg_temp.s('k', 1), array['Nội dung'], null, null, null, true, 'KHONG_GIAO');
select is((select status_code from app.class_session where id = pg_temp.s('k', 1)), 'DONE',
  'Lưu nội dung không gửi p_complete (mặc định chốt): buổi Done ngay như A-23-12');
select is(pg_temp.err($$select app.save_attendance_teacher(pg_temp.s('k', 1), '[]'::jsonb, false)$$), 'HMT_BUOI_DA_DONE',
  'Buổi đã Done: tự lưu (không chốt) vẫn bị chặn như cũ');

-- ================= Thư Chat 03:14: lưu chấm (tự lưu) không chốt buổi; gọi chốt thì Done =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(app.close_session(pg_temp.s('h', 1)), 1, 'Chốt danh sách buổi 1 lớp H: một em');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select app.save_attendance_teacher(pg_temp.s('h', 1), jsonb_build_array(
  jsonb_build_object('student_id', pg_temp.st(3), 'status_code', 'CO_MAT', 'base_marked_at', null)), false);
select app.save_session_content(pg_temp.s('h', 1), array['Nội dung'], null, null, null, false, 'KHONG_GIAO');
select is((select status_code from app.class_session where id = pg_temp.s('h', 1)), 'DA_CHOT', 'Lớp H: đủ bước nhưng tự lưu, chưa Done');
select lives_ok($$select app.save_review_grading(pg_temp.s('h', 1), '[]'::jsonb, '[]'::jsonb, '[]'::jsonb, false)$$,
  'Tự lưu nhận xét (không chốt): lưu được');
select is((select status_code from app.class_session where id = pg_temp.s('h', 1)), 'DA_CHOT',
  'Lưu chấm nhận xét với p_complete = false khi đủ bước: buổi vẫn Chốt lịch');
select is(pg_temp.err($$select app.save_homework_grading(pg_temp.s('h', 1), '[]'::jsonb, false)$$), 'HMT_KHONG_CO_BTVN_DE_CHAM',
  'Chấm BTVN nhận p_complete, luật cũ giữ nguyên (buổi đầu không có BTVN để chấm)');
select is(pg_temp.err($$select app.save_exam_grading(pg_temp.s('h', 1), '[]'::jsonb, '[]'::jsonb, false)$$) is not null, true,
  'Chấm kiểm tra nhận p_complete, luật cũ giữ nguyên (buổi thường không chấm điểm kiểm tra)');
select is((select status_code from app.class_session where id = pg_temp.s('h', 1)), 'DA_CHOT', 'Sau các lần bị chặn: vẫn Chốt lịch');
select app.save_review_grading(pg_temp.s('h', 1), '[]'::jsonb, '[]'::jsonb, '[]'::jsonb, true);
select is((select status_code from app.class_session where id = pg_temp.s('h', 1)), 'DONE',
  'Lưu chấm nhận xét với p_complete = true (lời gọi cũ, nhập thay): buổi Done như A-23-12');

-- ================= Quyền: chữ ký mới vẫn chỉ cho người đăng nhập =================
select ok(not has_function_privilege('anon', 'app.save_session_content(uuid, text[], text, integer, text, boolean, text)', 'execute'),
  'Khách chưa đăng nhập không gọi được hàm lưu nội dung');
select ok(not has_function_privilege('anon', 'app.save_attendance_teacher(uuid, jsonb, boolean)', 'execute'),
  'Khách chưa đăng nhập không gọi được hàm lưu điểm danh');
select is((select count(*)::integer from pg_proc where proname in ('save_session_content', 'save_attendance_teacher', 'set_attendance_teacher',
  'save_review_grading', 'save_homework_grading', 'save_exam_grading') and pronamespace = 'app'::regnamespace), 6, 'Mỗi hàm chỉ còn một bản (không có bản trùng tên khiến giao diện gọi nhầm)');

select * from finish();
rollback;
