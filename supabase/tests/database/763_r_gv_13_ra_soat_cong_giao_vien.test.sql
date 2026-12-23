-- C-30-30 (Chat 19:50, việc đêm): rà R-GV-13 toàn cổng Giáo viên. Giáo viên, trợ giảng không thấy SĐT, học phí, thông tin phụ huynh (R-GV-13),
-- không thấy cột Liên hệ phụ huynh và ghi chú phía vận hành (R-DD-05), kể cả khi đọc thẳng bảng qua API. Phần dựng chép từ bài 745. Dữ liệu giả.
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
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('noone'), ('ta1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@r762.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@r762.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('noone', 'CS1'), ('ta1', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('ta1', 'TA')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, unnest(array['VAN_HANH_LOP', 'AFTERSALE', 'HOC_TAP']) m where code in ('CS1', 'CS5')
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
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HS7620' || p_n $$;
-- Ghi danh giả; p_old = true thì lùi ngày tạo 60 ngày (tắt tạm trigger điền cột chuẩn) để vào được danh sách buổi quá khứ (R-GIO-02).
create function pg_temp.mke(p_key text, p_n integer, p_old boolean, p_hours numeric) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GD762' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  if p_old then
    alter table app.enrollment disable trigger enrollment_fill_standard;
    update app.enrollment set created_at = now() - interval '60 days' where id = v_id;
    alter table app.enrollment enable trigger enrollment_fill_standard;
  end if;
  insert into en values (p_key, v_id);
  if p_hours <> 0 then
    perform app.add_opening_hours(v_id, p_hours, 'DOT-762');
  end if;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;

-- ---------- Hồ sơ giả ----------
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH762BM', 'PHBIMAT762', '0999762001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HS7620' || n, (select id from app.parent where code = 'PH762BM'), 'Em giả R762 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 3) n$$);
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
-- ---------- Chuỗi dấu bí mật: thông tin phụ huynh, ghi chú vận hành ----------
select pg_temp.sudo($$update app.parent set phone_2 = '0999762002', email = 'bimat762@example.invalid', address = 'DIACHIBIMAT762' where code = 'PH762BM'$$);
-- Trợ giảng ta1 ở mọi buổi lớp p (giáo viên gv1).
select pg_temp.sudo($$update app.class_session set assistant_id = pg_temp.uid('ta1') where class_id = pg_temp.c('p')$$);
-- Phía vận hành điểm danh buổi 2: lý do liên hệ phụ huynh và ghi chú (R-DD-05: giáo viên không thấy cột Liên hệ phụ huynh).
select pg_temp.sudo($$update app.session_attendance set ops_status_code = 'VANG_CO_PHEP', ops_note = 'GHICHUVANHANH762',
    contact_reason_code = (select code from app.catalog_item where catalog_code = 'ATTENDANCE_CONTACT_REASON' order by sort_order limit 1)
  where session_id = pg_temp.s('p', 2) and student_id = pg_temp.st(1)$$);
-- Ticket khiếu nại do CSKH tạo, gắn phụ huynh, lớp p, em 1; giao cho gv1 (sender_name là họ tên phụ huynh, R-GV-13).
create temp table tk (k text primary key, id uuid);
grant all on tk to public;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk select 'kn', (app.create_ticket(jsonb_build_object('ticket_type', 'KN', 'branch_id', pg_temp.cs('CS1'), 'title', 'Khiếu nại giả R762',
  'description', 'Mô tả giả', 'channel_code', 'GOI_DIEN', 'category_code', 'KN_02_02', 'parent_id', (select id from app.parent where code = 'PH762BM'),
  'class_id', pg_temp.c('p'), 'student_id', pg_temp.st(1))) ->> 'id')::uuid;
select app.assign_ticket((select id from tk where k = 'kn'), 'CSKH', pg_temp.uid('gv1'));

-- Gọi một câu bằng vai đang đăng nhập; trả chuỗi dấu bí mật tìm thấy trong kết quả (null = không lộ), lỗi thì trả «LỖI mã».
create function pg_temp.leak(p_sql text) returns text language plpgsql as $$
declare v text;
begin
  execute 'select (' || p_sql || ')::text' into v;
  return (select string_agg(m, ', ') from unnest(array['PHBIMAT762', '0999762001', '0999762002', 'bimat762', 'DIACHIBIMAT762', 'GHICHUVANHANH762']) m
           where v ilike '%' || m || '%');
