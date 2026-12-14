-- C-30-08 (migration 738): GV2-07 «Báo cáo của tôi» (BA Cổng GV 29/11 mục 10): giờ dạy, đúng hạn tách khâu, từng buổi, từng lớp.
-- Chỉ buổi Done của người gọi (giáo viên hoặc trợ giảng). Dữ liệu giả, tháng trước của hôm nay.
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

create function pg_temp.sum(p_class uuid default null) returns jsonb language sql as $$ select app.teacher_report_summary(pg_temp.pm(), p_class, null) $$;
create function pg_temp.ses(p_limit integer default null, p_offset integer default 0) returns jsonb language sql as $$
  select app.teacher_report_sessions(pg_temp.pm(), null, null, p_limit, p_offset) $$;
create function pg_temp.row_of(p uuid) returns jsonb language sql as $$
  select x from jsonb_array_elements(app.teacher_report_sessions(pg_temp.pm(), null, null, 50, 0) -> 'rows') x where (x ->> 'session_id')::uuid = p $$;
create function pg_temp.cls() returns jsonb language sql as $$ select app.teacher_report_classes(pg_temp.pm(), null, null, null, 0) $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Giờ dạy (R-GV-14) =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is((pg_temp.sum() -> 'hours' ->> 'sessions')::int, 4, 'Giờ dạy: gv1 có 3 buổi dạy chính và 1 buổi trợ giảng');
select is((pg_temp.sum() -> 'hours' ->> 'hours')::numeric, 6.0, 'Giờ dạy: 4 buổi × 1,5 giờ');
select is(jsonb_array_length(pg_temp.sum() -> 'hours' -> 'by_type'), 1, 'Giờ dạy: tách theo loại buổi');
select is((pg_temp.sum(pg_temp.c('p')) -> 'hours' ->> 'sessions')::int, 3, 'Lọc lớp: chỉ buổi lớp p');
select is((app.teacher_report_summary(pg_temp.pm(), null, 'ANH') -> 'hours' ->> 'sessions')::int, 0, 'Lọc môn: môn khác không có buổi');
select is((app.teacher_report_summary((pg_temp.pm() + interval '2 months')::date) -> 'hours' ->> 'sessions')::int, 0, 'Lọc tháng: tháng khác không có buổi');

-- ================= Giờ dạy theo loại buổi, loại lớp, lớp, tuần (mig 876, GV16) =================
create function pg_temp.bd(p_class uuid default null) returns jsonb language sql as $$ select app.teacher_report_hours_breakdown(pg_temp.pm(), p_class, null) $$;
grant execute on function pg_temp.bd(uuid) to public;
select is((pg_temp.bd() ->> 'total_hours')::numeric, 6.0, '876 Theo loại: tổng giờ bằng tổng giờ ở ô Giờ dạy');
select is((pg_temp.bd() -> 'by_session_group' -> 0 ->> 'group_code'), 'THUONG', '876 Nhóm loại buổi: nhóm đầu là Buổi thường');
select is((pg_temp.bd() -> 'by_session_group' -> 0 ->> 'sessions')::int, 4, '876 Buổi chính tính vào nhóm Buổi thường');
select is((pg_temp.bd() -> 'by_session_group' -> 1 ->> 'hours')::numeric, 0.0, '876 Nhóm Buổi bổ sung: 0 giờ nhưng vẫn hiện đủ nhóm');
select is(jsonb_array_length(pg_temp.bd() -> 'by_session_group'), 3, '876 Luôn đủ ba nhóm loại buổi');
select is((pg_temp.bd() -> 'by_class_kind' -> 0 ->> 'hours')::numeric, 6.0, '876 Lớp cơ bản tính vào Lớp chung');
select is((pg_temp.bd() -> 'by_class_kind' -> 1 ->> 'hours')::numeric, 0.0, '876 Không có lớp riêng: Lớp riêng 0 giờ');
select is((select sum((x ->> 'hours')::numeric) from jsonb_array_elements(pg_temp.bd() -> 'by_class') x), 6.0, '876 Giờ từng lớp cộng lại bằng tổng');
select is((select sum((x ->> 'rate')::numeric) from jsonb_array_elements(pg_temp.bd() -> 'by_class') x), 100.0, '876 Tỷ lệ các lớp cộng lại 100%');
select is((select sum((x ->> 'hours')::numeric) from jsonb_array_elements(pg_temp.bd() -> 'by_week') x), 6.0, '876 Giờ các tuần cộng lại bằng tổng giờ tháng');
select is((pg_temp.bd(pg_temp.c('p')) ->> 'sessions')::int, 3, '876 Lọc lớp: chỉ buổi lớp p');
select is((app.teacher_report_hours_breakdown((pg_temp.pm() + interval '2 months')::date) ->> 'total_hours')::numeric, 0.0, '876 Tháng không có buổi: tổng 0, vẫn trả khung');
select pg_temp.sudo($$update app.class set class_type_code = 'LR', level_code = null where id = pg_temp.c('p')$$);
select is((pg_temp.bd() -> 'by_class_kind' -> 1 ->> 'hours')::numeric, 4.5, '876 Lớp riêng (LR): ba buổi của lớp p vào Lớp riêng, buổi trợ giảng lớp khác vào Lớp chung');
select pg_temp.sudo($$update app.class set class_type_code = 'CB', level_code = 'A' where id = pg_temp.c('p')$$);

