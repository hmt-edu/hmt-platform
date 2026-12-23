-- D-1204-02 (migration 788): app.teacher_my_sessions trả thêm Giáo viên, Cơ sở, Hình thức học cho cột bảng Lịch dạy (GV2-03).
-- Luật: R-GV-08 (chỉ buổi của mình, không đổi), R-GV-13 (không tiền, SĐT). Dữ liệu giả.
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
-- Thứ Hai tuần này và tuần trước (giờ Việt Nam).
create function pg_temp.wk() returns date language sql stable as $$ select date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date)::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.mkclass(p_key text, p_type text, p_first date, p_total integer, p_teacher text default 'gv1',
                                 p_start text default '18:00', p_end text default '19:30') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', p_type, 'level_code', case when p_type = 'LR' then null else 'A' end, 'max_students', 0, 'start_date', p_first,
    'total_sessions', p_total,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', p_start, 'end_time', p_end, 'repeat_weeks', 1,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
-- Buổi thứ n (theo ngày) của lớp.
create function pg_temp.s(p_key text, p_n integer) returns uuid language sql stable security definer as $$
  select id from app.class_session where class_id = pg_temp.c(p_key) and session_no = p_n and status_code not in ('HUY_KHONG_PHI', 'DA_THAY') $$;
grant execute on all functions in schema pg_temp to public;
create temp table hs (key text primary key, id uuid);
grant all on hs to public;
create function pg_temp.h(p_key text) returns uuid language sql stable as $$ select id from hs where key = p_key $$;
create function pg_temp.week(p date default null) returns jsonb language sql as $$ select app.teacher_week_summary(p) $$;
create function pg_temp.my(p_cancel boolean, p_mode text default 'NGAY') returns jsonb language sql as $$
  select app.teacher_my_sessions(p_mode, pg_temp.wk(), pg_temp.wk() + 6, 50, 0, null, null, p_cancel) $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;

select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
-- Lớp p: gv1 dạy thứ Hai tuần trước và tuần này. Lớp r: gv1, thứ Hai tuần này (sẽ Huỷ). Lớp q: gv2 dạy, gv1 trợ giảng. Lớp x: chỉ gv2.
select pg_temp.mkclass('p', 'CB', pg_temp.wk() - 7, 2);
-- (808: tránh trùng giờ giáo viên) r 20:00–21:30, q 16:00–17:30, p và x giữ 18:00–19:30.
select pg_temp.mkclass('r', 'CB', pg_temp.wk(), 1, 'gv1', '20:00', '21:30');
select pg_temp.mkclass('q', 'CB', pg_temp.wk(), 1, 'gv2', '16:00', '17:30');
select pg_temp.mkclass('x', 'CB', pg_temp.wk(), 1, 'gv2');
select pg_temp.sudo($$update app.class_session set assistant_id = pg_temp.uid('gv1') where class_id = pg_temp.c('q')$$);
select pg_temp.sudo($$insert into hs values ('p1', pg_temp.s('p', 1)), ('p2', pg_temp.s('p', 2)), ('r1', pg_temp.s('r', 1)), ('q1', pg_temp.s('q', 1)), ('x1', pg_temp.s('x', 1))$$);
-- Tuần trước: p1 Done đúng hạn. Tuần này: p2 Done trễ hạn, q1 Đã chốt, r1 Huỷ không phí; x1 (của gv2) Done đúng hạn.
select pg_temp.sudo($$update app.class_session set status_code = 'DONE', completion_late = false where id in (pg_temp.h('p1'), pg_temp.h('x1'))$$);
select pg_temp.sudo($$update app.class_session set status_code = 'DONE', completion_late = true where id = pg_temp.h('p2')$$);
select pg_temp.sudo($$update app.class_session set status_code = 'DA_CHOT' where id = pg_temp.h('q1')$$);
select pg_temp.sudo($$update app.class_session set status_code = 'HUY_KHONG_PHI' where id = pg_temp.h('r1')$$);
-- ================= 4 trường mới, đọc đúng từ lớp và cơ sở =================
select pg_temp.sudo($$update app.class set delivery_mode_code = 'ONL' where id = pg_temp.c('r')$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is((select r ->> 'teacher_name' from jsonb_array_elements(pg_temp.my(true) -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('r1')),
          'Giả gv1', 'Trả tên hiển thị giáo viên dạy chính của buổi');
select is((select r ->> 'branch_name' from jsonb_array_elements(pg_temp.my(true) -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('r1')),
          (select name from app.branch where code = 'CS1'), 'Trả tên cơ sở của buổi');
select is((select r ->> 'delivery_mode_code' from jsonb_array_elements(pg_temp.my(true) -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('r1')),
          'ONL', 'Trả hình thức học của lớp (Online)');
select ok((select r ->> 'delivery_mode_name' is not null from jsonb_array_elements(pg_temp.my(true) -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('r1')),
          'Hình thức học có tên đọc từ danh mục');
select is((select r ->> 'teacher_name' from jsonb_array_elements(pg_temp.my(true) -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('q1')),
          'Giả gv2', 'Buổi tôi làm trợ giảng: Giáo viên là người dạy chính, không phải tôi');
-- ================= Luật cũ vẫn giữ =================
select is((pg_temp.my(true) ->> 'total')::int, 3, 'Số buổi và phạm vi không đổi so với 760');
select is((select count(*)::int from jsonb_array_elements(pg_temp.my(true) -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('x1')),
          0, 'Chặn R-GV-08: vẫn không thấy buổi của giáo viên khác');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select app.teacher_my_sessions()$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: người không có quyền xem buổi dạy vẫn bị từ chối');
select * from finish();
rollback;
