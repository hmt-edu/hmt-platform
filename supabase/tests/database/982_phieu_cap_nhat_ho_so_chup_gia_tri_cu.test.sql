-- Mig 982 (Soi UX CSKH dòng 17): phiếu Cập nhật hồ sơ chụp giá trị cũ lúc tạo. Dữ liệu giả. Dựng dữ liệu chép từ bài 226.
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh5'), ('cskh1'), ('gv5'), ('gv5b'), ('qlcs5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@as.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@as.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key = 'cskh1' then 'CS1' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case when key = 'admin' then 'ADMIN' when key like 'cskh%' then 'CSKH' when key like 'gv%' then 'TEACHER' else 'BRANCH_MANAGER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHAS501', 'Phụ huynh giả ticket', '0900002001', (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HSAS501', (select id from app.parent where code = 'PHAS501'), 'Học sinh giả ticket', 2013, (select id from app.branch where code = 'CS5'))$$);
grant execute on all functions in schema pg_temp to public;

create function pg_temp.mk(p_type text, p_cat text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('ticket_type', p_type, 'branch_id', (select id from app.branch where code = 'CS5'), 'title', 'Tiêu đề giả', 'description', 'Mô tả giả',
    'channel_code', 'GOI_DIEN', 'category_code', p_cat, 'parent_id', (select id from app.parent where code = 'PHAS501')) || p_extra $$;
grant execute on function pg_temp.mk(text, text, jsonb) to public;

select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code in ('CS5', 'CS1')
  on conflict (module_code, branch_id) do update set enabled = true$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
create temp table t1 (j jsonb);
grant all on t1 to public;
insert into t1 select app.create_ticket(pg_temp.mk('KN', 'KN_02_02'));

-- Ticket DN_04_01 (Cập nhật thông tin HS, PH) có học sinh; CSKH tạo.
create temp table pt1 (j jsonb);
grant all on pt1 to public;
insert into pt1 select app.create_ticket(pg_temp.mk('DN', 'DN_04_01', jsonb_build_object('student_id', (select id from app.student where code = 'HSAS501'))));
create function pg_temp.tid() returns uuid language sql as $$ select (j ->> 'id')::uuid from pt1 $$;
grant execute on function pg_temp.tid() to public;
create temp table k1 (j jsonb);
grant all on k1 to public;
create function pg_temp.kid() returns uuid language sql as $$ select (j ->> 'id')::uuid from k1 $$;
grant execute on function pg_temp.kid() to public;

-- Hồ sơ trước khi tạo phiếu.
select pg_temp.sudo($$update app.student set school = 'Trường Cũ Giả', goal = 'Mục tiêu cũ giả' where code = 'HSAS501'$$);
select pg_temp.sudo($$update app.parent set address = 'Địa chỉ cũ giả' where code = 'PHAS501'$$);

-- ================= Học sinh =================
insert into k1 select app.create_ticket_task(pg_temp.tid(), 'CAP_NHAT_HO_SO', 'Phụ huynh báo đổi trường', '{"entity":"STUDENT","changes":{"school":"Trường Mới Giả"}}'::jsonb);
select is((select payload -> 'before' from app.ticket_task where id = pg_temp.kid()), '{"school":"Trường Cũ Giả"}'::jsonb,
          '982: tạo phiếu Cập nhật hồ sơ học sinh thì chụp giá trị hiện tại của đúng trường sẽ đổi');
select ok(not ((select payload -> 'before' from app.ticket_task where id = pg_temp.kid()) ? 'goal'),
          '982: không chụp trường phiếu không đổi (không lộ thêm hồ sơ)');
select is((app.get_ticket_task(pg_temp.kid()) -> 'task' -> 'payload' -> 'before' ->> 'school'), 'Trường Cũ Giả',
          '982: chi tiết phiếu trả giá trị cũ cho người duyệt');
select is((select payload -> 'changes' ->> 'school' from app.ticket_task where id = pg_temp.kid()), 'Trường Mới Giả',
          '982: giữ nguyên giá trị mới trong phiếu');

-- ================= Phụ huynh =================
create temp table pt2 (j jsonb);
grant all on pt2 to public;
insert into pt2 select app.create_ticket(pg_temp.mk('DN', 'DN_04_01', jsonb_build_object('student_id', (select id from app.student where code = 'HSAS501'))));
create temp table k2 (j jsonb);
grant all on k2 to public;
insert into k2 select app.create_ticket_task((select (j ->> 'id')::uuid from pt2), 'CAP_NHAT_HO_SO', 'Phụ huynh đổi địa chỉ', '{"entity":"PARENT","changes":{"address":"Địa chỉ mới giả"}}'::jsonb);
select is((select payload -> 'before' from app.ticket_task where id = (select (j ->> 'id')::uuid from k2)), '{"address":"Địa chỉ cũ giả"}'::jsonb,
          '982: phiếu Cập nhật hồ sơ phụ huynh chụp địa chỉ cũ');

-- ================= Chặn =================
reset role;
select ok(not has_function_privilege('authenticated', 'app.ticket_task_snapshot_profile()', 'execute'),
          '982 chặn: người dùng không gọi thẳng hàm chụp hồ sơ');
-- Sửa hồ sơ sau khi tạo phiếu không đổi bản chụp (chụp lúc tạo).
select pg_temp.sudo($$update app.student set school = 'Trường Khác Giả' where code = 'HSAS501'$$);
select is((select payload -> 'before' ->> 'school' from app.ticket_task where id = pg_temp.kid()), 'Trường Cũ Giả',
          '982: bản chụp giữ giá trị lúc tạo phiếu, không theo hồ sơ sửa sau');

select * from finish();
rollback;
