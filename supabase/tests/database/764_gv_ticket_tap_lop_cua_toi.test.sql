-- B-30-25 (migration 764): phạm vi ticket của giáo viên tính tập lớp của tôi MỘT lần (app.teacher_class_tickets, app.teacher_ticket_list).
-- Kết quả phải GIỐNG HỆT điều kiện cũ (is_assigned_to_class từng ticket), có ca bị chặn; EXPLAIN và thời gian trước/sau trên dữ liệu giả lớn
-- (kèm việc đêm 30/11 mục 3: EXPLAIN app.teacher_report_*). Không bật DB trên Mac: kế hoạch in bằng diag vào log CI. Luật R-CS-10, R-GV-13, R-GV-25.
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

-- Thời gian một lần gọi (mili giây), chạy với vai trò đang đặt.
create function pg_temp.ms(p_sql text) returns numeric language plpgsql as $$
declare t0 timestamptz := clock_timestamp();
begin
  execute p_sql;
  return round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1);
end $$;
create temp table plan (q text, line text);
grant all on plan to public;
create temp table tm (fn text, ms numeric);
grant all on tm to public;
-- 200 lớp giả (chỉ dùng mã, không tạo lớp thật).
create temp table fk (n integer primary key, id uuid not null default gen_random_uuid());
insert into fk (n) select generate_series(0, 199);
grant select on fk to public;
-- In kế hoạch của một câu (chạy với quyền chủ bài kiểm, claims của người gọi vẫn giữ nên auth.uid() là giáo viên).
create function pg_temp.explain(p_q text, p_sql text) returns void language plpgsql security definer as $$
declare r record;
begin
  for r in execute 'explain (analyze, costs off, timing off, summary on) ' || p_sql loop
    insert into plan values (p_q, r."QUERY PLAN");
  end loop;
end $$;
-- Thời gian một câu với quyền chủ bài kiểm (đo điều kiện cũ).
create function pg_temp.sms(p_sql text) returns numeric language plpgsql security definer as $$
declare t0 timestamptz := clock_timestamp();
begin
  execute p_sql;
  return round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1);
end $$;
-- Ticket người gọi thấy theo điều kiện CŨ (trước 764), sắp theo id để so với hàm mới.
create function pg_temp.old_ids() returns uuid[] language sql stable security definer as $$
  select coalesce(array_agg(t.id order by t.id), '{}') from app.ticket t
   where t.branch_id = app.current_branch_id()
     and (t.created_by = (select auth.uid()) or (t.class_id is not null and app.is_assigned_to_class(t.class_id))) $$;
-- 842 (anh chốt 14/12 00:54, Chat 02:52): danh sách Hỗ trợ chỉ gồm yêu cầu do chính người gọi tạo hoặc được giao cho người gọi (cùng cơ sở).
create function pg_temp.own_ids() returns uuid[] language sql stable security definer as $$
  select coalesce(array_agg(t.id order by t.id), '{}') from app.ticket t
   where t.branch_id = app.current_branch_id() and (t.created_by = (select auth.uid()) or t.assignee_id = (select auth.uid())) $$;
create function pg_temp.ids(p jsonb) returns uuid[] language sql immutable as $$
  select coalesce(array_agg((r ->> 'id')::uuid order by (r ->> 'id')::uuid), '{}') from jsonb_array_elements(p -> 'rows') r $$;
create function pg_temp.tk(p_code text) returns uuid language sql stable security definer as $$ select id from app.ticket where code = p_code $$;
-- Tập lớp của tôi như 764 tính (để in EXPLAIN «sau»).
create function pg_temp.my_classes() returns uuid[] language sql stable security definer as $$
  select array(select sl.class_id from app.class_slot sl where sl.is_active and (sl.teacher_id = (select auth.uid()) or sl.assistant_id = (select auth.uid()))
               union
               select s.class_id from app.class_session s where s.teacher_id = (select auth.uid()) or s.assistant_id = (select auth.uid())) $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1C08', 'Phụ huynh giả EXP', '0900101008', pg_temp.cs('CS1'))$$);

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;

