-- Migration 964: Group By màn Phiếu nghiệp vụ (app.ticket_task_group_counts) và lọc người tạo; danh sách vẫn như cũ sau khi tách phần lọc.
-- Luật: Group By tối đa hai cấp, trường cho phép; RLS theo cơ sở (R-CS-07). Dữ liệu giả, phần dựng chép bài 260.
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

create temp table pt1 (j jsonb);
grant all on pt1 to public;
insert into pt1 select app.create_ticket(pg_temp.mk('DN', 'DN_04_01', jsonb_build_object('student_id', (select id from app.student where code = 'HSAS501'))));
create temp table pk1 (j jsonb);
grant all on pk1 to public;
insert into pk1 select app.create_ticket_task((select (j ->> 'id')::uuid from pt1), 'CAP_NHAT_HO_SO', 'Đổi trường', '{"entity":"STUDENT","changes":{"school":"Trường X"}}'::jsonb);
-- Phiếu hai cấp (Hoàn học phí)
create temp table pt2 (j jsonb);
grant all on pt2 to public;
insert into pt2 select app.create_ticket(pg_temp.mk('DN', 'DN_02_01', jsonb_build_object('student_id', (select id from app.student where code = 'HSAS501'))));
create temp table pk2 (j jsonb);
grant all on pk2 to public;
-- D-23-30: ghi danh thật chưa có ở bộ dữ liệu này; dựng phiếu bằng cờ di chuyển dữ liệu (luật phạm vi bỏ qua), việc thử ở đây là danh sách, không phải payload.
select set_config('hmt.migration', 'on', true);
insert into pk2 select app.create_ticket_task((select (j ->> 'id')::uuid from pt2), 'HOAN_PHI', 'Chuyển nhà', '{}'::jsonb);
select app.submit_ticket_task((select (j ->> 'id')::uuid from pk2));
select set_config('hmt.migration', 'off', true);
select app.submit_ticket_task((select (j ->> 'id')::uuid from pk1));
-- Trong một giao dịch mọi dòng cùng created_at (now()), và trigger khung chung giữ created_at không đổi khi sửa: thứ tự kế là id tăng dần (hàm sắp created_at giảm, rồi id).


-- Số so tương đối (đếm nhóm = số dòng danh sách cùng bộ lọc) để không phụ thuộc phiếu của dữ liệu mẫu.
create function pg_temp.lt(p jsonb) returns int language sql as $$ select (app.list_ticket_tasks(p) ->> 'total')::int $$;
create function pg_temp.gc(p jsonb, f text[], k text) returns int language sql as $$
  select coalesce((select (g ->> 'count')::int from jsonb_array_elements(app.ticket_task_group_counts(p, f) -> 'groups') g where g ->> 'k1' = k), 0) $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Danh sách sau khi tách phần lọc =================
select ok(pg_temp.lt('{}') >= 2, '964: danh sách vẫn thấy hai phiếu vừa tạo');
select ok(pg_temp.lt('{"task_type":"HOAN_PHI"}') >= 1 and pg_temp.lt('{"task_type":"HOAN_PHI"}') < pg_temp.lt('{}'), '964: lọc loại phiếu như cũ');
select ok(pg_temp.lt(jsonb_build_object('created_by', pg_temp.uid('cskh5'))) = 2, '964: lọc người tạo (mở nhóm Người tạo) ra đúng hai phiếu vừa tạo');
select is(pg_temp.lt(jsonb_build_object('created_by', pg_temp.uid('qlcs5'))), 0, '964: lọc người tạo khác thì không có');

-- ================= Đếm nhóm =================
select is((app.ticket_task_group_counts('{}'::jsonb, array['type']) ->> 'total')::int, pg_temp.lt('{}'), '964: tổng đếm nhóm = tổng danh sách');
select is(pg_temp.gc('{}', array['type'], 'HOAN_PHI'), pg_temp.lt('{"task_type":"HOAN_PHI"}'), '964: nhóm Loại phiếu = danh sách lọc loại đó');
select is(pg_temp.gc('{}', array['status'], 'CHO_DUYET'), pg_temp.lt('{"status_code":"CHO_DUYET"}'), '964: nhóm Trạng thái = danh sách lọc trạng thái đó');
select is(pg_temp.gc('{}', array['creator'], pg_temp.uid('cskh5')::text), 2, '964: nhóm Người tạo đếm đúng');
select is((select g ->> 'l1' from jsonb_array_elements(app.ticket_task_group_counts('{}'::jsonb, array['creator']) -> 'groups') g where g ->> 'k1' = pg_temp.uid('cskh5')::text),
          'Giả cskh5', '964: nhóm Người tạo có tên hiển thị');
select ok((select bool_and(g ->> 'l2' like 'CS% %') from jsonb_array_elements(app.ticket_task_group_counts('{}'::jsonb, array['type', 'branch']) -> 'groups') g),
          '964: hai cấp Loại phiếu › Cơ sở, nhãn cơ sở có mã và tên');
select is(pg_temp.gc(jsonb_build_object('created_by', pg_temp.uid('cskh5')), array['type'], 'HOAN_PHI'), 1, '964: đếm nhóm theo đúng bộ lọc của danh sách');
select is(pg_temp.err($$select app.ticket_task_group_counts('{}'::jsonb, array['ticket_code'])$$), 'HMT_NHOM_SAI', '964 chặn: trường nhóm không cho phép');
select is(pg_temp.err($$select app.ticket_task_group_counts('{}'::jsonb, array['type', 'type'])$$), 'HMT_NHOM_SAI', '964 chặn: hai cấp trùng trường');
select is(pg_temp.err($$select app.ticket_task_group_counts('{}'::jsonb, array['type', 'status', 'branch'])$$), 'HMT_NHOM_SAI', '964 chặn: quá hai cấp');

-- ================= Cơ sở khác =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.gc('{}', array['creator'], pg_temp.uid('cskh5')::text), 0, '964 chặn: CSKH cơ sở khác không đếm được phiếu cơ sở 5 (RLS)');
select is(has_function_privilege('anon', 'app.ticket_task_group_counts(jsonb,text[])', 'execute'), false, '964 chặn: anon không gọi được hàm đếm nhóm');

select * from finish();
rollback;