-- ================= Đúng hạn tách khâu (R-GV-06) =================
select is((pg_temp.sum() -> 'on_time' ->> 'late')::int, 1, 'Đúng hạn: 1 buổi trễ (dấu chung lúc Done)');
select is((pg_temp.sum() -> 'on_time' ->> 'on_time')::int, 3, 'Đúng hạn: 3 buổi đúng hạn');
select is((pg_temp.sum() -> 'on_time' ->> 'late_hours')::numeric, 3.5, 'Đúng hạn: tổng giờ trễ');
select is(pg_temp.sum() -> 'on_time' -> 'stages' -> 'attendance', '{"on_time": 3, "late": 1, "missing": 0, "pending": 0}'::jsonb,
          'Khâu điểm danh: 3 đúng hạn, 1 trễ (quá 15 phút sau giờ bắt đầu)');
select is(pg_temp.sum() -> 'on_time' -> 'stages' -> 'review', '{"on_time": 2, "late": 0, "missing": 1, "pending": 0}'::jsonb,
          'Khâu nhận xét: buổi không em nào không tính; buổi 2 chưa nhận xét quá hạn');
select is(pg_temp.sum() -> 'on_time' -> 'stages' -> 'homework', '{"on_time": 1, "late": 0, "missing": 0, "pending": 0}'::jsonb,
          'Khâu BTVN: chỉ buổi 2 (buổi trước có giao) tính');
select is(pg_temp.sum() -> 'on_time' -> 'stages' -> 'class_report', '{"on_time": 1, "late": 1, "missing": 1, "pending": 0}'::jsonb,
          'Khâu xuất báo cáo lớp: hạn 12 giờ sau kết thúc');

-- ================= Xuất báo cáo lớp =================
-- 753 thêm slips_total, slips_exported (có bài riêng ở mục 753): bỏ ra khi so nguyên khối.
select is((pg_temp.sum() -> 'class_report') - 'slips_total' - 'slips_exported', '{"sessions": 3, "exported": 2, "exported_on_time": 1, "rate": 66.7}'::jsonb,
          'Xuất báo cáo lớp: 2/3 buổi có em có mặt đã xuất');

-- ================= Từng buổi =================
select is((pg_temp.ses(2) ->> 'total')::int, 4, 'Từng buổi: tổng 4');
select is(jsonb_array_length(pg_temp.ses(2) -> 'rows'), 2, 'Từng buổi: phân trang 2 dòng');
select is((pg_temp.ses(2) -> 'rows' -> 0 ->> 'session_id')::uuid, pg_temp.s('q', 1), 'Từng buổi: mới nhất trước');
select is((pg_temp.ses(2, 3) -> 'rows' -> 0 ->> 'session_id')::uuid, pg_temp.s('p', 1), 'Từng buổi: trang sau');
select is(pg_temp.row_of(pg_temp.s('q', 1)) ->> 'my_role', 'TRO_GIANG', 'Từng buổi: vai của tôi ở buổi trợ giảng');
select is(array[pg_temp.row_of(pg_temp.s('p', 2)) ->> 'attendance_state', pg_temp.row_of(pg_temp.s('p', 2)) ->> 'review_state',
                pg_temp.row_of(pg_temp.s('p', 2)) ->> 'homework_state', pg_temp.row_of(pg_temp.s('p', 2)) ->> 'class_report_state'],
          array['TRE_HAN', 'CHUA_XONG', 'DUNG_HAN', 'CHUA_XONG'], 'Từng buổi: kết quả từng khâu của buổi 2');
select is(pg_temp.row_of(pg_temp.s('p', 1)) ->> 'homework_state', null, 'Từng buổi: buổi đầu lớp không tính khâu BTVN');
select is((pg_temp.row_of(pg_temp.s('p', 2)) ->> 'late')::boolean, true, 'Từng buổi: dấu Trễ hạn chung');

-- ================= Từng lớp =================
select is((pg_temp.cls() ->> 'total')::int, 2, 'Từng lớp: 2 lớp có buổi của tôi');
select is(pg_temp.cls() -> 'rows' -> 0 -> 'attendance', '{"present": 8, "total": 9, "rate": 88.9}'::jsonb,
          'Từng lớp: chuyên cần = Có mặt + Đi muộn ÷ dòng đã điểm danh');