select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
-- Lớp p: gv1 dạy thứ Hai tuần trước và tuần này (cả hai Done). Lớp q: gv2 dạy, gv1 trợ giảng buổi. Lớp x: chỉ gv2.
select pg_temp.mkclass('p', 'CB', pg_temp.wk() - 7, 2);
select pg_temp.mkclass('q', 'CB', pg_temp.wk(), 1, 'gv2', '16:00', '17:30');  -- (808: tránh trùng giờ giáo viên)
select pg_temp.mkclass('x', 'CB', pg_temp.wk(), 1, 'gv2');
select pg_temp.sudo($$update app.class_session set assistant_id = pg_temp.uid('gv1') where class_id = pg_temp.c('q')$$);
select pg_temp.sudo($$insert into hs values ('p1', pg_temp.s('p', 1)), ('p2', pg_temp.s('p', 2))$$);
select pg_temp.sudo($$update app.class_session set status_code = 'DONE', completion_late = false where id in (pg_temp.h('p1'), pg_temp.h('p2'))$$);

-- ================= (0) 764 giữ NGUYÊN phạm vi: so với điều kiện cũ trên bộ ca nhỏ =================
-- S1 lớp p (CSKH tạo), S2 lớp q (gv1 trợ giảng), S3 lớp x (gv1 không dạy), S4 không lớp do gv1 tạo, S5 lớp x do gv1 tạo, S6 lớp p ở cơ sở CS5.
select pg_temp.sudo($$set local session_replication_role = 'replica';
  insert into app.ticket (code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, parent_id,
                          response_due_at, resolve_due_at, class_id, created_by)
  select 'EXP-' || v.k, 'DN', pg_temp.cs(v.cs), 'Ca ' || v.k, 'x', 'GOI_DIEN', 'DN_01_01', 'THUONG', (select id from app.parent where code = 'PHD1C08'),
         now() + interval '1 day', now() + interval '2 days', case when v.cl is not null then pg_temp.c(v.cl) end, pg_temp.uid(v.cb)
    from (values ('S1', 'CS1', 'p', 'cskh1'), ('S2', 'CS1', 'q', 'cskh1'), ('S3', 'CS1', 'x', 'cskh1'), ('S4', 'CS1', null, 'gv1'),
                 ('S5', 'CS1', 'x', 'gv1'), ('S6', 'CS5', 'p', 'cskh1')) as v (k, cs, cl, cb);
  set local session_replication_role = 'origin'$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.ids(app.teacher_class_tickets(100)), pg_temp.old_ids(), '764 teacher_class_tickets (gv1): giống hệt điều kiện cũ');
select is(pg_temp.ids(app.teacher_ticket_list(100)), pg_temp.own_ids(), '842 teacher_ticket_list (gv1): chỉ yêu cầu do gv1 tạo');
select ok(not pg_temp.tk('EXP-S1') = any (pg_temp.ids(app.teacher_ticket_list(100))), 'Chặn 842: gv1 không thấy ticket CSKH tạo cho lớp mình dạy (S1)');
select ok(pg_temp.tk('EXP-S4') = any (pg_temp.ids(app.teacher_ticket_list(100))) and pg_temp.tk('EXP-S5') = any (pg_temp.ids(app.teacher_ticket_list(100))),
  '842: gv1 thấy ticket mình tạo (S4, S5), kể cả lớp mình không dạy');
