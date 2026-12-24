-- Migration 1079: màn «Điểm danh» nhóm ba tầng, mặc định Phụ trách › Giờ bắt đầu › Lớp (anh Trường 24/12). Dữ liệu giả; phần dựng chép bài 742,
-- thêm lớp p2 học 16:00 (giáo viên gv2, chưa giao phụ trách) để có hai giờ bắt đầu và nhóm «Chưa giao».
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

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
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p686.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p686.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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
-- D2 (migration 103): Done cần nhận xét 9 tiêu chí. Hàm giả này chụp tiêu chí, chấm mức 3 cho mọi em có mặt và thêm một dòng nội dung buổi (Q-231), để các bài D1c thử Done và trừ giờ.
create function pg_temp.fillreview(p_session uuid) returns void language plpgsql security definer as $$
begin
  insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select s.id, s.branch_id, rc.id, rc.group_code, rc.name, rc.sort_order
    from app.class_session s join app.class c on c.id = s.class_id
    join lateral app.review_criteria_for_subject(c.subject_code) rc on true
   where s.id = p_session
  on conflict do nothing;
  insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select sa.session_id, sa.branch_id, rc.id, sa.id, 'DA_DANH_GIA', 3
    from app.session_attendance sa join app.session_review_criterion rc on rc.session_id = sa.session_id
   where sa.session_id = p_session and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
  on conflict do nothing;
  -- GV (migration 107, Q-231): buổi thường cần ít nhất một dòng nội dung buổi mới Done được.
  insert into app.session_content_line (session_id, branch_id, sort_order, line_text)
  select s.id, s.branch_id, 1, 'Nội dung buổi giả' from app.class_session s where s.id = p_session
  on conflict do nothing;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;
-- ---------- Hồ sơ giả ----------
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1C01', 'Phụ huynh giả D1c', '0900101002', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1C0' || n, (select id from app.parent where code = 'PHD1C01'), 'Em giả D1c ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 6) n$$);

