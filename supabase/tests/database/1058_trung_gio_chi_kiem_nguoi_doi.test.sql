-- Migration 1058 (Chat 16:30 23/12/2026): sửa buổi chỉ đổi trợ giảng thì chỉ kiểm trợ giảng; chỉ đổi giáo viên thì chỉ kiểm giáo viên;
-- đổi ngày, giờ thì kiểm cả hai như mig 808. Dữ liệu giả.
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
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('gv3'), ('gv4'), ('tg3'), ('tg4');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m1058.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m1058.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('gv3', 'CS1'), ('gv4', 'CS1'), ('tg3', 'CS1'), ('tg4', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('gv3', 'TEACHER'), ('gv4', 'TEACHER'), ('tg3', 'TA'), ('tg4', 'TA')) as v (key, role) on v.key = u.key;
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

select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHM105801', 'Phụ huynh giả TG', '0900101058', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1C0' || n, (select id from app.parent where code = 'PHM105801'), 'Em giả TG ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 2) n$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'YEU_CAU_BUOI', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);


-- Buổi 1 (theo số buổi) của lớp, và sửa thẳng một dòng buổi (như các hàm đổi giáo viên, gắn trợ giảng ghi xuống bảng).
create function pg_temp.b1(p_key text) returns uuid language sql stable security definer as $$
  select id from app.class_session where class_id = pg_temp.c(p_key) and session_no = 1 $$;
create function pg_temp.upd(p_key text, p_set text) returns void language plpgsql security definer as $$
begin execute format('update app.class_session set %s where id = %L', p_set, pg_temp.b1(p_key)); end $$;
-- Dữ liệu cũ (nạp trước mig 808): ghi thẳng, tắt tạm trigger kiểm trùng giờ. Chạy hết sự kiện trigger hoãn trước (set constraints all
-- immediate): ALTER TABLE bị từ chối khi bảng còn sự kiện trigger chờ trong giao dịch. Không dùng session_replication_role: vai chạy
-- kiểm thử không phải superuser.
create function pg_temp.legacy(p_key text, p_set text) returns void language plpgsql security definer as $$
begin
  set constraints all immediate;
  alter table app.class_session disable trigger class_session_staff_clash_upd;
  perform pg_temp.upd(p_key, p_set);
  alter table app.class_session enable trigger class_session_staff_clash_upd;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp A: gv1 dạy, tg3 trợ giảng. Lớp B: gv2 dạy, cùng giờ (thứ Hai 18:00–19:30, 2 tuần sau), chưa có trợ giảng.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mk('a', 'gv1', 'tg3', 1, '18:00', '19:30', pg_temp.fut(), 1);
select pg_temp.mk('b', 'gv2', null, 1, '18:00', '19:30', pg_temp.fut(), 1);
select is(pg_temp.n('a') + pg_temp.n('b'), 2, 'Hai lớp cùng giờ, khác người dạy: sinh đủ buổi');

-- Ca 1: chỉ đổi trợ giảng. Giáo viên của buổi B đã trùng giờ từ dữ liệu cũ (gv1 dạy cả A và B).
select pg_temp.legacy('b', 'teacher_id = ' || quote_literal(pg_temp.uid('gv1')));
select is(pg_temp.err($$select pg_temp.upd('b', 'assistant_id = ' || quote_literal(pg_temp.uid('tg4')))$$), null,
          'Chỉ đổi trợ giảng: trùng giờ cũ của giáo viên không chặn việc gắn trợ giảng');
select is((select assistant_id from app.class_session where id = pg_temp.b1('b')), pg_temp.uid('tg4'),
          'Chỉ đổi trợ giảng: trợ giảng mới được ghi');
select is(pg_temp.err($$select pg_temp.upd('b', 'assistant_id = ' || quote_literal(pg_temp.uid('tg3')))$$), 'HMT_TRUNG_GIO_NGUOI_DAY',
          'Chỉ đổi trợ giảng: trợ giảng mới đã có buổi chồng giờ thì vẫn bị chặn');

-- Ca 2: chỉ đổi giáo viên. Trợ giảng của buổi B đã trùng giờ từ dữ liệu cũ (tg3 ở cả A và B).
select pg_temp.legacy('b', 'teacher_id = ' || quote_literal(pg_temp.uid('gv2')) || ', assistant_id = ' || quote_literal(pg_temp.uid('tg3')));
select is(pg_temp.err($$select pg_temp.upd('b', 'teacher_id = ' || quote_literal(pg_temp.uid('gv3')))$$), null,
          'Chỉ đổi giáo viên: trùng giờ cũ của trợ giảng không chặn việc đổi giáo viên');
select is((select teacher_id from app.class_session where id = pg_temp.b1('b')), pg_temp.uid('gv3'),
          'Chỉ đổi giáo viên: giáo viên mới được ghi');
select is(pg_temp.err($$select pg_temp.upd('b', 'teacher_id = ' || quote_literal(pg_temp.uid('gv1')))$$), 'HMT_TRUNG_GIO_NGUOI_DAY',
          'Chỉ đổi giáo viên: giáo viên mới đã có buổi chồng giờ thì vẫn bị chặn');

-- Ca 3: đổi giờ thì kiểm cả hai như cũ. Buổi B (gv3, tg3 trùng cũ với A) dời 15 phút vẫn chồng A: chặn vì trợ giảng.
select is(pg_temp.err($$select pg_temp.upd('b', $s$start_time = '18:15', end_time = '19:45'$s$)$$), 'HMT_TRUNG_GIO_NGUOI_DAY',
          'Đổi giờ: kiểm cả giáo viên và trợ giảng, trợ giảng trùng thì bị chặn');
-- Bỏ trợ giảng trùng (dữ liệu cũ) rồi dời giờ: không còn ai trùng thì được.
select pg_temp.legacy('b', 'assistant_id = null');
select is(pg_temp.err($$select pg_temp.upd('b', $s$start_time = '18:15', end_time = '19:45'$s$)$$), null,
          'Đổi giờ: không ai trùng thì được');
-- Câu lỗi giữ dạng của mig 808, không có hai dấu cách.
select ok(app.staff_clash_message(jsonb_build_object('role', 'Trợ giảng', 'name', '', 'line', 'L · Buổi 1')) not like '%  %',
          'Câu lỗi trùng giờ không có hai dấu cách khi người chưa có tên');

select * from finish();
rollback;
