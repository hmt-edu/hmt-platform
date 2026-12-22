-- Migration 953 (Soi UX CSKH 22/12): huỷ ticket thì phiếu nghiệp vụ chưa thực hiện huỷ theo; phiếu đã huỷ không duyệt, thực hiện được. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@ht953.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@ht953.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key = 'cskh1' then 'CS1' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case when key = 'admin' then 'ADMIN' when key like 'cskh%' then 'CSKH' when key like 'gv%' then 'TEACHER' else 'BRANCH_MANAGER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHAS953', 'Phụ huynh giả ticket', '0900953001', (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HSAS953', (select id from app.parent where code = 'PHAS953'), 'Học sinh giả ticket', 2013, (select id from app.branch where code = 'CS5'))$$);
grant execute on all functions in schema pg_temp to public;

create function pg_temp.mk(p_type text, p_cat text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('ticket_type', p_type, 'branch_id', (select id from app.branch where code = 'CS5'), 'title', 'Tiêu đề giả', 'description', 'Mô tả giả',
    'channel_code', 'GOI_DIEN', 'category_code', p_cat, 'parent_id', (select id from app.parent where code = 'PHAS953')) || p_extra $$;
grant execute on function pg_temp.mk(text, text, jsonb) to public;

select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code in ('CS5', 'CS1')
  on conflict (module_code, branch_id) do update set enabled = true$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
create temp table t1 (j jsonb);
grant all on t1 to public;
insert into t1 select app.create_ticket(pg_temp.mk('KN', 'KN_02_02'));
create temp table pt1 (j jsonb);
grant all on pt1 to public;
insert into pt1 select app.create_ticket(pg_temp.mk('DN', 'DN_04_01', jsonb_build_object('student_id', (select id from app.student where code = 'HSAS953'))));
create function pg_temp.tid() returns uuid language sql as $$ select (j ->> 'id')::uuid from pt1 $$;
create temp table k1 (j jsonb);
grant all on k1 to public;
create function pg_temp.kid() returns uuid language sql as $$ select (j ->> 'id')::uuid from k1 $$;
grant execute on all functions in schema pg_temp to public;
insert into k1 select app.create_ticket_task(pg_temp.tid(), 'CAP_NHAT_HO_SO', 'Phụ huynh báo đổi trường', '{"entity":"STUDENT","changes":{"school":"Trường Thử 953"}}'::jsonb);
select app.submit_ticket_task(pg_temp.kid());
select is((select status_code from app.ticket_task where id = pg_temp.kid()), 'CHO_DUYET', 'Nền: phiếu đang Chờ duyệt');

-- ===== Huỷ ticket bị chặn thì phiếu giữ nguyên =====
select is(pg_temp.err($$select app.change_ticket_status(pg_temp.tid(), 'DA_HUY')$$), 'HMT_TICKET_THIEU_LY_DO', 'Chặn: huỷ ticket không lý do');
select is((select status_code from app.ticket_task where id = pg_temp.kid()), 'CHO_DUYET', 'Huỷ ticket bị chặn: phiếu vẫn Chờ duyệt');

-- ===== Luật: huỷ ticket thì phiếu chưa thực hiện huỷ theo =====
select is(pg_temp.err($$select app.change_ticket_status(pg_temp.tid(), 'DA_HUY', 'Khách rút đề nghị')$$), null, 'Đúng: CSKH huỷ ticket có lý do');
select is((select status_code from app.ticket_task where id = pg_temp.kid()), 'DA_HUY', 'Phiếu Chờ duyệt chuyển Đã huỷ theo ticket');
select is((select cancel_reason from app.ticket_task where id = pg_temp.kid()), 'Huỷ theo ticket: Khách rút đề nghị', 'Lý do phiếu nêu huỷ theo ticket');
reset role;
select is((select count(*)::int from app.ticket_task_event where task_id = pg_temp.kid() and event_type = 'HUY' and from_status = 'CHO_DUYET'), 1,
          'Nhật ký phiếu ghi lần huỷ theo ticket');
select is((select school from app.student where code = 'HSAS953'), null, 'Hồ sơ không bị sửa');
set local role authenticated;

-- ===== Phiếu đã huỷ theo ticket thì không duyệt, không thực hiện =====
select pg_temp.claims(pg_temp.uid('qlcs5'), 'aal1');
select is(pg_temp.err($$select app.approve_ticket_task(pg_temp.kid())$$), 'HMT_PHIEU_TRANG_THAI_SAI', 'Chặn: duyệt phiếu đã huỷ theo ticket');
select is(pg_temp.err($$select app.execute_ticket_task(pg_temp.kid())$$), 'HMT_PHIEU_TRANG_THAI_SAI', 'Chặn: thực hiện phiếu đã huỷ theo ticket');
reset role;

-- Luật quyền: hàm huỷ theo ticket chỉ dùng nội bộ.
select ok(not has_function_privilege('authenticated', 'app.cancel_ticket_open_tasks(uuid, text)', 'execute'), 'Chặn: người dùng không gọi thẳng hàm huỷ phiếu theo ticket');

select * from finish();
rollback;
