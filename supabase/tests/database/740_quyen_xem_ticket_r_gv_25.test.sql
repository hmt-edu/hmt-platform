-- C-30-10 (migration 740): quyền xem ticket theo R-GV-25: ghi chú nội bộ và trao đổi với giáo viên; ô xử lý khiếu nại chỉ nhân viên đọc. Dữ liệu giả.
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

-- ================= Dữ liệu cũ, loại ghi chú =================
select is((select array_agg(visibility order by seq) from app.ticket_event where ticket_id = (select id from t where k = 'gv') and event_type = 'GHI_CHU'),
          array['NOI_BO', 'GIAO_VIEN'], 'Ghi chú mặc định nội bộ; chọn được Trao đổi với giáo viên');
select is((select count(*)::int from app.ticket_event where visibility <> 'NOI_BO' and ticket_id <> (select id from t where k = 'gv')), 0,
          'Dòng nhật ký có trước coi là nội bộ');
select is(pg_temp.err($$select app.add_ticket_note((select id from t where k = 'gv'), 'x', 'KHAC')$$), 'HMT_THIEU_THONG_TIN', 'Chặn: loại ghi chú không có');

-- ================= Người chỉ là giáo viên =================
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is(app.ticket_viewer_is_teacher_only(), true, 'Người chỉ giữ vai Giáo viên là người xem hẹp');
select is((select count(*)::int from app.ticket_event e where e.ticket_id = (select id from t where k = 'gv') and e.note like 'NOI_BO_GIA%'), 0,
          'Giáo viên đọc thẳng bảng nhật ký: không thấy ghi chú nội bộ, chữ trên dòng đổi trạng thái');
select is((select array_agg(e.note) from app.ticket_event e where e.ticket_id = (select id from t where k = 'gv')), array['Trao đổi giả với giáo viên'],
          'Giáo viên đọc thẳng bảng nhật ký: chỉ thấy dòng trao đổi');
select is((select count(*)::int from jsonb_array_elements(pg_temp.ev('gv')) x where x ->> 'note' like 'NOI_BO_GIA%'), 0,
          'Giáo viên qua get_ticket: không thấy ghi chú nội bộ');
select is((select string_agg(x ->> 'event_type', ',' order by (x ->> 'created_at'), x ->> 'event_type') from jsonb_array_elements(pg_temp.ev('gv')) x where x ->> 'event_type' in ('TAO', 'GHI_CHU')),
          'GHI_CHU,TAO', 'Giáo viên qua get_ticket: thấy mốc tạo và dòng trao đổi');
select is((select count(*)::int from jsonb_array_elements(pg_temp.ev('gv')) x where x ->> 'event_type' = 'GIAO'), 0, 'Giáo viên qua get_ticket: không thấy dòng giao việc');
select is((select count(*)::int from jsonb_array_elements(pg_temp.ev('gv')) x where x ->> 'event_type' = 'DOI_TRANG_THAI' and x ->> 'note' is not null), 0,
          'Giáo viên qua get_ticket: dòng đổi trạng thái không kèm chữ');
select is(pg_temp.err($$select root_cause from app.ticket where id = (select id from t where k = 'kn')$$), '42501',
          'Giáo viên được giao khiếu nại đọc thẳng bảng: không đọc được nguyên nhân gốc');
select is(pg_temp.err($$select satisfaction from app.ticket where id = (select id from t where k = 'kn')$$), '42501', 'Đọc thẳng bảng: không đọc được điểm hài lòng');
select is(array[pg_temp.tk('kn') ->> 'root_cause', pg_temp.tk('kn') ->> 'customer_wish', pg_temp.tk('kn') ->> 'compensation_note',
                pg_temp.tk('kn') ->> 'accused_user_id', pg_temp.tk('kn') ->> 'accused_name', pg_temp.tk('kn') ->> 'satisfaction'],
          array[null, null, null, null, null, null]::text[], 'Giáo viên qua get_ticket: không thấy các ô xử lý khiếu nại');
select is(pg_temp.tk('kn') ->> 'code' is not null, true, 'Giáo viên vẫn xem được ticket được giao');
select is((select count(*)::int from app.ticket_private((select id from t where k = 'kn'))), 0, 'Giáo viên gọi thẳng hàm ô khiếu nại: không có dòng');
select is((app.list_tickets('{}'::jsonb, null, 0) ->> 'total')::int, 2, 'Giáo viên vẫn liệt kê được ticket mình tạo hoặc được giao');
select is((select count(*)::int from app.ticket_task where ticket_id = (select id from t where k = 'gv')), 0,
          'Giáo viên đọc thẳng bảng phiếu xử lý: không thấy phiếu (lý do, dữ liệu phiếu)');
