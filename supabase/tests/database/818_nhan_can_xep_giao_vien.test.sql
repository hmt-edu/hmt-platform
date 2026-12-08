-- KHO 4.3 (migration 818): nhãn «Cần xếp giáo viên» (staff_note, mig 808) hiện ở danh sách, bản ghi buổi, lọc được; gán người dạy thì nhãn tự hết. Dữ liệu giả.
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
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('gv3'), ('gv4'), ('tg3');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('gv3', 'CS1'), ('gv4', 'CS1'), ('tg3', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('gv3', 'TEACHER'), ('gv4', 'TEACHER'), ('tg3', 'TA')) as v (key, role) on v.key = u.key;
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

create function pg_temp.req(p_key text) returns uuid language sql stable security definer as $$ select id from app.session_request where coalesce(reason, note) = p_key $$;
grant execute on function pg_temp.req(text) to public;
-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).

-- Lớp có một khung giờ tuỳ ý (giáo viên, trợ giảng, thứ, giờ, lặp mỗi N tuần), duyệt luôn để sinh buổi.
create function pg_temp.mk(p_key text, p_teacher text, p_assistant text, p_weekday integer, p_start text, p_end text,
                           p_first date, p_total integer, p_repeat integer default 1) returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', p_first, 'total_sessions', p_total,
    'slots', jsonb_build_array(jsonb_build_object('weekday', p_weekday, 'start_time', p_start, 'end_time', p_end, 'repeat_weeks', p_repeat,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher),
                                                  'assistant_id', case when p_assistant is null then null else pg_temp.uid(p_assistant) end))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
create function pg_temp.n(p_key text) returns integer language sql stable security definer as $$
  select count(*)::int from app.class_session where class_id = pg_temp.c(p_key) and status_code in ('NHAP', 'DA_CHOT', 'DONE') $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp HX: gv3 dạy, tg3 trợ giảng, thứ Sáu 18:00–19:30, 2 buổi. Lớp HY: gv3 dạy, tg3 trợ giảng đúng ngày, giờ buổi sẽ thêm cuối lịch HX.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mk('hx', 'gv3', 'tg3', 5, '18:00', '19:30', pg_temp.fut() + 4, 2);
select pg_temp.mk('hy', 'gv3', 'tg3', 5, '18:00', '19:30', pg_temp.fut() + 18, 1);
select app.cancel_session(pg_temp.s('hx', 1), 'HUY_KHONG_PHI', 'TT_THOI_TIET');
create function pg_temp.added() returns uuid language sql stable security definer as $$
  select id from app.class_session where class_id = pg_temp.c('hx') and session_date = pg_temp.fut() + 18 $$;
grant execute on function pg_temp.added() to public;
create function pg_temp.codes(p_id uuid) returns jsonb language sql stable security definer as $$
  select app.session_labels(s) -> 'codes' from app.class_session s where s.id = p_id $$;
grant execute on function pg_temp.codes(uuid) to public;

select is((select staff_note from app.class_session where id = pg_temp.added()), 'Cần xếp giáo viên, trợ giảng (trùng giờ khi thêm buổi bù)',
          'Buổi thêm cuối bỏ cả giáo viên và trợ giảng bị trùng: nhãn nêu cả hai vai');
select ok(pg_temp.codes(pg_temp.added()) ? 'CAN_XEP_GV', 'Nhãn buổi có CAN_XEP_GV khi còn staff_note');
select is((select l ->> 'text' from app.class_session s, jsonb_array_elements(app.session_labels(s) -> 'labels') l
            where s.id = pg_temp.added() and l ->> 'code' = 'CAN_XEP_GV'), 'Cần xếp giáo viên, trợ giảng (trùng giờ khi thêm buổi bù)',
          'Chữ nhãn là nội dung staff_note');
select is((select count(*)::int from jsonb_array_elements(app.session_list(jsonb_build_object('labels', jsonb_build_array('CAN_XEP_GV'), 'class_id', pg_temp.c('hx'))) -> 'rows') r
            where (r ->> 'id')::uuid = pg_temp.added()), 1, 'Danh sách buổi lọc nhãn «Cần xếp giáo viên» ra buổi này');
select is((select count(*)::int from jsonb_array_elements(app.session_list(jsonb_build_object('labels', jsonb_build_array('CAN_XEP_GV'), 'class_id', pg_temp.c('hx'))) -> 'rows')),
          1, 'Lọc nhãn chỉ ra buổi cần xếp, không ra buổi khác của lớp');
select ok(app.session_record(pg_temp.added()) -> 'labels' @> '[{"code": "CAN_XEP_GV"}]', 'Bản ghi buổi có nhãn «Cần xếp giáo viên»');

-- Gán giáo viên (gv4 rảnh), chưa có trợ giảng: nhãn chỉ còn vai trợ giảng.
select app.change_session_staff(pg_temp.added(), pg_temp.uid('gv4'), null);
select is((select staff_note from app.class_session where id = pg_temp.added()), 'Cần xếp trợ giảng (trùng giờ khi thêm buổi bù)',
          'Gán giáo viên: nhãn chỉ còn «Cần xếp trợ giảng»');
-- Gán đủ trợ giảng: tg3 rảnh lại sau khi huỷ buổi lớp HY (trung tâm huỷ, buổi bù của HY rơi vào tuần sau).
select app.cancel_session(pg_temp.s('hy', 1), 'HUY_KHONG_PHI', 'TT_THOI_TIET');
select app.change_session_staff(pg_temp.added(), pg_temp.uid('gv4'), pg_temp.uid('tg3'));
select is((select staff_note from app.class_session where id = pg_temp.added()), null, 'Gán đủ người dạy: nhãn tự hết');
select ok(not (pg_temp.codes(pg_temp.added()) ? 'CAN_XEP_GV'), 'Hết staff_note thì hết nhãn CAN_XEP_GV');
select is((select staff_note from app.class_session where class_id = pg_temp.c('hx') and session_date = pg_temp.fut() + 11), null,
          'Buổi thường (không bị bỏ người) không có nhãn');

select * from finish();
rollback;
