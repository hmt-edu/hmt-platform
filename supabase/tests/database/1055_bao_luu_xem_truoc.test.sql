-- Migration 1055 (Soi UX CS dòng 29): app.preview_enrollment_hold cho hộp Tạo phiếu Bảo lưu: giờ giữ, số buổi nghỉ trong khoảng [ngày bắt đầu, ngày học lại).
-- Luật: R-GD-09 (giữ giờ), Q-135 (khoảng ngày), quyền Ticket · Sửa theo cơ sở. Dữ liệu giả; phần dựng chép từ bài 968.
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
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('gv5');  -- gv5: giáo viên CS5 (808: tránh trùng giờ giáo viên)
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1055.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1055.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('gv5', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('gv5', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, (values ('VAN_HANH_LOP'), ('CHUYEN_LOP')) v (m) where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.mon() returns date language sql stable as $$ select (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
-- Lớp: p_wd thứ trong tuần (1 = Hai), p_first ngày buổi đầu, p_rep lặp mỗi N tuần, sĩ số tối đa.
create function pg_temp.mkclass(p_key text, p_branch text, p_wd integer, p_first date, p_rep integer, p_max integer, p_subject text default 'TOAN', p_teacher text default 'gv1') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs(p_branch), 'year_code', '2627', 'subject_code', p_subject, 'grade_code', 'K08',
    'class_type_code', 'CB', 'level_code', 'A', 'max_students', p_max, 'start_date', pg_temp.mon(), 'total_sessions', 4,
    'slots', jsonb_build_array(jsonb_build_object('weekday', p_wd, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', p_rep,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
end $$;
create function pg_temp.approve(p_key text) returns void language plpgsql as $$
begin
  perform app.transition_class(pg_temp.c(p_key), 'DA_TRINH');
  perform app.transition_class(pg_temp.c(p_key), 'DA_XAC_NHAN');
  perform app.transition_class(pg_temp.c(p_key), 'DA_DUYET');
end $$;
grant execute on all functions in schema pg_temp to public;

-- Hồ sơ giả: một phụ huynh, năm học sinh.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1055', 'Phụ huynh giả D1055', '0900105501', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1055' || n, (select id from app.parent where code = 'PHD1055'), 'Em giả D1055 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 5) n$$);
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSD1055' || p_n $$;
create temp table en (key text primary key, id uuid);
grant all on en to public;
create function pg_temp.e(p_key text) returns uuid language sql stable as $$ select id from en where key = p_key $$;
-- Ghi danh giả (không qua đơn): p_key, học sinh số n.
create function pg_temp.mke(p_key text, p_n integer) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDT' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  insert into en values (p_key, v_id);
end $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;
-- ---------- Lớp mẫu ----------
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('a', 'CS1', 1, pg_temp.mon(), 1, 2);          -- thứ Hai, hàng tuần, tối đa 2
select pg_temp.approve('a');

-- ---------- Ghi danh giả vào lớp A từ thứ Hai đầu, 5 giờ ----------
select pg_temp.sudo($$select pg_temp.mke('1', 1)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('1'), pg_temp.c('a'), pg_temp.mon());
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours)
  values (pg_temp.e('1'), (select id from app.branch where code = 'CS1'), 'DAU_KY', 5)$$);
create function pg_temp.pv(p_start date, p_return date) returns jsonb language sql as
  $$ select app.preview_enrollment_hold(pg_temp.e('1'), p_start, p_return) $$;
grant execute on function pg_temp.pv(date, date) to public;

-- ================= Đúng: giờ giữ và buổi nghỉ =================
select is((pg_temp.pv(pg_temp.mon() + 7, pg_temp.mon() + 21) ->> 'sessions_skipped')::integer, 2,
  'Bảo lưu từ ngày bắt đầu tới trước ngày học lại: tính buổi ngày bắt đầu, không tính buổi đúng ngày học lại (Q-135)');
select is((pg_temp.pv(pg_temp.mon() + 7, pg_temp.mon() + 21) ->> 'first_date')::date, pg_temp.mon() + 7, 'Buổi nghỉ đầu tiên đúng ngày');
select is((pg_temp.pv(pg_temp.mon() + 7, pg_temp.mon() + 21) ->> 'last_date')::date, pg_temp.mon() + 14, 'Buổi nghỉ cuối cùng là buổi trước ngày học lại');
select is((pg_temp.pv(pg_temp.mon() + 7, pg_temp.mon() + 21) ->> 'hours_kept')::numeric, 5::numeric, 'Giờ giữ bằng giờ còn lại của ghi danh (R-GD-09)');
select is((pg_temp.pv(pg_temp.mon() + 7, pg_temp.mon() + 21) ->> 'schedule_until')::date,
  (select max(session_date) from app.class_session where class_id = pg_temp.c('a')), 'Mốc lịch đã có là buổi cuối của lớp');
select is((pg_temp.pv(pg_temp.mon() - 14, pg_temp.mon() + 1) ->> 'sessions_skipped')::integer, 1,
  'Không tính buổi trước ngày em vào lớp');
select is((pg_temp.pv(pg_temp.mon() + 1, pg_temp.mon() + 6) ->> 'sessions_skipped')::integer, 0, 'Khoảng không có buổi: 0 buổi');

-- Buổi đã huỷ không tính là buổi nghỉ.
select pg_temp.sudo($$update app.class_session set status_code = 'HUY_KHONG_PHI' where class_id = pg_temp.c('a') and session_date = pg_temp.mon() + 14$$);
select is((pg_temp.pv(pg_temp.mon() + 7, pg_temp.mon() + 21) ->> 'sessions_skipped')::integer, 1, 'Buổi đã huỷ không tính vào số buổi nghỉ');

-- ================= Bị chặn =================
select is(pg_temp.err($$select pg_temp.pv(pg_temp.mon() + 7, pg_temp.mon() + 7)$$), 'HMT_BAO_LUU_NGAY_SAI', 'Ngày học lại không sau ngày bắt đầu thì báo lỗi');
select is(pg_temp.err($$select pg_temp.pv(null, pg_temp.mon() + 7)$$), 'HMT_BAO_LUU_NGAY_SAI', 'Thiếu ngày bắt đầu thì báo lỗi');
select is(pg_temp.err($$select app.preview_enrollment_hold(gen_random_uuid(), current_date, current_date + 7)$$), 'HMT_KHONG_TIM_THAY', 'Ghi danh không có thì báo lỗi');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.err($$select pg_temp.pv(pg_temp.mon() + 7, pg_temp.mon() + 21)$$), 'HMT_KHONG_CO_QUYEN', 'Trưởng cơ sở khác không xem trước được ghi danh CS1');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select pg_temp.pv(pg_temp.mon() + 7, pg_temp.mon() + 21)$$), 'HMT_KHONG_CO_QUYEN', 'Giáo viên (không có Ticket · Sửa) không xem trước được');
reset role;
set local role anon;
select is(pg_temp.err($$select app.preview_enrollment_hold(gen_random_uuid(), current_date, current_date + 7)$$), '42501', 'Người chưa đăng nhập không gọi được hàm');

select * from finish();
rollback;
