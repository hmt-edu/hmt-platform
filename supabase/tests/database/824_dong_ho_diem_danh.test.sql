-- Migration 824: app.session_attendance_clock, trạng thái và số giây còn lại của việc điểm danh (R-GV-16, R-GV-17). Phần dựng chép từ bài 748. Dữ liệu giả.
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

reset role;
-- Bỏ trợ giảng gv1 ở lớp q: dời hai buổi về cùng hôm nay không vướng luật chồng giờ người dạy (mig 808).
update app.class_session set assistant_id = null where class_id = pg_temp.c('q');
-- Tham số đặt rõ cho bài kiểm (nhắc, hạn tính bằng phút).
select pg_temp.sudo($$update app.setting_def set value = '10' where key = 'teacher_attendance_remind_minutes'$$);
select pg_temp.sudo($$update app.setting_def set value = '15' where key = 'teacher_attendance_due_minutes'$$);
select pg_temp.sudo($$update app.setting_branch set is_active = false where setting_key like 'teacher_attendance_%'$$);
-- Đặt buổi bắt đầu cách đây p_ago phút (âm = còn phía trước), chốt lúc p_closed_ago phút trước. now() cố định trong giao dịch.
create function pg_temp.at_min(p uuid, p_ago integer, p_closed_ago integer default null) returns void language sql security definer as $$
  update app.class_session set
    session_date = ((now() - make_interval(mins => p_ago)) at time zone 'Asia/Ho_Chi_Minh')::date,
    start_time = ((now() - make_interval(mins => p_ago)) at time zone 'Asia/Ho_Chi_Minh')::time,
    end_time = '23:59:59.999999',
    closed_at = case when closed_at is null then null else now() - make_interval(mins => coalesce(p_closed_ago, p_ago + 60)) end
  where id = p $$;
create function pg_temp.ck(p uuid, p_key text) returns text language sql stable as $$ select app.session_attendance_clock(p) ->> p_key $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- ================= Bốn trạng thái (R-GV-16) =================
select pg_temp.at_min(pg_temp.s('p', 1), -30);
select is(pg_temp.ck(pg_temp.s('p', 1), 'state'), 'CHUA_DEN_GIO', 'Chưa tới giờ bắt đầu: Chưa đến giờ');
select is(pg_temp.ck(pg_temp.s('p', 1), 'seconds_left'), '1800', 'Chưa đến giờ: số giây tới giờ học');
select pg_temp.at_min(pg_temp.s('p', 1), 5);
select is(pg_temp.ck(pg_temp.s('p', 1), 'state'), 'DEN_GIO', 'Đã tới giờ, chưa tới mốc nhắc: Đến giờ');
select is(pg_temp.ck(pg_temp.s('p', 1), 'seconds_left'), '600', 'Đến giờ: số giây tới hạn điểm danh');
select pg_temp.at_min(pg_temp.s('p', 1), 12);
select is(pg_temp.ck(pg_temp.s('p', 1), 'state'), 'SAP_HET_HAN', 'Từ mốc nhắc tới hạn: Sắp hết hạn');
select is(pg_temp.ck(pg_temp.s('p', 1), 'seconds_left'), '180', 'Sắp hết hạn: số giây tới hạn');
select pg_temp.at_min(pg_temp.s('p', 1), 20);
select is(pg_temp.ck(pg_temp.s('p', 1), 'state'), 'QUA_HAN', 'Quá hạn điểm danh mà còn em chưa tích');
select is(pg_temp.ck(pg_temp.s('p', 1), 'seconds_left'), '0', 'Quá hạn: còn 0 giây');
-- Chốt muộn: hạn tính từ lúc chốt.
select pg_temp.at_min(pg_temp.s('p', 1), 60, 2);
select is(pg_temp.ck(pg_temp.s('p', 1), 'state'), 'DEN_GIO', 'Chốt muộn: hạn tính từ lúc chốt danh sách');
select is(pg_temp.ck(pg_temp.s('p', 1), 'seconds_left'), '780', 'Chốt muộn: còn tới hạn tính từ lúc chốt');

