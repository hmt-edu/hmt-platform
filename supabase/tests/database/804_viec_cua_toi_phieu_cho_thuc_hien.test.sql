begin;
-- Migration 804 (KHO #25): «Việc của tôi» có phiếu nghiệp vụ đã duyệt chờ Thực hiện. Luật: R-CS-02 (ai được Thực hiện), của tôi = người tạo phiếu. Dữ liệu giả.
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
create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('cskh1'), ('cskh1b'), ('bm1'), ('sales1'), ('cskh5');
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@c804.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@c804.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('cskh1', 'CS1'), ('cskh1b', 'CS1'), ('bm1', 'CS1'), ('sales1', 'CS1'), ('cskh5', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('cskh1', 'CSKH'), ('cskh1b', 'CSKH'), ('bm1', 'BRANCH_MANAGER'), ('sales1', 'SALES'), ('cskh5', 'CSKH')) as v (key, role) on v.key = u.key;

-- k1: đã duyệt, cskh1 tạo. k2: còn chờ duyệt. k3: đã thực hiện. ks: đã duyệt, Tư vấn tạo (không có quyền Thực hiện). k5: đã duyệt ở CS5.
create temp table id (key text primary key, id uuid not null default gen_random_uuid(), ticket uuid not null default gen_random_uuid());
insert into id (key) values ('k1'), ('k2'), ('k3'), ('ks'), ('k5');
grant select on u, id to authenticated;

set local session_replication_role = replica;
create temp table v (k text, cs text, st text, own text);
insert into v values ('k1', 'CS1', 'DA_DUYET', 'cskh1'), ('k2', 'CS1', 'CHO_DUYET', 'cskh1'), ('k3', 'CS1', 'DA_THUC_HIEN', 'cskh1'),
                     ('ks', 'CS1', 'DA_DUYET', 'sales1'), ('k5', 'CS5', 'DA_DUYET', 'cskh5');
insert into app.parent (id, code, full_name, phone, branch_id)
select gen_random_uuid(), 'PHC804', 'Phụ huynh giả 804', '0900804001', b.id from app.branch b where b.code = 'CS1';
insert into app.ticket (id, code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, status_code, parent_id, response_due_at, resolve_due_at)
select id.ticket, 'TKC804' || v.k, 'DN', b.id, 'Đề nghị giả ' || v.k, 'Giả', 'X', 'X', 'THUONG', 'DANG_XU_LY', (select p.id from app.parent p where p.code = 'PHC804'),
       now() + interval '2 days', now() + interval '2 days'
  from v join id on id.key = v.k join app.branch b on b.code = v.cs;
insert into app.ticket_task (id, code, ticket_id, branch_id, task_type, status_code, reason, levels, approved_at, created_by)
select id.id, 'PNVC804' || v.k, id.ticket, b.id, 'CAP_NHAT_HO_SO', v.st, 'Giả', array['QUAN_LY_CO_SO'], now(), u.id
  from v join id on id.key = v.k join app.branch b on b.code = v.cs join u on u.key = v.own;
set local session_replication_role = origin;

create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.viec(p_filters jsonb default '{}') returns text language sql stable as $$
  select coalesce(string_agg(id.key, ' ' order by id.key), '')
    from jsonb_array_elements(app.list_my_work(p_filters, 100) -> 'cards') c
   cross join lateral jsonb_array_elements(c -> 'items') x
    join id on id.id = (x ->> 'entity_id')::uuid
   where x ->> 'signal' = 'TASK_EXECUTE' $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;

select pg_temp.claims(pg_temp.uid('cskh1'));
select is(pg_temp.viec(), 'k1 ks', 'Người tạo thấy phiếu của mình, kèm phiếu người tạo không có quyền; bỏ phiếu chờ duyệt và đã thực hiện');

select pg_temp.claims(pg_temp.uid('cskh1b'));
select is(pg_temp.viec(), 'ks', 'Chặn: không thấy phiếu người khác tạo và tự thực hiện được; phiếu Tư vấn tạo thì về người có quyền');

select pg_temp.claims(pg_temp.uid('bm1'));
select is(pg_temp.viec('{"mine": false}'), 'k1 ks', 'Cả đội: Trưởng cơ sở thấy phiếu chờ thực hiện của cơ sở mình, không thấy CS5');

select pg_temp.claims(pg_temp.uid('sales1'));
select is(pg_temp.viec(), '', 'Chặn: không có quyền Thực hiện phiếu thì không thấy, kể cả phiếu mình tạo');
select is(pg_temp.err('select app.work_tasks_to_execute(false, null)'), '42501', 'Chặn: không gọi thẳng hàm con');

-- Câu chuông: chuyển phiếu k2 (CSKH tạo) và phiếu Tư vấn tạo sang Đã duyệt để trigger chạy.
reset role;
set local session_replication_role = replica;
update app.ticket_task set status_code = 'CHO_DUYET' where id = (select id from id where key = 'ks');
set local session_replication_role = origin;
-- Trưởng cơ sở duyệt (mig 1106: chuông không báo chính người thao tác, nên người duyệt khác người tạo).
select pg_temp.claims(pg_temp.uid('bm1'));
update app.ticket_task set status_code = 'DA_DUYET' where id in (select id from id where key in ('k2', 'ks'));
create function pg_temp.chuong(p_key text) returns text language sql stable as $$
  select n.title from app.notification n join id on id.id = n.entity_id where id.key = p_key and n.kind = 'PHIEU_DA_DUYET' $$;
select is(pg_temp.chuong('k2'), 'Phiếu PNVC804k2 đã được duyệt, chờ bạn Thực hiện', 'Người tạo có quyền: chuông ghi chờ bạn Thực hiện');
select ok(pg_temp.chuong('ks') like 'Phiếu PNVC804ks đã được duyệt, đã chuyển tới % để Thực hiện' and pg_temp.chuong('ks') not like '%chờ bạn%',
  'Người tạo không có quyền: chuông ghi đã chuyển tới vai trò có quyền, không ghi chờ bạn');

select * from finish();
rollback;
