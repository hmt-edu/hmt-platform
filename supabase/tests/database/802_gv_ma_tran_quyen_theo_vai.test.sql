-- B-30-28 (Chat 22:22, việc đêm mục 2): ma trận quyền cổng Giáo viên theo VAI: giáo viên, trợ giảng, Admin, Vận hành (CSKH), Kế toán,
-- quản lý cơ sở, Sale, không vai trò. Mở rộng bài 799: thêm Kế toán, hồ sơ học sinh dạng bảng số, hàm theo buổi, 13 hàm «của tôi»/báo cáo/ticket
-- (không lộ lớp p), ghi ticket ngoài phạm vi (R-GV-25). Phần dựng chép từ bài 799. Dữ liệu giả.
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
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('noone'), ('ta1'), ('gv3'), ('kt1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('noone', 'CS1'), ('ta1', 'CS1'), ('gv3', 'CS1'), ('kt1', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('ta1', 'TA'), ('gv3', 'TEACHER'), ('kt1', 'ACCOUNTANT')) as v (key, role) on v.key = u.key;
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

select pg_temp.sudo($$update app.class_slot set assistant_id = pg_temp.uid('ta1') where class_id = pg_temp.c('p')$$);
select pg_temp.sudo($$update app.class_session set teacher_id = pg_temp.uid('gv3') where id = pg_temp.s('p', 2)$$);

-- Gọi một hàm đọc của cổng Giáo viên cho lớp p; trả null nếu đọc được, mã lỗi nếu bị chặn.
create function pg_temp.read_p(p_fn text) returns text language sql as $$
  select pg_temp.err(format(case p_fn
    when 'overview' then 'select app.teacher_class_overview(%L)'
    when 'progress' then 'select app.teacher_class_progress(%L)'
    when 'trend' then 'select app.teacher_class_review_trend(%L, 10, null, null)'
    when 'stats' then 'select app.teacher_class_student_stats(%L, null, null)'
    when 'homework' then 'select app.teacher_class_homework(%L, 50, 0, null, null)'
    when 'profile' then 'select app.teacher_student_profile(%L, ''' || pg_temp.st(1) || ''')'
  end, pg_temp.c('p'))) $$;
create function pg_temp.fns() returns text[] language sql immutable as $$ select array['overview', 'progress', 'trend', 'stats', 'homework', 'profile'] $$;
-- Mọi hàm đọc được (null) hoặc mọi hàm bị chặn đúng HMT_KHONG_CO_QUYEN.
create function pg_temp.all_ok() returns boolean language sql as $$ select bool_and(pg_temp.read_p(f) is null) from unnest(pg_temp.fns()) f $$;
create function pg_temp.all_blocked() returns boolean language sql as $$
  select bool_and(pg_temp.read_p(f) is not distinct from 'HMT_KHONG_CO_QUYEN') from unnest(pg_temp.fns()) f $$;
create function pg_temp.detail() returns text language sql as $$ select string_agg(f || '=' || coalesce(pg_temp.read_p(f), 'ok'), ', ') from unnest(pg_temp.fns()) f $$;
grant execute on all functions in schema pg_temp to public;

-- Mở rộng (B-30-28): thêm hồ sơ học sinh dạng bảng số vào nhóm hàm lớp.
create function pg_temp.read_p2(p_fn text) returns text language sql as $$
  select case when p_fn = 'dashboard' then pg_temp.err(format('select app.teacher_student_dashboard(%L, %L)', pg_temp.c('p'), pg_temp.st(1)))
              else pg_temp.read_p(p_fn) end $$;
create function pg_temp.fns2() returns text[] language sql immutable as $$
  select array['overview', 'progress', 'trend', 'stats', 'homework', 'profile', 'dashboard'] $$;
create function pg_temp.ok2() returns boolean language sql as $$ select bool_and(pg_temp.read_p2(f) is null) from unnest(pg_temp.fns2()) f $$;
create function pg_temp.blocked2() returns boolean language sql as $$
  select bool_and(pg_temp.read_p2(f) is not distinct from 'HMT_KHONG_CO_QUYEN') from unnest(pg_temp.fns2()) f $$;
create function pg_temp.detail2() returns text language sql as $$
  select string_agg(f || '=' || coalesce(pg_temp.read_p2(f), 'ok'), ', ') from unnest(pg_temp.fns2()) f $$;
-- Hàm theo buổi (buổi 1 lớp p, gv1 dạy): bảng điểm danh và danh sách em của buổi.
create function pg_temp.sess_detail() returns text language sql as $$
  select 'sheet=' || coalesce(pg_temp.err(format('select app.teacher_attendance_sheet(%L)', pg_temp.s('p', 1))), 'ok')
      || ', students=' || coalesce(pg_temp.err(format('select app.teacher_session_students(%L)', pg_temp.s('p', 1))), 'ok') $$;
-- Hàm «của tôi», báo cáo, ticket: kết quả (hoặc mã lỗi) của người gọi. Lộ = kết quả có mã lớp p hoặc mã ticket lớp p.
create temp table leak (fn text, res text);
grant all on leak to public;
create function pg_temp.my_all() returns void language plpgsql as $$
declare f text; r text;
begin
  delete from leak;
  foreach f in array array[
    format('select app.teacher_my_sessions(%L, %L, %L, 100, 0)', 'NGAY', pg_temp.past() - 7, pg_temp.past() + 60),
    'select app.teacher_my_classes(true, 100, 0)', 'select app.teacher_my_hours(null)', 'select app.teacher_week_summary()',
    'select app.teacher_reminders()', 'select app.teacher_my_pending_tests()',
    format('select app.teacher_report_summary(%L)', pg_temp.pm()), format('select app.teacher_report_sessions(%L)', pg_temp.pm()),
    format('select app.teacher_report_classes(%L)', pg_temp.pm()), format('select app.teacher_report_students(%L)', pg_temp.pm()),
    'select app.teacher_class_tickets(100)', 'select app.teacher_ticket_list(100)', 'select app.teacher_ticket_options()'] loop
    begin
      execute 'select (' || f || ')::text' into r;
    exception when others then
      r := 'LOI:' || coalesce(nullif(sqlerrm, ''), sqlstate);
    end;
    insert into leak values (substring(f from 'app\.([a-z_]+)'), r);
  end loop;
end $$;
create function pg_temp.tk() returns uuid language sql stable security definer as $$
  select id from app.ticket where title = 'Ticket giả B3028' $$;
create function pg_temp.leaked() returns text language sql as $$
  select coalesce(string_agg(fn, ', ' order by fn), '') from leak
   where res like '%' || pg_temp.c('p') || '%' or res like '%' || pg_temp.tk() || '%' $$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Ticket giả của gv1 ở lớp p (để thử đọc, ghi ngoài phạm vi) ----------
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select lives_ok(format($q$select app.teacher_create_ticket(jsonb_build_object('category_code', 'GV_10_01', 'class_id', %L,
  'title', 'Ticket giả B3028', 'description', 'x'))$q$, pg_temp.c('p')), 'Giáo viên lớp p gửi được ticket lớp mình');

-- ================= (1) Hàm lớp (6 hàm + hồ sơ học sinh dạng bảng số), thêm vai Kế toán =================
select ok(pg_temp.ok2(), 'Giáo viên khung giờ lớp p đọc được 7 hàm lớp: ' || pg_temp.detail2());
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
select ok(pg_temp.ok2(), 'Trợ giảng khung giờ lớp p đọc được 7 hàm lớp: ' || pg_temp.detail2());
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select ok(pg_temp.blocked2(), 'Chặn: giáo viên lớp khác: ' || pg_temp.detail2());
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select ok(pg_temp.blocked2(), 'Chặn: Vận hành (CSKH) không đọc qua cổng Giáo viên: ' || pg_temp.detail2());
select pg_temp.claims(pg_temp.uid('kt1'), 'aal1');
select ok(pg_temp.blocked2(), 'Chặn: Kế toán: ' || pg_temp.detail2());
select pg_temp.claims(pg_temp.uid('admin'), 'aal1');
select ok(pg_temp.blocked2(), 'Chặn: Admin không được phân công (xem ở CRM): ' || pg_temp.detail2());
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select ok(pg_temp.blocked2(), 'Chặn: tài khoản không vai trò: ' || pg_temp.detail2());

-- ================= (2) Hàm theo buổi =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.sess_detail(), 'sheet=ok, students=ok', 'Giáo viên dạy buổi đọc được bảng điểm danh, danh sách em');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select ok(pg_temp.sess_detail() !~ '=ok', 'Chặn: giáo viên lớp khác không đọc buổi lớp p: ' || pg_temp.sess_detail());
select pg_temp.claims(pg_temp.uid('kt1'), 'aal1');
select ok(pg_temp.sess_detail() !~ '=ok', 'Chặn: Kế toán không đọc buổi qua cổng Giáo viên: ' || pg_temp.sess_detail());
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select ok(pg_temp.sess_detail() !~ '=ok', 'Chặn: tài khoản không vai trò: ' || pg_temp.sess_detail());
-- Vai quản lý, vận hành, Admin, Sale: hàm buổi kiểm quyền Điểm danh · Xem theo ma trận (app.assert_session_access), in ra để đối chiếu, không chấm.
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select diag('Buổi lớp p, Sale: ' || pg_temp.sess_detail() || ' (Điểm danh · Xem: ' || coalesce(app.permission_scope('ATTENDANCE', 'XEM'), 'không') || ')');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select diag('Buổi lớp p, quản lý cơ sở: ' || pg_temp.sess_detail());
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select diag('Buổi lớp p, Vận hành (CSKH): ' || pg_temp.sess_detail());
select pg_temp.claims(pg_temp.uid('admin'), 'aal1');
select diag('Buổi lớp p, Admin: ' || pg_temp.sess_detail());

-- ================= (3) Hàm «của tôi», báo cáo, ticket: không lộ lớp p, ticket lớp p =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select pg_temp.my_all();
select ok(pg_temp.leaked() ~ 'teacher_class_tickets', 'Đối chứng: giáo viên lớp p thấy ticket lớp mình (bài lộ dữ liệu có hiệu lực)');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select pg_temp.my_all();
select is(pg_temp.leaked(), '', 'Giáo viên lớp khác: 13 hàm «của tôi», báo cáo, ticket không lộ lớp p');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select pg_temp.my_all();
select is(pg_temp.leaked(), '', 'Vận hành (CSKH): không lộ lớp p qua hàm cổng Giáo viên');
select pg_temp.claims(pg_temp.uid('kt1'), 'aal1');
select pg_temp.my_all();
select is(pg_temp.leaked(), '', 'Kế toán: không lộ lớp p qua hàm cổng Giáo viên');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.my_all();
select is(pg_temp.leaked(), '', 'Quản lý cơ sở: không lộ lớp p qua hàm cổng Giáo viên (xem ở CRM)');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select pg_temp.my_all();
select is(pg_temp.leaked(), '', 'Sale: không lộ lớp p');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select pg_temp.my_all();
select is(pg_temp.leaked(), '', 'Tài khoản không vai trò: không lộ lớp p');
select diag('Tài khoản không vai trò, hàm KHÔNG báo lỗi (trả rỗng): ' || coalesce((select string_agg(fn, ', ') from leak where res not like 'LOI:%'), '(không)'));
-- Admin: ticket gắn lớp xem được theo luật 741 (Admin mọi ticket gắn lớp); các hàm còn lại in ra, không chấm.
select pg_temp.claims(pg_temp.uid('admin'), 'aal1');
select pg_temp.my_all();
select diag('Admin, hàm thấy lớp p: ' || pg_temp.leaked());

-- ================= (4) Ghi ticket ngoài phạm vi =================
create function pg_temp.writes() returns text language sql as $$
  select 'create=' || coalesce(pg_temp.err(format($q$select app.teacher_create_ticket(jsonb_build_object('category_code', 'GV_10_01', 'class_id', %L,
                       'title', 'Ticket lạ', 'description', 'x'))$q$, pg_temp.c('p'))), 'ok')
      || ', reply=' || coalesce(pg_temp.err(format('select app.teacher_reply_ticket(%L, %L)', pg_temp.tk(), 'x')), 'ok')
      || ', confirm=' || coalesce(pg_temp.err(format('select app.teacher_confirm_ticket(%L)', pg_temp.tk())), 'ok')
      || ', reopen=' || coalesce(pg_temp.err(format('select app.teacher_reopen_ticket(%L, %L)', pg_temp.tk(), 'x')), 'ok')
      || ', detail=' || coalesce(pg_temp.err(format('select app.teacher_ticket_detail(%L)', pg_temp.tk())), 'ok') $$;
-- Vi phạm: gửi, xác nhận, mở lại được; trả lời được mà không phải người tạo hay người được giao (R-GV-25);
-- xem chi tiết được mà không có quyền Ticket · Xem (teacher_ticket_detail đọc qua app.get_ticket, theo quyền ticket của CRM).
create function pg_temp.tk_party() returns uuid[] language sql stable security definer as $$
  select array[created_by, assignee_id] from app.ticket where id = pg_temp.tk() $$;
create function pg_temp.writes_bad() returns text language sql as $$
  select coalesce(string_agg(v, ', '), '') from (
    select unnest(array[
      case when w ~ 'create=ok' then 'create' end, case when w ~ 'confirm=ok' then 'confirm' end, case when w ~ 'reopen=ok' then 'reopen' end,
      case when w ~ 'reply=ok' and not (select auth.uid()) = any (pg_temp.tk_party()) then 'reply' end,
      case when w ~ 'detail=ok' and app.permission_scope('TICKET', 'XEM') is null then 'detail' end]) v
      from (select pg_temp.writes() w) x) y where v is not null $$;
grant execute on all functions in schema pg_temp to public;
select diag('Ticket lớp p: người được giao = ' || coalesce((select key from u where id = (pg_temp.tk_party())[2]), 'chưa giao'));
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.writes_bad(), '', 'Chặn R-GV-25: giáo viên lớp khác không gửi, trả lời, xác nhận, mở lại, xem chi tiết ticket lớp p: ' || pg_temp.writes());
select ok(pg_temp.writes() !~ 'detail=ok', 'R-GV-25: giáo viên lớp khác không xem chi tiết ticket lớp p (get_ticket báo không tìm thấy, không lộ ticket có hay không): ' || pg_temp.writes());
select pg_temp.claims(pg_temp.uid('kt1'), 'aal1');
select is(pg_temp.writes_bad(), '', 'Chặn: Kế toán không ghi ticket qua cổng Giáo viên: ' || pg_temp.writes());
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.writes_bad(), '', 'Chặn: Sale (trả lời được chỉ khi là người được giao): ' || pg_temp.writes());
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.writes_bad(), '', 'Chặn: tài khoản không vai trò: ' || pg_temp.writes());
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select ok(pg_temp.writes() !~ 'create=ok', 'Chặn: Vận hành (CSKH) không gửi ticket giáo viên: ' || pg_temp.writes());
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
select is(regexp_replace(pg_temp.writes_bad(), '(^|, )create', ''), '',
  'Chặn R-GV-25: trợ giảng cùng lớp không trả lời, xác nhận, mở lại ticket người khác tạo: ' || pg_temp.writes());
select is((select count(*)::int from leak), 13, 'Đủ 13 hàm «của tôi», báo cáo, ticket được thử');

select * from finish();
rollback;
