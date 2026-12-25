-- Mig 1109 (Chat 15:22 25/12): EXPLAIN (ANALYZE) danh sách học sinh và đọc thẳng app.student ở vai Trưởng cơ sở, cơ sở có
-- khoảng 1.550 em hồ sơ cơ sở mình + 300 em hồ sơ cơ sở khác đang học ở cơ sở mình, giữa 20.000 em của cơ sở khác.
-- Không bật DB trên Mac: kế hoạch, thời gian in bằng diag vào log CI job «DB (pgTAP)». Chỉ đọc, không đổi hàm. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('bm5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@x1109.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@x1109.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'BRANCH_MANAGER' from u;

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
-- In kế hoạch với quyền người gọi (không security definer) để RLS của app.student có hiệu lực.
create function pg_temp.explain(p_q text, p_sql text) returns void language plpgsql as $$
declare r record;
begin
  for r in execute 'explain (analyze, costs off, timing off, summary on) ' || p_sql loop
    insert into plan values (p_q, r."QUERY PLAN");
  end loop;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Phạm vi thật của Trưởng cơ sở in ra log; bài đo ở phạm vi Cơ sở (nhánh mig 1109 sửa).
select diag('Phạm vi STUDENT · XEM của BRANCH_MANAGER: ' || coalesce((select string_agg(scope_code, ',') from app.permission
  where role_code = 'BRANCH_MANAGER' and module_code = 'STUDENT' and action_code = 'XEM' and is_active), 'không có'));
select pg_temp.sudo($$update app.permission set scope_code = 'CO_SO', is_active = true
  where role_code = 'BRANCH_MANAGER' and module_code = 'STUDENT' and action_code = 'XEM'$$);

-- ================= Dữ liệu giả lớn =================
-- 1.550 em hồ sơ CS5 (mỗi em một ghi danh Đang học ở CS5); 20.000 em hồ sơ CS4 (mỗi em một ghi danh ở CS4),
-- trong đó 300 em có thêm ghi danh Đang học ở CS5. Bỏ qua khoá ngoại, trigger khi nạp (session_replication_role).
select pg_temp.sudo($$set local session_replication_role = 'replica';
  insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSX1109-5-' || g, gen_random_uuid(), 'Em giả năm ' || g, 2012, pg_temp.cs('CS5') from generate_series(1, 1550) g;
  insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSX1109-4-' || g, gen_random_uuid(), 'Em giả bốn ' || g, 2012, pg_temp.cs('CS4') from generate_series(1, 20000) g;
  insert into app.enrollment (code, student_id, parent_id, branch_id, status_code)
  select 'GDX1109-' || s.code, s.id, s.parent_id, s.branch_id, 'DANG_HOC' from app.student s where s.code like 'HSX1109-%';
  insert into app.enrollment (code, student_id, parent_id, branch_id, status_code)
  select 'GDX1109-5-' || s.code, s.id, s.parent_id, pg_temp.cs('CS5'), 'DANG_HOC'
    from app.student s where s.code like 'HSX1109-4-%' and substring(s.code from 11)::int <= 300;
  set local session_replication_role = 'origin'$$);
select pg_temp.sudo($$analyze app.student$$);
select pg_temp.sudo($$analyze app.enrollment$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
-- Chặn treo CI: một câu quá 60 giây thì bài đỏ thay vì chạy mãi.
set local statement_timeout = '60s';

-- ================= (1) Đọc thẳng app.student (RLS student_read) =================
select pg_temp.explain('rls', $q$ select count(*) from app.student s where s.code like 'HSX1109-%' $q$);
select diag(string_agg(line, E'\n')) from plan where q = 'rls';
select is((select count(*)::int from app.student s where s.code like 'HSX1109-%'), 1850,
  'RLS: Trưởng cơ sở CS5 đọc 1.550 em hồ sơ CS5 + 300 em học ở CS5, không đọc 19.700 em CS4 khác');
select ok((select bool_and(line !~ 'loops=2[0-9]{4}') from plan where q = 'rls'),
  'EXPLAIN RLS: tập em học ở cơ sở tính một lần, không gọi lặp theo từng em');

-- ================= (2) Điều kiện phạm vi của app.list_students =================
select pg_temp.explain('list', format($q$
  select s.id from app.student s
   where s.record_status = 'DANG_DUNG'
     and (s.branch_id = any (%L::uuid[]) or s.id in (select app.studying_student_ids(%L::uuid[], true)))
   order by s.code limit 50 $q$, array[pg_temp.cs('CS5')], array[pg_temp.cs('CS5')]));
select diag(string_agg(line, E'\n')) from plan where q = 'list';
select ok((select bool_and(line !~ 'loops=2[0-9]{4}') from plan where q = 'list'),
  'EXPLAIN danh sách: tập em học ở cơ sở tính một lần, không gọi lặp theo từng em');

-- ================= (3) Gọi hàm thật: thời gian in ra log, có ngưỡng =================
select is((app.list_students('{"search":"em gia nam"}'::jsonb, 'code_asc', 50, 0) ->> 'total')::int, 1550,
  'list_students: Trưởng cơ sở CS5 thấy 1.550 em hồ sơ CS5');
select is((app.list_students('{"search":"em gia bon"}'::jsonb, 'code_asc', 50, 0) ->> 'total')::int, 300,
  'list_students: Trưởng cơ sở CS5 thấy đúng 300 em hồ sơ CS4 học ở CS5, không thấy 19.700 em CS4 khác');
insert into tm values
  ('list_students', pg_temp.ms($$select app.list_students('{}'::jsonb, 'code_asc', 50, 0)$$)),
  ('list_students(tìm)', pg_temp.ms($$select app.list_students('{"search":"em gia bon"}'::jsonb, 'code_asc', 50, 0)$$)),
  ('list_students(lọc CS5)', pg_temp.ms(format('select app.list_students(%L::jsonb, %L, 50, 0)',
     jsonb_build_object('branch_id', pg_temp.cs('CS5')), 'code_asc'))),
  ('student_group_counts', pg_temp.ms($$select app.student_group_counts('{}'::jsonb, array['status'])$$)),
  ('đọc thẳng app.student', pg_temp.ms($$select count(*) from app.student$$));
select diag('Thời gian gọi (ms, Trưởng cơ sở CS5; 21.550 em giả, 300 em hồ sơ CS4 học ở CS5): '
  || string_agg(fn || ' ' || ms, ' · ' order by fn)) from tm;
-- Ngưỡng rộng (máy CI chậm hơn máy thật); vượt là dấu hiệu quét cả bảng hoặc gọi hàm từng dòng quá đắt.
select ok((select max(ms) from tm) < 2000, 'Ngưỡng: mỗi câu đọc danh sách học sinh ở trên dưới 2 giây trên CI');

select * from finish();
rollback;