select is(cardinality(pg_temp.ids(app.teacher_class_tickets(100))), 4, 'gv1 thấy S1 (lớp mình), S2 (trợ giảng buổi), S4, S5 (mình tạo)');
select ok(not pg_temp.tk('EXP-S3') = any (pg_temp.ids(app.teacher_ticket_list(100))), 'Chặn R-CS-10: gv1 không thấy ticket lớp x mình không dạy');
select ok(not pg_temp.tk('EXP-S6') = any (pg_temp.ids(app.teacher_class_tickets(100))), 'Chặn: ticket lớp mình nhưng ở cơ sở khác không hiện (như cũ)');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.ids(app.teacher_class_tickets(100)), pg_temp.old_ids(), '764 teacher_class_tickets (gv2): giống hệt điều kiện cũ');
select is(pg_temp.ids(app.teacher_ticket_list(100)), pg_temp.own_ids(), '842 teacher_ticket_list (gv2): chỉ yêu cầu do gv2 tạo (không có ca nào)');
select is(cardinality(pg_temp.ids(app.teacher_ticket_list(100))), 0, 'Chặn 842: gv2 dạy lớp q, x nhưng không thấy ticket người khác tạo (S2, S3)');
select ok(not pg_temp.tk('EXP-S1') = any (pg_temp.ids(app.teacher_class_tickets(100))), 'Chặn R-CS-10: gv2 không thấy ticket lớp p');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select app.teacher_ticket_list()$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: tài khoản không vai trò');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');

-- ================= Dữ liệu giả lớn (vừa đủ, CI không chậm; Chat 21:10) =================
-- 20.000 buổi Done của gv2 cùng cơ sở CS1, rải 200 lớp giả × 100 buổi. Dữ liệu thật có nhiều lớp; dồn hết buổi vào 1–2 lớp
-- làm planner ước sai truy vấn của app.is_assigned_to_class (lần đo bdd862b2: 68 giây, xem mô tả #985).
select pg_temp.sudo($$set local session_replication_role = 'replica';
  insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code)
  select (select fk.id from fk where fk.n = g % 200), pg_temp.cs('CS1'), 100 + g / 200, pg_temp.wk() - 7 * (g / 200) - g % 7, '18:00', '19:30',
         pg_temp.uid('gv2'), 'DONE'
    from generate_series(0, 19999) g;
  set local session_replication_role = 'origin'$$);
-- Ticket: 3 của gv1 (lớp p); 2.000 gắn các lớp giả cùng cơ sở CS1 (gv2 tạo); 5.000 ở cơ sở CS5.
select pg_temp.sudo($$set local session_replication_role = 'replica';
  insert into app.ticket (code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, parent_id,
                          response_due_at, resolve_due_at, class_id, created_by)
  select 'DN-EXP-' || g, 'DN', case when g <= 2003 then pg_temp.cs('CS1') else pg_temp.cs('CS5') end, 'Đề nghị giả ' || g, 'x',
         'GOI_DIEN', 'DN_01_01', 'THUONG', (select id from app.parent where code = 'PHD1C08'), now() + interval '1 day', now() + interval '2 days',
         case when g <= 3 then pg_temp.c('p') when g <= 2003 then (select fk.id from fk where fk.n = g % 200) end,
         case when g <= 3 then pg_temp.uid('gv1') else pg_temp.uid('gv2') end
    from generate_series(1, 7003) g;
  set local session_replication_role = 'origin'$$);
select pg_temp.sudo($$analyze app.class_session$$);
select pg_temp.sudo($$analyze app.ticket$$);

select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
-- Chặn treo CI: một câu quá 60 giây thì bài đỏ thay vì chạy mãi.
set local statement_timeout = '60s';

-- ================= (1) teacher_report_rows, CTE «mine»: buổi Done của tôi trong tháng =================
select pg_temp.explain('report', $q$
  select s.id from app.class_session s
   where (s.teacher_id = pg_temp.uid('gv1') or s.assistant_id = pg_temp.uid('gv1'))
     and s.status_code = 'DONE'
     and s.session_date >= date_trunc('month', pg_temp.wk())::date and s.session_date < (date_trunc('month', pg_temp.wk()) + interval '1 month')::date $q$);
select diag(string_agg(line, E'\n')) from plan where q = 'report';
select ok((select bool_or(line ~ 'class_session_(teacher|assistant)_idx') from plan where q = 'report'),
  'EXPLAIN báo cáo: buổi của tôi trong tháng đi chỉ mục người dạy + ngày, không quét 20.000 buổi');

