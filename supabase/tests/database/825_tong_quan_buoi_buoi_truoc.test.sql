-- Migration 825: app.session_overview trả thêm total_sessions và «Buổi trước» (R-GV-08, R-GV-11, R-GV-13). Phần dựng chép từ bài 824. Dữ liệu giả.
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
-- Bỏ trợ giảng gv1 ở lớp q (gv1 chỉ còn dạy lớp p).
update app.class_session set assistant_id = null where class_id = pg_temp.c('q');
-- Nội dung, BTVN hai buổi đầu của lớp p. Dòng đã bỏ (is_active = false) không được trả.
insert into app.session_content (session_id, branch_id, homework_text) values
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), 'BTVN giả buổi 1'), (pg_temp.s('p', 2), pg_temp.cs('CS1'), 'BTVN giả buổi 2');
insert into app.session_content_line (session_id, branch_id, sort_order, line_text, is_active) values
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), 1, 'Nội dung giả buổi 1', true),
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), 2, 'Dòng hai buổi 2', true),
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), 1, 'Dòng một buổi 2', true),
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), 3, 'Dòng đã bỏ', false);
create function pg_temp.ov(p uuid, p_key text) returns text language sql stable as $$ select app.session_overview(p) ->> p_key $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- ================= Nội dung trả về =================
select is(pg_temp.ov(pg_temp.s('p', 3), 'total_sessions'), '3', 'Tổng số buổi của lớp');
select is(pg_temp.ov(pg_temp.s('p', 3), 'prev_session_no'), '2', 'Buổi trước là buổi 2');
select is(pg_temp.ov(pg_temp.s('p', 3), 'prev_session_date'), (pg_temp.past() + 7)::text, 'Ngày của buổi trước');
select is(app.session_overview(pg_temp.s('p', 3)) -> 'prev_lines', '["Dòng một buổi 2", "Dòng hai buổi 2"]'::jsonb,
          'Nội dung buổi trước theo thứ tự, không có dòng đã bỏ');
select is(pg_temp.ov(pg_temp.s('p', 3), 'prev_homework_text'), 'BTVN giả buổi 2', 'BTVN cần chấm là BTVN giao ở buổi trước');
select is(pg_temp.ov(pg_temp.s('p', 3), 'class_id'), pg_temp.c('p')::text, 'Giữ các khoá cũ (class_id)');
select ok(app.session_overview(pg_temp.s('p', 3)) ? 'teacher_name', 'Giữ các khoá cũ (teacher_name)');
select ok(app.session_overview(pg_temp.s('p', 3))::text !~ 'ops_note|contact_reason|0900738001', 'R-GV-13: không có ghi chú vận hành, dữ liệu phụ huynh');

-- ================= Buổi đầu lớp =================
select is(pg_temp.ov(pg_temp.s('p', 1), 'prev_session_date'), null, 'Buổi đầu lớp: không có ngày buổi trước');
select is(app.session_overview(pg_temp.s('p', 1)) -> 'prev_lines', '[]'::jsonb, 'Buổi đầu lớp: dòng nội dung rỗng');
select is(pg_temp.ov(pg_temp.s('p', 1), 'prev_homework_text'), null, 'Buổi đầu lớp: không có BTVN');
select is(pg_temp.ov(pg_temp.s('p', 1), 'total_sessions'), '3', 'Buổi đầu lớp vẫn có tổng số buổi');

-- ================= Người dạy thay =================
select pg_temp.sudo($$update app.class_session set teacher_id = pg_temp.uid('gv2') where id = pg_temp.s('p', 3)$$);
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.ov(pg_temp.s('p', 3), 'prev_homework_text'), 'BTVN giả buổi 2', 'Người dạy thay đọc được BTVN buổi trước');
select is(pg_temp.err($$select app.session_overview(pg_temp.s('p', 2))$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn: người dạy thay không mở được chính buổi trước');

-- ================= Quyền =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.session_overview(pg_temp.s('p', 3))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không còn dạy buổi');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.ov(pg_temp.s('p', 3), 'prev_homework_text'), 'BTVN giả buổi 2', 'Quản lý cơ sở xem được');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.err($$select app.session_overview(pg_temp.s('p', 3))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: quản lý cơ sở khác');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select app.session_overview(pg_temp.s('p', 3))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: không có quyền Điểm danh · Xem');
select is(pg_temp.err($$select app.session_previous(pg_temp.s('p', 3))$$), '42501', 'Chặn: hàm con không gọi thẳng được');

-- ================= Buổi trước bị huỷ =================
select pg_temp.sudo($$set local session_replication_role = 'replica'$$);
select pg_temp.sudo($$create temp table huy on commit drop as select pg_temp.s('p', 2) as id, pg_temp.s('p', 3) as sau$$);
select pg_temp.sudo($$grant select on huy to public$$);
select pg_temp.sudo($$update app.class_session set status_code = 'HUY_KHONG_PHI' where id = (select id from huy)$$);
select pg_temp.sudo($$set local session_replication_role = 'origin'$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.ov((select sau from huy), 'prev_homework_text'), 'BTVN giả buổi 1', 'Buổi huỷ bị bỏ qua: lấy buổi còn sống trước đó');

reset role;
set local role anon;
select is(pg_temp.err($$select app.session_overview(gen_random_uuid())$$), '42501', 'Chặn: chưa đăng nhập');

select * from finish();
rollback;