-- ---------- Lớp quá khứ P (4 buổi thứ Hai), lớp tương lai F, lớp riêng L ----------
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 4);
select pg_temp.mkclass('f', 'CB', pg_temp.fut(), 4);
select pg_temp.mkclass('l', 'LR', pg_temp.fut(), 3, 'gv1', '20:00', '21:30');  -- (808: tránh trùng giờ giáo viên)
select pg_temp.mkclass('p2', 'CB', pg_temp.past(), 4, 'gv2', '16:00', '17:30');
-- Ghi danh: ea (em 1, 4 giờ), ea2 (em 1, ghi danh thứ hai vào sau), eb (em 2, 0 giờ), ec (em 3, bảo lưu), ed (em 4, vào lớp muộn), ee (em 5, tạo hôm nay).
select pg_temp.sudo($$select pg_temp.mke('a', 1, true, 4)$$);
select pg_temp.sudo($$select pg_temp.mke('a2', 1, true, 4)$$);
select pg_temp.sudo($$select pg_temp.mke('b', 2, true, 0)$$);
select pg_temp.sudo($$select pg_temp.mke('c', 3, true, 4)$$);
select pg_temp.sudo($$select pg_temp.mke('d', 4, true, 4)$$);
select pg_temp.sudo($$select pg_temp.mke('e', 5, false, 4)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('a'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('a2'), pg_temp.c('p'), pg_temp.past() + 7);
select app.assign_enrollment_class(pg_temp.e('b'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('c'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('d'), pg_temp.c('p'), pg_temp.past() + 14);
select app.assign_enrollment_class(pg_temp.e('e'), pg_temp.c('p'), pg_temp.past() + 7);
select pg_temp.sudo($$select pg_temp.mke('g', 6, true, 4)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('g'), pg_temp.c('p2'), pg_temp.past());
select pg_temp.sudo($$update app.enrollment set status_code = 'BAO_LUU' where id = pg_temp.e('c')$$);

-- Mọi em trong danh sách một buổi cùng một trạng thái.
create function pg_temp.all_entries(p_n integer, p_status text) returns jsonb language sql stable security definer as $$
  select jsonb_agg(jsonb_build_object('student_id', student_id, 'status_code', p_status))
    from app.session_attendance where session_id = pg_temp.s('p', p_n) and is_active $$;
create function pg_temp.gvall(p_n integer, p_status text) returns integer language sql as $$
  select app.set_attendance_teacher(pg_temp.s('p', p_n), pg_temp.all_entries(p_n, p_status)) $$;
create function pg_temp.vhall(p_n integer, p_status text) returns integer language sql as $$
  select app.set_attendance_ops(pg_temp.s('p', p_n), pg_temp.all_entries(p_n, p_status)) $$;
-- «tình trạng|cách Done|cờ thiếu nhận xét|đã đóng dấu|trễ hạn».
create function pg_temp.ses(p_n integer) returns text language sql stable security definer as $$
  select concat_ws('|', status_code, coalesce(done_mode, '-'), done_missing_review::text, (completion_stamped_at is not null)::text,
                   coalesce(completion_late::text, '-'))
    from app.class_session where id = pg_temp.s('p', p_n) $$;
-- Số dòng trừ giờ của buổi và số em được trừ.
create function pg_temp.deducted(p_n integer) returns text language sql stable security definer as $$
  select count(*)::text || '|' || count(distinct enrollment_id)::text from app.hour_ledger
   where session_id = pg_temp.s('p', p_n) and entry_type = 'TRU_BUOI' $$;
create function pg_temp.bulk(p_ns integer[], p_reason text) returns jsonb language sql as $$
  select app.bulk_finish_sessions((select array_agg(pg_temp.s('p', n)) from unnest(p_ns) n), p_reason) $$;
grant execute on all functions in schema pg_temp to public;

-- Buổi 1, 2 của lớp p đã chốt. Buổi 1: giáo viên ghi có mặt hết, vận hành ghi đi muộn hết (lệch). Buổi 2: chưa ai ghi.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.close_session(pg_temp.s('p', 1));
select app.close_session(pg_temp.s('p', 2));
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select pg_temp.gvall(1, 'CO_MAT');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select pg_temp.vhall(1, 'DI_MUON');
create temp table n as select
  (select count(*) from app.session_attendance where session_id = pg_temp.s('p', 1) and is_active)::int as n1,
  (select count(*) from app.session_attendance where session_id = pg_temp.s('p', 2) and is_active)::int as n2;
grant select on n to authenticated;
create function pg_temp.f(p_extra jsonb default '{}') returns jsonb language sql stable as $$
  select jsonb_build_object('from', pg_temp.past(), 'to', pg_temp.past() + 7) || p_extra $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp p giao phụ trách cskh1, lớp p2 chưa giao. Chốt hai buổi đầu của p2 như p.
select pg_temp.sudo($$update app.class set cskh_id = pg_temp.uid('cskh1') where id = pg_temp.c('p')$$);
select pg_temp.sudo($$update app.class set cskh_id = null where id = pg_temp.c('p2')$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.close_session(pg_temp.s('p2', 1));
select app.close_session(pg_temp.s('p2', 2));

create function pg_temp.b(p_extra jsonb default '{}', p_limit integer default 100, p_offset integer default 0) returns jsonb language sql as $$
  select app.attendance_board(pg_temp.f(p_extra), p_limit, p_offset) $$;
create function pg_temp.code(p_key text) returns text language sql stable security definer as $$ select code from app.class where id = pg_temp.c(p_key) $$;
-- Chuỗi khoá «k1|k2|k3» của từng dòng, theo thứ tự máy chủ trả, bỏ trùng liền kề.
create function pg_temp.keys(p_board jsonb) returns text[] language sql as $$
  select array_agg(k order by i) from (
    select i, k, lag(k) over (order by i) as prev
      from (select i, concat_ws('|', r ->> 'k1', r ->> 'k2', r ->> 'k3') as k
              from jsonb_array_elements(p_board -> 'rows') with ordinality as x (r, i)) y) z
   where prev is distinct from k $$;
create function pg_temp.group_sum(p_board jsonb) returns integer language sql as $$
  select coalesce(sum((g ->> 'count')::int), 0)::int from jsonb_array_elements(p_board -> 'groups') g $$;
grant execute on all functions in schema pg_temp to public;
create temp table bd as select pg_temp.b() as d;
grant select on bd to authenticated;

-- ---------- Mặc định ba tầng ----------
select is(pg_temp.keys((select d from bd)),
          array['Giả cskh1|18:00|' || pg_temp.code('p'), '|16:00|' || pg_temp.code('p2')],
          'Không gửi group: mặc định Phụ trách › Giờ bắt đầu › Lớp, «Chưa giao» (khoá rỗng) sau cùng');
select is(pg_temp.group_sum((select d from bd)), ((select d from bd) ->> 'total')::int, 'Số đếm nhóm ba tầng cộng lại bằng tổng dòng');
select ok((select bool_and(g ? 'k3') from jsonb_array_elements((select d from bd) -> 'groups') g), 'Mảng groups có khoá k3');
select is((select count(*)::int from jsonb_array_elements((select d from bd) -> 'groups')), 2, 'Mỗi bộ (phụ trách, giờ, lớp) một dòng đếm');

-- ---------- Giờ bắt đầu tăng dần ----------
select is(pg_temp.keys(pg_temp.b('{"group": ["start_time"]}')), array['16:00', '18:00'], 'Nhóm theo Giờ bắt đầu: giờ sớm trước');
select is(pg_temp.keys(pg_temp.b('{"group": ["start_time", "class"]}')),
          array['16:00|' || pg_temp.code('p2'), '18:00|' || pg_temp.code('p')], 'Giờ › Lớp: khoá k2 là mã lớp');

-- ---------- Phân trang ở máy chủ giữ thứ tự nhóm ----------
select is((pg_temp.b('{}', 1, ((select d from bd) ->> 'total')::int - 1) -> 'rows' -> 0 ->> 'k1'), '',
          'Trang cuối: dòng cuối thuộc nhóm «Chưa giao»');
select is((pg_temp.b('{}', 1, 0) -> 'rows' -> 0 ->> 'k1'), 'Giả cskh1', 'Trang đầu: dòng đầu thuộc phụ trách có tên');
select is((pg_temp.b('{}', 1, 0) ->> 'total')::int, ((select d from bd) ->> 'total')::int, 'Tổng không đổi theo cỡ trang');

-- ---------- Liên kết cũ hai tầng vẫn chạy ----------
select is((pg_temp.b('{"group": ["date", "class"]}') -> 'rows' -> 0 ->> 'k1'), (pg_temp.past() + 7)::text, 'group=date,class: tầng một là ngày, ngày mới trước');
select ok((pg_temp.b('{"group": ["date", "class"]}') -> 'rows' -> 0 ->> 'k3') is null, 'group=date,class: không có tầng ba');
select is(pg_temp.group_sum(pg_temp.b('{"group": ["date", "class"]}')), ((select d from bd) ->> 'total')::int, 'Hai tầng: số đếm cộng lại bằng tổng');
select is(jsonb_array_length(pg_temp.b('{"group": []}') -> 'groups'), 0, 'group rỗng: không nhóm, không đếm nhóm');

-- ---------- Bị chặn ----------
select is(pg_temp.err($$select app.attendance_board(pg_temp.f('{"group": ["cskh", "start_time", "class", "date"]}'))$$), 'HMT_NHOM_SAI', 'Chặn bốn tầng');
select is(pg_temp.err($$select app.attendance_board(pg_temp.f('{"group": ["cskh", "class", "cskh"]}'))$$), 'HMT_NHOM_SAI', 'Chặn trùng trường ở tầng ba');
select is(pg_temp.err($$select app.attendance_board(pg_temp.f('{"group": ["phong"]}'))$$), 'HMT_NHOM_SAI', 'Chặn trường nhóm không cho phép');
select is(pg_temp.err($$select app.attendance_group_key('date', current_date, null, null, null, null)$$), '42501', 'Hàm khoá nhóm không cho gọi thẳng');

-- ---------- Giáo viên vẫn bị chặn (phạm vi như cũ) ----------
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select isnt(pg_temp.err($$select app.attendance_board(pg_temp.f())$$), null, 'Giáo viên không đọc được bảng Điểm danh');

select * from finish();
rollback;