select is(pg_temp.cls() -> 'rows' -> 0 -> 'homework', '{"required": 2, "done": 1, "rate": 50.0, "avg_score": 4.00}'::jsonb,
          'Từng lớp: BTVN tách tỉ lệ làm và điểm TB, Không áp dụng không tính, Không làm không thành 0 (R-GV-12)');
select is((pg_temp.cls() -> 'rows' -> 0 -> 'review_avg' ->> 'THAI_DO')::numeric, 4.00, 'Từng lớp: điểm nhận xét TB nhóm Thái độ');
-- 753 thêm slips_total, slips_exported theo lớp (bài riêng ở mục 753): bỏ ra khi so nguyên khối.
select is((pg_temp.cls() -> 'rows' -> 0 -> 'class_report') - 'slips_total' - 'slips_exported', '{"sessions": 3, "exported": 2, "rate": 66.7}'::jsonb, 'Từng lớp: tỉ lệ xuất báo cáo lớp');
select is(pg_temp.cls() -> 'rows' -> 1 -> 'attendance' ->> 'rate', null, 'Từng lớp: lớp không em nào thì tỉ lệ trống (không bịa 0)');
select is(jsonb_array_length(app.teacher_report_classes(pg_temp.pm(), null, null, 1, 1) -> 'rows'), 1, 'Từng lớp: phân trang');

-- ================= Buổi cũ chưa có giờ xong từng việc (Ra soát RS-30-05) =================
select pg_temp.sudo($$update app.class_session set attendance_done_at = null where id = pg_temp.s('p', 3)$$);
select is(array[pg_temp.row_of(pg_temp.s('p', 3)) ->> 'attendance_state', pg_temp.row_of(pg_temp.s('p', 3)) ->> 'review_state',
                pg_temp.row_of(pg_temp.s('p', 3)) ->> 'homework_state'], array[null, null, null]::text[],
          'Buổi Done chưa có giờ xong từng việc: ba khâu không áp dụng');
select is(pg_temp.sum() -> 'on_time' -> 'stages' -> 'attendance', '{"on_time": 2, "late": 1, "missing": 0, "pending": 0}'::jsonb,
          'Buổi chưa có giờ xong không đếm vào khâu điểm danh');
select is(pg_temp.sum() -> 'on_time' -> 'stages' -> 'review', '{"on_time": 1, "late": 0, "missing": 1, "pending": 0}'::jsonb,
          'Buổi chưa có giờ xong không đếm vào khâu nhận xét');
select pg_temp.sudo($$update app.class_session set attendance_done_at = now() + interval '1 hour' where id = pg_temp.s('p', 3)$$);
select is(pg_temp.row_of(pg_temp.s('p', 3)) ->> 'attendance_state', null, 'Giờ xong ghi sau lúc Done (chạm lại buổi cũ): không tính Trễ, không áp dụng');
select pg_temp.sudo($$update app.class_session set attendance_done_at = pg_temp.st0(id) + interval '5 minutes', completion_late = null where id = pg_temp.s('p', 3)$$);
select is(array[(pg_temp.sum() -> 'on_time' ->> 'on_time')::int, (pg_temp.sum() -> 'on_time' ->> 'unstamped')::int], array[2, 1],
          'Buổi không có dấu Đúng/Trễ: đếm riêng, không coi là đúng hạn');
select pg_temp.sudo($$update app.class_session set completion_late = false where id = pg_temp.s('p', 3)$$);
select is(jsonb_array_length(app.teacher_report_sessions(pg_temp.pm(), null, null, -5, 0) -> 'rows'), 1, 'Số dòng âm: lấy ít nhất 1 dòng, không lỗi');

