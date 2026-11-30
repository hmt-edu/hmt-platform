-- E-30-04 (migration 734): cột «Vận hành» ở bảng điểm danh của giáo viên và đầu màn Buổi dạy.
-- Luật: R-DD-05 (giáo viên thấy trạng thái phía vận hành, chỉ xem; không thấy lý do liên hệ phụ huynh), R-GV-08, R-GV-13. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@e734.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@e734.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSD1C0' || p_n $$;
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
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1C01', 'Phụ huynh giả D2', '0900101002', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1C0' || n, (select id from app.parent where code = 'PHD1C01'), 'Em giả D2 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 6) n$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 3);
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
-- Buổi 2 và 3 là buổi Kiểm tra (R-V2-18, Q-176).
select pg_temp.sudo($$update app.class_session set type_code = 'KIEM_TRA' where id in (pg_temp.s('p', 2), pg_temp.s('p', 3))$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select app.set_attendance_teacher(pg_temp.s('p', n), jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(1), 'status_code', 'CO_MAT'),
  jsonb_build_object('student_id', pg_temp.st(2), 'status_code', 'DI_MUON'), jsonb_build_object('student_id', pg_temp.st(3), 'status_code', 'VANG_CO_PHEP')))
  from generate_series(1, 3) n;

-- Vận hành ghi một ô kèm lý do liên hệ và ghi chú; gán phòng, trợ giảng cho buổi.
select pg_temp.sudo($$update app.session_attendance set ops_status_code = 'VANG_CO_PHEP',
  contact_reason_code = (select code from app.catalog_item where catalog_code = 'ATTENDANCE_CONTACT_REASON' and is_active order by sort_order limit 1),
  ops_note = 'Ghi chú giả của vận hành' where session_id = pg_temp.s('p', 1) and student_id = pg_temp.st(3)$$);
select pg_temp.sudo($$insert into app.room (branch_id, code, name) values (pg_temp.cs('CS1'), 'P734', 'Phòng giả 734')$$);
select pg_temp.sudo($$update app.class_session set room_id = (select id from app.room where code = 'P734'), assistant_id = pg_temp.uid('gv2') where id = pg_temp.s('p', 1)$$);

-- ================= R-DD-05: cột «Vận hành» =================
create function pg_temp.row3() returns jsonb language sql stable as $$
  select x from jsonb_array_elements(app.teacher_attendance_sheet(pg_temp.s('p', 1)) -> 'students') x where x ->> 'student_code' = 'HSD1C03' $$;
grant execute on function pg_temp.row3() to public;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.row3() ->> 'ops_status_code', 'VANG_CO_PHEP', 'R-DD-05: giáo viên thấy trạng thái phía vận hành');
select ok(not (pg_temp.row3() ?| array['contact_reason_name', 'contact_reason_code', 'ops_note', 'phone', 'parent_id']),
  'R-DD-05, R-GV-13: giáo viên không thấy lý do liên hệ, ghi chú vận hành, thông tin phụ huynh');
select is((select x ->> 'ops_status_code' from jsonb_array_elements(app.teacher_attendance_sheet(pg_temp.s('p', 1)) -> 'students') x where x ->> 'student_code' = 'HSD1C01'), 'CO_MAT',
  'R-DD-05: vận hành chưa tự ghi thì cột Vận hành là ô chép theo giáo viên (migration 685)');

-- ================= Đầu màn Buổi dạy: phòng, giáo viên, trợ giảng =================
select is(app.session_overview(pg_temp.s('p', 1)) ->> 'room_name', 'Phòng giả 734', 'Đầu màn có tên phòng của buổi');
select is(app.session_overview(pg_temp.s('p', 1)) ->> 'teacher_name', 'Giả gv1', 'Đầu màn có tên giáo viên của buổi');
select is(app.session_overview(pg_temp.s('p', 1)) ->> 'assistant_name', 'Giả gv2', 'Đầu màn có tên trợ giảng của buổi');
select is(app.session_overview(pg_temp.s('p', 2)) ->> 'assistant_name', null, 'Buổi không có trợ giảng thì để trống, không bịa');
select is((app.session_overview(pg_temp.s('p', 1)) ->> 'attendance_marked')::int, 3, 'Phần tiến độ của buổi giữ nguyên sau khi bọc hàm');
select ok(not (app.session_overview(pg_temp.s('p', 1)) ?| array['phone', 'parent', 'fee']), 'R-GV-13: không có thông tin phụ huynh, học phí');
select is(app.session_overview(pg_temp.s('p', 1)) ->> 'class_id', pg_temp.c('p')::text, '767 Đầu màn trả mã lớp của buổi (ngăn kéo nhận xét dùng để vẽ radar)');

-- ================= Bị chặn (R-GV-08) =================
select pg_temp.sudo($$update app.class_session set assistant_id = null where id = pg_temp.s('p', 1)$$);
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select app.session_overview(pg_temp.s('p', 1))$$), 'HMT_KHONG_CO_QUYEN', 'R-GV-08: giáo viên không được phân công không xem đầu màn');
select is(pg_temp.err($$select app.teacher_attendance_sheet(pg_temp.s('p', 1))$$), 'HMT_KHONG_CO_QUYEN', 'R-GV-08: giáo viên không được phân công không xem bảng điểm danh');
select is(pg_temp.err($$select app.session_overview_base(pg_temp.s('p', 1))$$), '42501', 'Chặn: không gọi thẳng hàm phần tiến độ');
select is(pg_temp.err($$select app.session_people(pg_temp.s('p', 1))$$), '42501', 'Chặn: không gọi thẳng hàm lấy tên nhân sự của buổi');
reset role;
select is(has_function_privilege('anon', 'app.session_overview(uuid)', 'execute'), false, 'Chặn: người chưa đăng nhập không gọi được đầu màn');

select * from finish();
rollback;
