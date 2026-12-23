-- Migration 846: app.teacher_classes_overview (ba thẻ số đầu màn «Lớp của tôi»): số lớp, lớp đang học, học sinh khác nhau, chuyên cần THÁNG NÀY.
-- Luật: R-GV-04, R-GV-08, R-GV-12, R-GV-13, R-GV-22, R-GV-26.
-- Em c vắng buổi 2, 3; em b Không làm BTVN hai bài; điểm nhận xét em a giảm ở buổi 3.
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

-- Điểm danh giả: em 1 có mặt, em 2 đi muộn, em 3 vắng không phép ở cả 3 buổi => chuyên cần 6/9 = 66,7.
select pg_temp.sudo($$update app.session_attendance sa set teacher_status_code = case
    when sa.student_id = pg_temp.st(1) then 'CO_MAT' when sa.student_id = pg_temp.st(2) then 'DI_MUON' else 'VANG_KHONG_PHEP' end,
  teacher_marked_at = now()
  where sa.session_id in (pg_temp.s('p', 1), pg_temp.s('p', 2), pg_temp.s('p', 3))$$);
create function pg_temp.ov() returns jsonb language sql stable as $$ select app.teacher_classes_overview() $$;
-- Mig 1025: số mong đợi đọc bằng quyền chủ (hàm chung không cấp cho người dùng): tạo hàm khi đã trả vai.
reset role;
create function pg_temp.n_active() returns integer language sql stable security definer as $$
  select count(*)::int from unnest(array[pg_temp.c('p'), pg_temp.c('q')]) k (id) where app.class_operating_status(k.id) = 'DANG_HOC' $$;
grant execute on function pg_temp.n_active() to public;
set local role authenticated;
grant execute on function pg_temp.ov() to public;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- ================= Số lớp, học sinh =================
select is((pg_temp.ov() ->> 'classes')::int, 2, '846: gv1 có 2 lớp chưa kết thúc (p giáo viên, q trợ giảng buổi)');
select is((pg_temp.ov() ->> 'active')::int, pg_temp.n_active(),
          '846, 1025: lớp đang học = lớp Đang học theo trạng thái vận hành chung với CRM');
select is((pg_temp.ov() ->> 'students')::int, 3, '846: học sinh khác nhau đang xếp lớp: 3 em');
select is(pg_temp.ov() -> 'attendance_rate', 'null'::jsonb, '846: buổi cũ hơn đầu tháng này không tính: chuyên cần null, không phải 0');
select is((pg_temp.ov() ->> 'month_start')::date, date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh')::date)::date, '846: có ngày đầu tháng của cửa sổ');

-- ================= Chuyên cần tháng này =================
select pg_temp.sudo($$create temp table old_dates as select id, session_date from app.class_session where class_id = pg_temp.c('p')$$);
select pg_temp.sudo($$set local session_replication_role = 'replica';
  update app.class_session set session_date = date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh')::date)::date where class_id = pg_temp.c('p');
  set local session_replication_role = 'origin'$$);
select is((pg_temp.ov() ->> 'attendance_rate')::numeric, 66.7, '846 R-GV-26: chuyên cần tháng này = 6 có mặt (kể cả đi muộn) / 9 lượt điểm danh');
select pg_temp.sudo($$set local session_replication_role = 'replica';
  update app.class_session x set session_date = o.session_date from old_dates o where o.id = x.id;
  set local session_replication_role = 'origin'$$);

-- ================= Chỉ lớp của mình, quyền =================
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is((pg_temp.ov() ->> 'classes')::int, 1, '846 R-GV-08: gv2 chỉ có lớp q, không thấy lớp p');
select is((pg_temp.ov() ->> 'students')::int, 0, '846: gv2 không đếm học sinh lớp p');
select is(pg_temp.ov() -> 'attendance_rate', 'null'::jsonb, '846 R-GV-08: chuyên cần không lẫn lớp của giáo viên khác');
select ok(pg_temp.ov()::text !~ '0900101002|phone|tuition', '846 R-GV-13: không SĐT, học phí');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select app.teacher_classes_overview()$$), 'HMT_KHONG_CO_QUYEN', '846 chặn: người không có quyền Lớp · Xem');
select is(has_function_privilege('anon', 'app.teacher_classes_overview()', 'execute'), false, '846 chặn: chưa đăng nhập không gọi được');

select * from finish();
rollback;