exception when others then
  return 'LỖI ' || sqlstate || ' ' || sqlerrm;
end $$;
-- Mig 1012: cột của bảng app mà người gọi đọc thẳng được (information_schema chỉ hiện cột có quyền).
create function pg_temp.readable_cols(p_table text) returns text language sql stable as $$
  select string_agg(quote_ident(column_name), ', ' order by ordinal_position) from information_schema.columns
   where table_schema = 'app' and table_name = p_table $$;
create function pg_temp.tid() returns uuid language sql stable as $$ select id from tk where k = 'kn' $$;
create function pg_temp.perm(p_role text, p_module text) returns text language sql stable security definer as $$
  select scope_code from app.permission where role_code = p_role and module_code = p_module and action_code = 'XEM' and is_active and scope_code <> 'KHONG' $$;
grant execute on all functions in schema pg_temp to public;

-- ================= R-GV-13: ma trận quyền =================
select is(pg_temp.perm(r, m), null, format('R-GV-13: vai %s không có quyền xem %s', r, m))
  from unnest(array['TEACHER', 'TA']) r, unnest(array['PARENT', 'LEAD', 'RECEIPT', 'SALES_ORDER', 'QUOTATION', 'CONFIG_SALES', 'ADMIN']) m;

-- ================= R-GV-13: đọc thẳng bảng (API) =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is((select count(*)::int from app.parent), 0, 'R-GV-13: giáo viên đọc thẳng bảng phụ huynh: không thấy dòng nào');
select is((select count(*)::int from app.lead), 0, 'R-GV-13: giáo viên đọc thẳng bảng lead (SĐT phụ huynh): không thấy dòng nào');
select ok((select count(*) from app.enrollment where id = pg_temp.e('a')) = 1, 'Giáo viên vẫn thấy ghi danh của lớp mình (chỉ mã, không tiền)');
-- Mig 1012: người dùng không đọc được cột mã cũ, chữ tìm (mã cũ có SĐT phụ huynh), nên đọc cả dòng bị từ chối; các cột còn đọc được
-- (lấy từ information_schema theo quyền người gọi) vẫn không được lộ thông tin phụ huynh.
select is(pg_temp.err($$select to_jsonb(s) from app.student s limit 1$$), '42501', 'R-GV-13: giáo viên không đọc thẳng cả dòng học sinh (mã cũ có SĐT)');
select is(pg_temp.leak(format('(select jsonb_agg(to_jsonb(s)) from (select %s from app.student) s)', pg_temp.readable_cols('student'))), null,
          'R-GV-13: đọc thẳng các cột được phép của bảng học sinh không lộ thông tin phụ huynh');
select is(pg_temp.err($$select to_jsonb(e) from app.enrollment e limit 1$$), '42501', 'R-GV-13: giáo viên không đọc thẳng cả dòng ghi danh (mã cũ có SĐT)');
select is(pg_temp.leak(format('(select jsonb_agg(to_jsonb(e)) from (select %s from app.enrollment) e)', pg_temp.readable_cols('enrollment'))), null,
          'R-GV-13: đọc thẳng các cột được phép của bảng ghi danh không lộ thông tin phụ huynh');
select is(pg_temp.leak($$(select jsonb_agg(to_jsonb(t)) from app.ticket_rows_redacted() t)$$), null, 'R-GV-13: đọc ticket không lộ thông tin phụ huynh');
select is(pg_temp.err($$select ops_note from app.session_attendance limit 1$$), '42501', 'R-DD-05: giáo viên không đọc thẳng được ghi chú vận hành');
select is(pg_temp.err($$select contact_reason_code from app.session_attendance limit 1$$), '42501', 'R-DD-05: giáo viên không đọc thẳng được lý do liên hệ phụ huynh');
select ok((select count(*) from app.session_attendance where session_id = pg_temp.s('p', 2) and ops_status_code is not null) = 1,
          'R-DD-05: giáo viên vẫn thấy trạng thái phía vận hành (cột Vận hành)');

