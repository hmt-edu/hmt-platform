-- Mig 1118 (Soi UX Tuyển sinh dòng 48b, Chat 20:42 25/12): việc chờ duyệt quá N giờ (work_approval_now_hours) vào nhóm Làm ngay. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select plan(7);

create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1'), ('bm1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t48b.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select id, 'Giả ' || key, key || '@t48b.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('sales1', 'SALES'), ('bm1', 'BRANCH_MANAGER')) v (key, role) on v.key = u.key;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
grant execute on function pg_temp.uid(text), pg_temp.cs(text) to public;

create temp table id (key text primary key, id uuid not null default gen_random_uuid());
insert into id (key) values ('en'), ('moi'), ('cu');
grant select on id to authenticated;
create function pg_temp.i(p_key text) returns uuid language sql stable as $$ select id from id where key = p_key $$;
grant execute on function pg_temp.i(text) to public;

-- Tham số khai báo đúng.
select is((select value || '/' || min_value || '/' || max_value || '/' || allow_branch_override::text from app.setting_def where key = 'work_approval_now_hours'),
          '24/1/168/true', 'Tham số work_approval_now_hours: mặc định 24 giờ, từ 1 đến 168, ghi đè theo cơ sở');

-- Hai yêu cầu buổi chờ duyệt ở CS1 (dựng thẳng, tắt trigger): một gửi 5 giờ trước, một gửi 30 giờ trước.
set local session_replication_role = replica;
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions, status_code)
values (pg_temp.i('en'), 'LOP48B', pg_temp.cs('CS1'), '2627', 'TOAN', 'K09', 'CB', 'A', current_date, 10, 'DA_DUYET');
insert into app.session_request (id, code, branch_id, kind, class_id, session_date, start_time, end_time, status_code, created_by, submitted_at)
values (pg_temp.i('moi'), 'YC48BMOI', pg_temp.cs('CS1'), 'CUNG_CO', pg_temp.i('en'), current_date + 3, '18:00', '19:30', 'CHO_DUYET',
        pg_temp.uid('sales1'), now() - interval '5 hours'),
       (pg_temp.i('cu'), 'YC48BCU', pg_temp.cs('CS1'), 'CUNG_CO', pg_temp.i('en'), current_date + 3, '18:00', '19:30', 'CHO_DUYET',
        pg_temp.uid('sales1'), now() - interval '30 hours');
set local session_replication_role = origin;

create function pg_temp.urg(p_key text) returns text language sql as $$
  select x ->> 'urgency'
    from jsonb_array_elements(app.list_my_work('{}', 100) -> 'cards') c, jsonb_array_elements(c -> 'items') x
   where (x ->> 'entity_id')::uuid = pg_temp.i(p_key)
$$;
grant execute on function pg_temp.urg(text) to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'));
select is(pg_temp.urg('cu'), 'NOW', 'Luật 48b: việc chờ duyệt đã chờ 30 giờ (quá 24) vào nhóm Làm ngay');
select is(pg_temp.urg('moi'), 'TODAY', 'Chặn 48b: việc chờ duyệt mới chờ 5 giờ (chưa quá 24) vẫn ở nhóm Hôm nay');
select ok((select (app.list_my_work('{}', 100) -> 'counts' ->> 'now')::int >= 1), 'Số đếm Làm ngay tính cả việc chờ duyệt quá giờ');
select is((select c ->> 'urgency' from jsonb_array_elements(app.list_my_work('{}', 100) -> 'cards') c where c ->> 'group_key' = 'APPROVAL'),
          'NOW', 'Thẻ «Việc chờ duyệt» gom chung lên nhóm Làm ngay khi có một việc quá giờ');

-- Cơ sở CS1 ghi đè 48 giờ: việc chờ 30 giờ chưa quá nên về Hôm nay.
reset role;
insert into app.setting_branch (setting_key, branch_id, value) values ('work_approval_now_hours', pg_temp.cs('CS1'), '48');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'));
select is(pg_temp.urg('cu'), 'TODAY', 'Luật 48b theo cơ sở: CS1 ghi đè 48 giờ thì việc chờ 30 giờ vẫn ở Hôm nay');
select is(pg_temp.urg('moi'), 'TODAY', 'Luật 48b theo cơ sở: việc chờ 5 giờ vẫn ở Hôm nay');

select * from finish();
rollback;
