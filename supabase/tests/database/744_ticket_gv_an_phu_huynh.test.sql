-- C-30-13 (migration 744): người chỉ là giáo viên không thấy họ tên phụ huynh, mức nâng cấp khiếu nại (R-GV-13, R-GV-25); cột app.ticket được cấp đủ. Dữ liệu và bước dựng như bài 740.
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
insert into u (key) values ('admin'), ('cskh5'), ('cskh1'), ('gv5'), ('gv5b'), ('qlcs5'), ('gvcs5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@as.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@as.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key = 'cskh1' then 'CS1' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case when key = 'admin' then 'ADMIN' when key like 'cskh%' then 'CSKH' when key like 'gv%' then 'TEACHER' else 'BRANCH_MANAGER' end from u;
-- gvcs5: giáo viên kiêm CSKH (giữ vai nhân viên khác nên không bị ẩn).
insert into app.user_role (user_id, role_code) select id, 'CSKH' from u where key = 'gvcs5';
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
create temp table t (k text primary key, id uuid);
grant all on t to public;
-- Ticket giáo viên gv5 tự tạo; CSKH ghi chú nội bộ và đổi trạng thái có kèm chữ.
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
insert into t select 'gv', (app.create_ticket(jsonb_build_object('ticket_type', 'GV', 'title', 'Giả', 'description', 'Giả', 'channel_code', 'GIAO_VIEN_BAO', 'category_code', 'GV_01_10')) ->> 'id')::uuid;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select app.add_ticket_note((select id from t where k = 'gv'), 'NOI_BO_GIA: ghi chú nội bộ giả');
select app.add_ticket_note((select id from t where k = 'gv'), 'Trao đổi giả với giáo viên', 'GIAO_VIEN');
select app.assign_ticket((select id from t where k = 'gv'), 'CSKH', pg_temp.uid('cskh5'));
select pg_temp.err($$select app.change_ticket_status((select id from t where k = 'gv'), 'DANG_XU_LY', 'NOI_BO_GIA: chữ trên dòng đổi trạng thái')$$) as doi_trang_thai;
-- Khiếu nại có ô xử lý, giao cho gv5 (nếu hàm giao cho phép).
insert into t select 'kn', (app.create_ticket(pg_temp.mk('KN', 'KN_02_02')) ->> 'id')::uuid;
select app.update_ticket_complaint((select id from t where k = 'kn'), jsonb_build_object('customer_wish', 'Đổi giáo viên', 'root_cause', 'NOI_BO_GIA nguyên nhân', 'compensation_note', 'NOI_BO_GIA đền bù', 'accused_user_id', pg_temp.uid('gv5')));
select app.assign_ticket((select id from t where k = 'kn'), 'CSKH', pg_temp.uid('gv5'));
select pg_temp.sudo($$update app.ticket set satisfaction = 4 where id = (select id from t where k = 'kn')$$);

-- Phiếu xử lý giả trên ticket gv5 tạo (chèn thẳng, như Tester TS-30-06): lý do, dữ liệu phiếu, dòng lịch sử có chữ.
select pg_temp.sudo($$insert into app.ticket_task (code, ticket_id, branch_id, task_type, reason, payload, levels)
  select 'PXGIA740', t.id, (select id from app.branch where code = 'CS5'), (select r.task_type from app.ticket_task_rule r order by r.task_type limit 1),
         'NOI_BO_GIA lý do phiếu', '{"ghi_chu": "NOI_BO_GIA dữ liệu phiếu"}'::jsonb, array['QUAN_LY_CO_SO'] from t where k = 'gv'$$);
select pg_temp.sudo($$insert into app.ticket_task_event (task_id, branch_id, event_type, note)
  select id, branch_id, 'TAO', 'NOI_BO_GIA chữ lịch sử phiếu' from app.ticket_task where code = 'PXGIA740'$$);
select pg_temp.sudo($$insert into t select 'task', id from app.ticket_task where code = 'PXGIA740'$$);
create function pg_temp.task_id() returns uuid language sql stable as $$ select id from t where k = 'task' $$;
create function pg_temp.ev(p_k text) returns jsonb language sql as $$ select app.get_ticket((select id from t where k = p_k)) -> 'events' $$;
create function pg_temp.tk(p_k text) returns jsonb language sql as $$ select app.get_ticket((select id from t where k = p_k)) -> 'ticket' $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select app.escalate_ticket((select id from t where k = 'kn'), 'Phụ huynh chưa hài lòng (giả)');
create function pg_temp.kn_row() returns jsonb language sql as $$
  select x from jsonb_array_elements(app.list_tickets('{}'::jsonb, null, 0) -> 'rows') x where (x ->> 'id')::uuid = (select id from t where k = 'kn') $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Nhân viên thấy đủ =================
select is(pg_temp.kn_row() ->> 'sender_name', 'Phụ huynh giả ticket', 'Nhân viên: dòng ticket có họ tên phụ huynh');
select is(pg_temp.kn_row() ->> 'escalation_level', 'QUAN_LY_CO_SO', 'Nhân viên: thấy mức nâng cấp');
select isnt(pg_temp.kn_row() ->> 'escalated_at', null, 'Nhân viên: thấy lúc nâng cấp');
select is(pg_temp.tk('kn') ->> 'sender_name', 'Phụ huynh giả ticket', 'Nhân viên qua get_ticket: họ tên phụ huynh');

-- ================= Người chỉ là giáo viên =================
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is(pg_temp.kn_row() ->> 'sender_name', null, 'Giáo viên: danh sách ticket không có họ tên phụ huynh (R-GV-13)');
select is(array[pg_temp.kn_row() ->> 'escalation_level', pg_temp.kn_row() ->> 'escalated_at'], array[null, null]::text[],
          'Giáo viên: không thấy mức nâng cấp, lúc nâng cấp (R-GV-25)');
select is(array[pg_temp.tk('kn') ->> 'sender_name', pg_temp.tk('kn') ->> 'escalation_level'], array[null, null]::text[],
          'Giáo viên qua get_ticket: không họ tên phụ huynh, không mức nâng cấp');
select is((select x ->> 'sender_name' from jsonb_array_elements(app.list_tickets('{}'::jsonb, null, 0) -> 'rows') x where (x ->> 'id')::uuid = (select id from t where k = 'gv')),
          'Giả gv5', 'Giáo viên: ticket mình gửi vẫn hiện tên người gửi');
select pg_temp.claims(pg_temp.uid('gvcs5'), 'aal1');
select is(pg_temp.kn_row() ->> 'sender_name', 'Phụ huynh giả ticket', 'Giáo viên kiêm CSKH giữ vai nhân viên: thấy họ tên phụ huynh');

-- ================= Quyền cột (Ra soát RS-30-05 THẤP c) =================
-- Đọc danh mục pg_attribute (information_schema chỉ liệt kê cột người đang đăng nhập được đọc).
select is((select array_agg(a.attname::text order by a.attname) from pg_attribute a
            where a.attrelid = 'app.ticket'::regclass and a.attnum > 0 and not a.attisdropped
              and not has_column_privilege('authenticated', 'app.ticket', a.attname, 'select')),
          -- Migration 765: thêm solution_plan (phương án nội bộ, đọc qua app.ticket_solution_plan) vào danh sách cố ý không cấp quyền.
          array['accused_user_id', 'compensation_note', 'customer_wish', 'root_cause', 'satisfaction', 'solution_plan'],
          'Mọi cột app.ticket trừ 5 ô xử lý khiếu nại và phương án nội bộ đều cấp quyền đọc (thêm cột mới phải cấp quyền và thêm vào ticket_rows_redacted)');
select is((select count(*)::int from pg_attribute a where a.attrelid = 'app.ticket'::regclass and a.attnum > 0 and not a.attisdropped),
          (select count(*)::int from jsonb_object_keys(to_jsonb((select r from app.ticket_rows_redacted() r limit 1)))),
          'ticket_rows_redacted trả đủ mọi cột app.ticket');

select * from finish();
rollback;