-- ================= R-GV-13: mọi hàm đọc của cổng Giáo viên =================
create function pg_temp.calls() returns table (fn text, q text) language sql as $$ values
  ('session_overview', $q$app.session_overview(pg_temp.s('p', 2))$q$),
  ('teacher_attendance_sheet', $q$app.teacher_attendance_sheet(pg_temp.s('p', 2))$q$),
  ('teacher_session_students', $q$app.teacher_session_students(pg_temp.s('p', 2))$q$),
  ('review_grading_sheet', $q$app.review_grading_sheet(pg_temp.s('p', 1))$q$),
  ('homework_grading_sheet', $q$app.homework_grading_sheet(pg_temp.s('p', 2))$q$),
  ('review_exported_students', $q$app.review_exported_students(pg_temp.s('p', 1))$q$),
  ('parent_message_hint', $q$app.parent_message_hint(pg_temp.s('p', 1), pg_temp.st(1))$q$),
  ('session_export_data', $q$app.session_export_data(pg_temp.s('p', 2))$q$),
  ('teacher_class_overview', $q$app.teacher_class_overview(pg_temp.c('p'))$q$),
  ('teacher_class_progress', $q$app.teacher_class_progress(pg_temp.c('p'))$q$),
  ('teacher_class_homework', $q$app.teacher_class_homework(pg_temp.c('p'), 50, 0, null, null)$q$),
  ('teacher_class_review_trend', $q$app.teacher_class_review_trend(pg_temp.c('p'), 50, null, null)$q$),
  ('teacher_class_student_stats', $q$app.teacher_class_student_stats(pg_temp.c('p'), null, null)$q$),
  ('teacher_student_profile', $q$app.teacher_student_profile(pg_temp.c('p'), pg_temp.st(1))$q$),
  ('teacher_class_tickets', $q$app.teacher_class_tickets(50, 0, null, null)$q$),
  ('teacher_ticket_detail', $q$app.teacher_ticket_detail(pg_temp.tid())$q$),
  ('teacher_ticket_options', $q$app.teacher_ticket_options()$q$),
  ('teacher_my_classes', $q$app.teacher_my_classes(false, 50, 0)$q$),
  ('teacher_my_sessions', $q$app.teacher_my_sessions('NGAY', pg_temp.past(), pg_temp.past() + 30, 50, 0, null, null)$q$),
  ('teacher_my_hours', $q$app.teacher_my_hours(pg_temp.pm())$q$),
  ('teacher_my_pending_tests', $q$app.teacher_my_pending_tests(50)$q$),
  ('teacher_my_late_homework', $q$app.teacher_my_late_homework(90)$q$),
  ('teacher_reminders', $q$app.teacher_reminders()$q$),
  ('teacher_report_summary', $q$app.teacher_report_summary(pg_temp.pm(), null, null)$q$),
  ('teacher_report_classes', $q$app.teacher_report_classes(pg_temp.pm(), null, null, 50, 0)$q$),
  ('teacher_report_sessions', $q$app.teacher_report_sessions(pg_temp.pm(), null, null, 50, 0)$q$),
  ('teacher_report_students', $q$app.teacher_report_students(pg_temp.pm(), null, null, false, 50, 0)$q$),
  ('teacher_report_extras', $q$app.teacher_report_extras(pg_temp.pm(), null, null)$q$),
  ('lms_giveable_sessions', $q$app.lms_giveable_sessions(pg_temp.c('p'))$q$),
  ('lms_list_assignments', $q$app.lms_list_assignments(pg_temp.c('p'), 50, 0)$q$)
$$;
grant execute on function pg_temp.calls() to public;
create temp table res (who text, fn text, r text);
grant all on res to public;
insert into res select 'gv1', c.fn, pg_temp.leak(c.q) from pg_temp.calls() c;
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
insert into res select 'ta1', c.fn, pg_temp.leak(c.q) from pg_temp.calls() c;
-- Trợ giảng không thấy ticket giao cho giáo viên (R-GV-25): «Không tìm thấy» là đúng, không phải lộ.
select ok(r is null or (who = 'ta1' and fn = 'teacher_ticket_detail' and r like 'LỖI P0001 Không tìm thấy%'),
          format('R-GV-13: %s gọi app.%s: không lộ họ tên, SĐT, email, địa chỉ phụ huynh, ghi chú vận hành%s', who, fn, coalesce(' (' || r || ')', '')))
  from res order by who, fn;

select * from finish();
rollback;
