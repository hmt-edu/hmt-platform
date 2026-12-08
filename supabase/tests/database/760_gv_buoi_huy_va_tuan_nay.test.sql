-- B-30-22 (migration 760): Kanban Lịch dạy có cột «Huỷ» (GV2-03) và khối «Tuần này» của Trang chủ giáo viên (GV2-04).
-- Luật: R-GV-08 (chỉ buổi của mình), R-GV-13, R-GV-14 (giờ do máy chủ tính), dấu Đúng/Trễ chụp lúc Done (migration 135). Dữ liệu giả.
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
-- (808: tránh trùng giờ giáo viên) r 20:00–21:30, q 16:00–17:30 (vẫn 1,5 giờ một buổi), p và x giữ 18:00–19:30.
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

-- ================= (1) Kanban Lịch dạy: cột «Huỷ» (GV2-03) =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is((pg_temp.my(false) ->> 'total')::int, 2, 'Mặc định như cũ: tuần này 2 buổi của tôi (dạy chính và trợ giảng), không có buổi Huỷ');
select is((pg_temp.my(true) ->> 'total')::int, 3, 'Bật p_include_cancelled: thêm buổi Huỷ cho cột «Huỷ» của Kanban');
-- Migration 809: khung giờ lưới (tham số) và các trường riêng của buổi.
select is(jsonb_build_array(pg_temp.my(false) -> 'grid_first_hour', pg_temp.my(false) -> 'grid_last_hour'), '[7, 22]'::jsonb,
  '809: Lịch dạy trả khung giờ lưới từ Cài đặt (mặc định 7–22 giờ)');
select is((select count(*)::int from jsonb_array_elements(pg_temp.my(false) -> 'rows') r
            where r -> 'fields' ?& array['work', 'deadline', 'class_report', 'attendance_match', 'substitute']), 2,
  '809: mỗi buổi có đủ trường Tiến độ việc, Hạn hoàn tất, Báo cáo lớp, Điểm danh khớp vận hành, Dạy thay');
select is((select r -> 'fields' -> 'deadline' from jsonb_array_elements(pg_temp.my(true) -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('r1')),
  'null'::jsonb, '809: buổi Huỷ không có Hạn hoàn tất');
select is((select r ->> 'status_code' from jsonb_array_elements(pg_temp.my(true) -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('r1')),
          'HUY_KHONG_PHI', 'Buổi Huỷ trả đúng trạng thái');
select ok((select r ->> 'status_name' is not null and r -> 'deadline_at' = 'null'::jsonb and r -> 'pending_reason' = 'null'::jsonb
             from jsonb_array_elements(pg_temp.my(true) -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('r1')),
          'Buổi Huỷ có tên trạng thái, không có hạn hoàn tất, không có việc còn thiếu');
select is((select count(*)::int from jsonb_array_elements(pg_temp.my(true, 'CAN_LAM') -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('r1')),
          0, 'Chế độ Cần làm không lấy buổi Huỷ dù bật tham số');
select is((select count(*)::int from jsonb_array_elements(pg_temp.my(true) -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('x1')),
          0, 'Chặn R-GV-08: không thấy buổi của giáo viên khác');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is((select count(*)::int from jsonb_array_elements(pg_temp.my(true) -> 'rows') r where (r ->> 'session_id')::uuid = pg_temp.h('r1')),
          0, 'Chặn R-GV-08: giáo viên khác không thấy buổi Huỷ của tôi');

-- ================= (2) Trang chủ «Tuần này» (GV2-04) =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is((pg_temp.week() ->> 'week_start')::date, pg_temp.wk(), 'Tuần bắt đầu thứ Hai (giờ Việt Nam)');
select is(pg_temp.week() -> 'sessions', '{"done": 1, "total": 2}'::jsonb, 'Buổi đã dạy / tổng: không tính buổi Huỷ, có buổi trợ giảng');
select is(pg_temp.week() -> 'hours', '{"done": 1.5, "total": 3.0}'::jsonb, 'Giờ đã dạy / tổng do máy chủ tính (R-GV-14, 18:00–19:30 = 1,5 giờ)');
select is(pg_temp.week() -> 'on_time' -> 'this_week', '{"done": 1, "on_time": 0, "late": 1, "unstamped": 0, "rate": 0.0}'::jsonb,
          'Đúng hạn tuần này theo dấu chụp lúc Done (p2 trễ)');
select is(pg_temp.week() -> 'on_time' -> 'last_week', '{"done": 1, "on_time": 1, "late": 0, "unstamped": 0, "rate": 100.0}'::jsonb,
          'Đúng hạn tuần trước (câu «Tuần trước: x/y buổi đúng hạn»)');
select is(pg_temp.week(pg_temp.wk() - 3) -> 'sessions', '{"done": 1, "total": 1}'::jsonb, 'Ngày bất kỳ của tuần trước trả số của tuần trước');
select is(pg_temp.week(pg_temp.wk() + 7) -> 'on_time' -> 'this_week' -> 'rate', 'null'::jsonb, 'Tuần chưa có buổi Done: tỉ lệ null (giao diện hiện «—»)');
select is((select array_agg(k order by k) from jsonb_object_keys(pg_temp.week()) k), array['hours', 'on_time', 'sessions', 'week_end', 'week_start'],
          'R-GV-13: chỉ số đếm, không tiền, SĐT, phụ huynh');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.week() -> 'sessions', '{"done": 1, "total": 2}'::jsonb, 'Chặn R-GV-08: gv2 chỉ thấy buổi của mình (q1 dạy chính, x1)');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.week() -> 'sessions', '{"done": 0, "total": 0}'::jsonb, 'Nhân viên không dạy: không thấy buổi của giáo viên');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select pg_temp.week()$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: không có quyền Điểm danh · Xem');
select is(pg_temp.err($$select pg_temp.my(true)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: Lịch dạy cần quyền Điểm danh · Xem');

-- ================= EXPLAIN trên dữ liệu giả lớn (50.000 buổi của giáo viên khác) =================
-- (808: tránh trùng giờ giáo viên) mỗi ngày tối đa 34 buổi, xếp nối nhau 30 phút; ngày lùi từ hôm trước tuần này để không chạm q1, x1.
select pg_temp.sudo($$insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code)
  select pg_temp.c('x'), pg_temp.cs('CS1'), 100 + n, pg_temp.wk() - 1 - (n % 1500),
         time '00:00' + (n / 1500) * interval '30 minutes', time '00:30' + (n / 1500) * interval '30 minutes', pg_temp.uid('gv2'), 'DONE'
    from generate_series(1, 50000) n$$);
select pg_temp.sudo($$analyze app.class_session$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
create temp table plan (line text);
grant all on plan to public;
select pg_temp.sudo($x$do $d$ declare r record; begin
  for r in explain (analyze, costs off, timing off, summary on)
    select s.id from app.class_session s
     where (s.teacher_id = pg_temp.uid('gv1') or s.assistant_id = pg_temp.uid('gv1'))
       and s.session_date between pg_temp.wk() - 7 and pg_temp.wk() + 6 and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')
  loop insert into plan values (r."QUERY PLAN"); end loop; end $d$$x$);
select diag(string_agg(line, E'\n')) from plan;
select ok((select bool_or(line ~ 'class_session_(teacher|assistant)_idx') from plan), 'EXPLAIN: tìm buổi tuần này theo chỉ mục người dạy, không quét cả bảng');
select ok((pg_temp.week() -> 'sessions' ->> 'total')::int = 2, '50.000 buổi của người khác không lẫn vào tuần của tôi');

select * from finish();
rollback;