-- ================= Ghi đè theo cơ sở =================
select pg_temp.at_min(pg_temp.s('p', 1), 20);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value) values ('teacher_attendance_due_minutes', pg_temp.cs('CS1'), '30')
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);
select is(pg_temp.ck(pg_temp.s('p', 1), 'state'), 'SAP_HET_HAN', 'Cơ sở ghi đè hạn 30 phút: phút 20 chưa quá hạn');
select is(pg_temp.ck(pg_temp.s('p', 1), 'seconds_left'), '600', 'Số giây theo hạn của cơ sở');
select pg_temp.sudo($$update app.setting_branch set is_active = false where setting_key = 'teacher_attendance_due_minutes'$$);

-- ================= Đã điểm danh =================
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'CO_MAT' where session_id = pg_temp.s('p', 1) and student_id <> pg_temp.st(3)$$);
select is(pg_temp.ck(pg_temp.s('p', 1), 'state'), 'QUA_HAN', 'Còn một em chưa tích thì vẫn Quá hạn');
select pg_temp.sudo($$update app.session_attendance set teacher_status_code = 'CO_MAT' where session_id = pg_temp.s('p', 1)$$);
select is(pg_temp.ck(pg_temp.s('p', 1), 'state'), 'DA_DIEM_DANH', 'Đủ điểm danh: không đếm nữa');
select is(pg_temp.ck(pg_temp.s('p', 1), 'seconds_left'), null, 'Đã điểm danh: không có số giây');
select is(pg_temp.ck(pg_temp.s('p', 1), 'attendance_done') || '/' || pg_temp.ck(pg_temp.s('p', 1), 'attendance_total'), '3/3', 'Trả số em đã tích trên tổng');

-- ================= Buổi Nháp (R-GV-17) =================
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select pg_temp.at_min(pg_temp.s('q', 1), -30);
select is(pg_temp.ck(pg_temp.s('q', 1), 'state'), 'CHUA_DEN_GIO', 'Buổi Nháp chưa tới giờ: Chưa đến giờ');
select pg_temp.at_min(pg_temp.s('q', 1), 5);
select is(pg_temp.ck(pg_temp.s('q', 1), 'state'), 'CHUA_CHOT_DS', 'Tới giờ mà còn Nháp: Chưa chốt danh sách');
select is(pg_temp.ck(pg_temp.s('q', 1), 'seconds_left'), null, 'Chưa chốt danh sách: không đồng hồ');

-- ================= Hoàn thành, Huỷ =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select pg_temp.sudo($$set local session_replication_role = 'replica'$$);
select pg_temp.sudo($$update app.class_session set status_code = 'DONE' where id = pg_temp.s('p', 2)$$);
select pg_temp.sudo($$create temp table huy on commit drop as select pg_temp.s('p', 3) as id$$);
select pg_temp.sudo($$grant select on huy to public$$);
select pg_temp.sudo($$update app.class_session set status_code = 'HUY_KHONG_PHI' where id = (select id from huy)$$);
select pg_temp.sudo($$set local session_replication_role = 'origin'$$);
select is(pg_temp.ck(pg_temp.s('p', 2), 'state'), null, 'Buổi Hoàn thành: không trạng thái');
select is(pg_temp.ck((select id from huy), 'state'), null, 'Buổi Huỷ: không trạng thái');

-- ================= Quyền =================
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.err($$select app.session_attendance_clock(pg_temp.s('p', 1))$$), null, 'Quản lý cơ sở xem được');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select app.session_attendance_clock(pg_temp.s('p', 1))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: không có quyền Điểm danh · Xem');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select app.session_attendance_clock(pg_temp.s('p', 1))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không dạy buổi');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.err($$select app.session_attendance_clock(pg_temp.s('p', 1))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: quản lý cơ sở khác');
reset role;
set local role anon;
select is(pg_temp.err($$select app.session_attendance_clock(gen_random_uuid())$$), '42501', 'Chặn: chưa đăng nhập');

select * from finish();
rollback;