-- ================= Chỉ của mình, quyền =================
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is((pg_temp.sum() -> 'hours' ->> 'sessions')::int, 1, 'Chỉ của mình: gv2 chỉ thấy buổi mình dạy');
select is((pg_temp.cls() ->> 'total')::int, 1, 'Chỉ của mình: gv2 không thấy lớp p');
select is((pg_temp.ses() ->> 'total')::int, 1, 'Chỉ của mình: gv2 một buổi');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is((pg_temp.sum() -> 'hours' ->> 'sessions')::int, 0, 'Chỉ của mình: quản lý cơ sở không dạy thì không có buổi');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select pg_temp.sum()$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: không có quyền Điểm danh · Xem');
select is(pg_temp.err($$select pg_temp.ses()$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: từng buổi cần quyền');
select is(pg_temp.err($$select pg_temp.cls()$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: từng lớp cần quyền');
select is(pg_temp.err($$select pg_temp.bd()$$), 'HMT_KHONG_CO_QUYEN', '876 Chặn: giờ theo loại cần quyền');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.teacher_report_rows(null, null, null)$$), '42501', 'Chặn: hàm nền không cấp cho người dùng');

-- ================= 753: ô GV2-07 còn thiếu =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.sum() -> 'on_time' -> 'max_late' ->> 'session_no', '2', '753 Trễ nhiều nhất: buổi 2 (trễ 3,5 giờ)');
select is((pg_temp.sum() -> 'on_time' -> 'max_late' ->> 'hours')::numeric, 3.5, '753 Trễ nhiều nhất: số giờ trễ chụp lúc Done');
select is(array[(pg_temp.sum() -> 'class_report' ->> 'slips_exported')::int, (pg_temp.sum() -> 'class_report' ->> 'slips_total')::int], array[0, 8],
          '753 Phiếu từng em: 0 đã xuất trên 8 lượt em có mặt (2 + 3 + 3; buổi không em nào không tính)');
select is((pg_temp.sum() -> 'hours' ->> 'substitute')::int, 0, '753 Dạy thay: giáo viên buổi trùng giáo viên khung giờ thì không phải dạy thay');
select pg_temp.sudo($$update app.class_slot set teacher_id = pg_temp.uid('gv2') where class_id = pg_temp.c('p')$$);
select is((pg_temp.sum() -> 'hours' ->> 'substitute')::int, 3, '753 Dạy thay (R-LOP-11): khung giờ của người khác, gv1 dạy chính 3 buổi Done');
select is((pg_temp.sum() -> 'hours' ->> 'sessions')::int, 4, '753 Dạy thay: vẫn nằm trong số buổi Done, không đếm thêm');
select is((select (x ->> 'substitute')::int from jsonb_array_elements(pg_temp.cls() -> 'rows') x where (x ->> 'class_id')::uuid = pg_temp.c('p')), 3,
          '753 Từng lớp: số buổi dạy thay');
select is((select x ->> 'subject_code' from jsonb_array_elements(pg_temp.cls() -> 'rows') x where (x ->> 'class_id')::uuid = pg_temp.c('p')), 'TOAN',
          '753 Từng lớp: mã môn cho ô lọc Môn');
select pg_temp.sudo($$update app.class_slot set teacher_id = pg_temp.uid('gv1') where class_id = pg_temp.c('p')$$);
select is((select x -> 'class_report' ->> 'slips_total' from jsonb_array_elements(pg_temp.cls() -> 'rows') x where (x ->> 'class_id')::uuid = pg_temp.c('p'))
          || '/' || (select x -> 'class_report' ->> 'slips_exported' from jsonb_array_elements(pg_temp.cls() -> 'rows') x where (x ->> 'class_id')::uuid = pg_temp.c('p')),
          '8/0', '753 Từng lớp: phiếu từng em tổng 8 lượt có mặt, 0 đã xuất');
-- Buổi 3 tạm về Đã chốt (đã hết giờ, quá hạn hoàn tất 8 giờ), rồi Huỷ, rồi trả Done.
select pg_temp.sudo($$update app.class_session set status_code = 'DA_CHOT' where id = pg_temp.s('p', 3)$$);
select is(array[(pg_temp.sum() -> 'hours' -> 'not_done' ->> 'sessions')::int, (pg_temp.sum() -> 'on_time' -> 'overdue_open' ->> 'sessions')::int,
                (pg_temp.sum() -> 'hours' ->> 'sessions')::int], array[1, 1, 3],
          '753 Buổi Đã chốt hết giờ chưa Done: chưa tính giờ, còn quá hạn; không vào số buổi Done');
select is(pg_temp.sum() -> 'on_time' -> 'overdue_open' -> 'first' ->> 'session_no', '3', '753 Còn quá hạn: tên buổi');
select pg_temp.sudo($$update app.class_session set status_code = 'HUY_KHONG_PHI' where id = (select id from app.class_session
                       where class_id = pg_temp.c('p') and session_no = 3 and status_code = 'DA_CHOT')$$);
select is(array[(pg_temp.sum() -> 'hours' ->> 'cancelled')::int, (pg_temp.sum() -> 'hours' -> 'not_done' ->> 'sessions')::int], array[1, 0],
          '753 Buổi huỷ: đếm riêng, không tính giờ dạy');
select pg_temp.sudo($$update app.class_session set status_code = 'DONE' where class_id = pg_temp.c('p') and session_no = 3 and status_code = 'HUY_KHONG_PHI'$$);
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is((pg_temp.sum() -> 'hours' ->> 'cancelled')::int, 0, '753 Chỉ của mình: gv2 không thấy buổi huỷ của gv1');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select pg_temp.sum()$$), 'HMT_KHONG_CO_QUYEN', '753 Chặn: không có quyền Điểm danh · Xem');

select * from finish();
rollback;