select is((select count(*)::int from app.ticket_task_event where task_id = pg_temp.task_id()), 0, 'Giáo viên đọc thẳng lịch sử phiếu: không thấy dòng');
select is(pg_temp.err($$select app.get_ticket_task(pg_temp.task_id())$$), 'HMT_KHONG_TIM_THAY', 'Giáo viên gọi get_ticket_task: không xem được phiếu');
select is(jsonb_array_length(app.get_ticket((select id from t where k = 'gv')) -> 'tasks'), 0, 'Giáo viên qua get_ticket: không thấy danh sách phiếu xử lý');
select is(pg_temp.err($$select app.preview_stop_task_money(pg_temp.task_id())$$), 'HMT_KHONG_CO_QUYEN', 'Giáo viên gọi xem trước tiền của phiếu: bị chặn');
select is((app.list_ticket_tasks('{}'::jsonb, null, 0) ->> 'total')::int, 0, 'Giáo viên liệt kê phiếu xử lý: không có phiếu');
select lives_ok($$select app.add_ticket_note((select id from t where k = 'gv'), 'Giáo viên trả lời', 'GIAO_VIEN')$$, 'Giáo viên ghi được trao đổi trên ticket của mình');
select is(pg_temp.err($$select app.add_ticket_note((select id from t where k = 'gv'), 'Giáo viên ghi nội bộ')$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn: giáo viên không ghi được ghi chú nội bộ');
select pg_temp.claims(pg_temp.uid('gv5b'), 'aal1');
select is(pg_temp.err($$select app.add_ticket_note((select id from t where k = 'gv'), 'x', 'GIAO_VIEN')$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn: giáo viên khác không ghi trao đổi trên ticket không phải của mình');

-- ================= Nhân viên vẫn đọc đủ =================
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select is(app.ticket_viewer_is_teacher_only(), false, 'CSKH không phải người xem hẹp');
select is((select count(*)::int from app.ticket_event e where e.ticket_id = (select id from t where k = 'gv') and e.note like 'NOI_BO_GIA%'), 2,
          'Nhân viên đọc thẳng bảng nhật ký: thấy ghi chú nội bộ và chữ đổi trạng thái');
select is((select count(*)::int from jsonb_array_elements(pg_temp.ev('gv')) x where x ->> 'note' like 'NOI_BO_GIA%'), 2, 'Nhân viên qua get_ticket: thấy ghi chú nội bộ');
select is(array[pg_temp.tk('kn') ->> 'root_cause', pg_temp.tk('kn') ->> 'compensation_note', pg_temp.tk('kn') ->> 'accused_name', pg_temp.tk('kn') ->> 'satisfaction'],
          array['NOI_BO_GIA nguyên nhân', 'NOI_BO_GIA đền bù', 'Giả gv5', '4'], 'Nhân viên qua get_ticket: thấy đủ ô xử lý khiếu nại');
select is((select reason from app.ticket_task where id = pg_temp.task_id()), 'NOI_BO_GIA lý do phiếu', 'Nhân viên đọc thẳng phiếu xử lý');
select is((select note from app.ticket_task_event where task_id = pg_temp.task_id()), 'NOI_BO_GIA chữ lịch sử phiếu', 'Nhân viên đọc lịch sử phiếu');
select is(app.get_ticket_task(pg_temp.task_id()) -> 'task' ->> 'reason', 'NOI_BO_GIA lý do phiếu', 'Nhân viên qua get_ticket_task: thấy lý do phiếu');
select is(jsonb_array_length(app.get_ticket((select id from t where k = 'gv')) -> 'tasks'), 1, 'Nhân viên qua get_ticket: thấy danh sách phiếu');
select is((select satisfaction::int from report.ticket_summary where ticket_id = (select id from t where k = 'kn')), 4, 'Báo cáo ticket: nhân viên vẫn đọc điểm hài lòng');
select is((select accused_user_id from report.ticket_summary where ticket_id = (select id from t where k = 'kn')), pg_temp.uid('gv5'), 'Báo cáo ticket: người bị khiếu nại');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is((select count(*)::int from app.ticket_private((select id from t where k = 'kn'))), 0, 'CSKH cơ sở khác không đọc được ô khiếu nại');
select pg_temp.claims(pg_temp.uid('gvcs5'), 'aal1');
select is(app.ticket_viewer_is_teacher_only(), false, 'Giáo viên kiêm CSKH giữ vai nhân viên: không bị ẩn');
select is((select count(*)::int from app.ticket_event e where e.ticket_id = (select id from t where k = 'gv') and e.note like 'NOI_BO_GIA%'), 2,
          'Giáo viên kiêm CSKH thấy ghi chú nội bộ');
select is((select count(*)::int from app.ticket_task where id = pg_temp.task_id()), 1, 'Giáo viên kiêm CSKH thấy phiếu xử lý');

select * from finish();
rollback;