-- ================= (2) Phạm vi ticket giáo viên: TRƯỚC 764 (is_assigned_to_class từng ticket) và SAU 764 (tập lớp tính một lần) =================
select pg_temp.explain('ticket', $q$
  select t.id from app.ticket t
   where case when false then t.class_id is not null or t.ticket_type = 'GV'
              else t.branch_id = pg_temp.cs('CS1')
                   and (t.created_by = pg_temp.uid('gv1') or (t.class_id is not null and app.is_assigned_to_class(t.class_id))) end $q$);
select diag('TRƯỚC 764:' || E'\n' || string_agg(line, E'\n')) from plan where q = 'ticket';
select pg_temp.explain('ticket_sau', format($q$
  select t.id from app.ticket t
   where case when false then t.class_id is not null or t.ticket_type = 'GV'
              else t.branch_id = pg_temp.cs('CS1') and (t.created_by = pg_temp.uid('gv1') or t.class_id = any (%L::uuid[])) end $q$, pg_temp.my_classes()));
select diag('SAU 764:' || E'\n' || string_agg(line, E'\n')) from plan where q = 'ticket_sau';
select ok((select bool_or(line ~ 'ticket_(branch_status_due|class|created_by)_idx') from plan where q = 'ticket_sau'),
  'EXPLAIN sau 764: phạm vi giáo viên đi chỉ mục, không quét 7.000 ticket');
select ok(not (select bool_or(line ~ 'is_assigned_to_class') from plan where q = 'ticket_sau'), 'Sau 764: không gọi is_assigned_to_class từng ticket');

-- ================= (3) Gọi hàm thật với vai giáo viên: kết quả đúng, thời gian in ra log =================
select is(pg_temp.ids(app.teacher_class_tickets(100)), pg_temp.old_ids(), 'Dữ liệu lớn: teacher_class_tickets giống hệt điều kiện cũ');
select is(pg_temp.ids(app.teacher_ticket_list(100)), pg_temp.own_ids(), 'teacher_ticket_list: chỉ ticket gv1 tạo, 7.000 ticket giả không lẫn vào');
select is((app.teacher_report_sessions(pg_temp.wk()) ->> 'total')::int,
          case when date_trunc('month', pg_temp.wk() - 7) = date_trunc('month', pg_temp.wk()) then 2 else 1 end,
          'teacher_report_sessions: chỉ buổi Done của tôi trong tháng');
insert into tm values
  ('trước 764: điều kiện cũ (chỉ phạm vi)', pg_temp.sms($$select pg_temp.old_ids()$$)),
  ('teacher_class_tickets', pg_temp.ms($$select app.teacher_class_tickets()$$)),
  ('teacher_ticket_list(nhóm CLASS, tìm)', pg_temp.ms($$select app.teacher_ticket_list(50, 0, null, null, 'gia', null, null, null, null, null, null, 'CLASS')$$)),
  ('teacher_class_tickets(DANG_MO)', pg_temp.ms($$select app.teacher_class_tickets(50, 0, null, 'DANG_MO')$$)),
  ('teacher_report_summary', pg_temp.ms(format('select app.teacher_report_summary(%L)', pg_temp.wk()))),
  ('teacher_report_sessions', pg_temp.ms(format('select app.teacher_report_sessions(%L)', pg_temp.wk()))),
  ('teacher_report_classes', pg_temp.ms(format('select app.teacher_report_classes(%L)', pg_temp.wk())));
select diag('Thời gian gọi (ms, gv1, 20.000 buổi / 200 lớp + 7.003 ticket giả, 2.000 cùng cơ sở): ' || string_agg(fn || ' ' || ms, ' · ')) from tm;
-- Ngưỡng rộng (máy CI chậm hơn máy thật); vượt là dấu hiệu quét cả bảng hoặc gọi hàm từng dòng quá đắt.
select ok((select max(ms) from tm where fn like 'teacher_class_tickets%' or fn like 'teacher_ticket_list%') < 2000,
  'Ngưỡng: teacher_class_tickets, teacher_ticket_list dưới 2 giây khi cơ sở có 2.000 ticket gắn lớp');
select ok((select max(ms) from tm where fn like 'teacher_report%') < 1000, 'Ngưỡng: teacher_report_* dưới 1 giây');

select * from finish();
rollback;
