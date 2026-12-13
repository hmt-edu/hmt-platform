-- Mig 865: Thành viên cơ sở, nhóm Đào tạo, Báo cáo và «người thuộc cơ sở» (người duyệt, người nhận việc).
-- (a) cơ sở chính, (b) cơ sở khác chặn, (c) thêm thành viên thấy ngay, (d) tắt thì mất ngay, (e) người thuộc cơ sở gồm thành viên, (g) vai trò khác không đổi.
begin;
update app.setting_def set value = 'true' where key = 'mfa_required_enabled';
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm4'), ('sale4'), ('bm2'), ('khac');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@test.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@test.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm4', 'CS4'), ('sale4', 'CS4'), ('bm2', 'CS2'), ('khac', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm4', 'BRANCH_MANAGER'), ('sale4', 'SALES'), ('bm2', 'BRANCH_MANAGER'), ('khac', 'BRANCH_MANAGER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
select 'LPW' || v.cs, b.id, '2627', 'TOAN', 'K09', 'CB', 'A', current_date, 10
  from (values ('CS2'), ('CS4'), ('CS5')) as v (cs) join app.branch b on b.code = v.cs;

create function pg_temp.class_codes() returns text[] language sql as $$
  select array_agg(r ->> 'code' order by r ->> 'code') from jsonb_array_elements(app.list_classes('{}', 'code_asc', 100) -> 'rows') r where r ->> 'code' like 'LPW%'
$$;
grant execute on all functions in schema pg_temp to public;

-- ============ Chưa là thành viên ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'bm4'), 'aal1');
select is(pg_temp.class_codes(), array['LPWCS4'], '(a)(b) list_classes: Trưởng cơ sở CS4 chưa là thành viên chỉ thấy lớp CS4');
reset role;
select is(app.user_can_at_branch((select id from u where key = 'sale4'), 'TICKET', 'XEM', (select id from app.branch where code = 'CS2')), false, '(b) user_can_at_branch: chưa là thành viên CS2 thì không');
select is(app.user_in_branch((select id from u where key = 'bm4'), (select id from app.branch where code = 'CS2')), false, '(b) user_in_branch: chưa là thành viên');

set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select app.admin_set_branch_members((select id from u where key = 'bm4'), array['CS2']);
select app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS2']);
reset role;

-- ============ (c)(e) Thành viên CS2 ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'bm4'), 'aal1');
select is(pg_temp.class_codes(), array['LPWCS2', 'LPWCS4'], '(c) list_classes: thành viên CS2 thấy lớp CS2 và CS4, không thấy CS5');
select is(pg_temp.err($$select app.report_overview(current_date - 30, current_date, (select id from app.branch where code = 'CS2'))$$), null, '(c) report_overview: chọn CS2 (thành viên) được');
select is(pg_temp.err($$select app.report_overview(current_date - 30, current_date, (select id from app.branch where code = 'CS5'))$$), 'HMT_KHONG_CO_QUYEN', '(b) report_overview: chọn CS5 bị chặn');
select is(pg_temp.err($$select app.report_overview(current_date - 30, current_date)$$), null, '(c) report_overview: không chọn cơ sở thì xem mọi cơ sở của mình');
select ok((select count(*) from app.list_ticket_assignees((select id from app.branch where code = 'CS2')) s where s.id = (select id from u where key = 'sale4')) = 1,
          '(e) list_ticket_assignees CS2: có thành viên sale4 (cơ sở chính CS4)');
reset role;
select is(app.user_can_at_branch((select id from u where key = 'bm4'), 'TICKET', 'XEM', (select id from app.branch where code = 'CS2')),
          app.user_can_at_branch((select id from u where key = 'bm4'), 'TICKET', 'XEM', (select id from app.branch where code = 'CS4')),
          '(e) user_can_at_branch: ở CS2 như ở cơ sở chính (đủ quyền duyệt của Trưởng cơ sở)');
select is(app.user_can_at_branch((select id from u where key = 'bm4'), 'TICKET', 'XEM', (select id from app.branch where code = 'CS5')), false, '(b) user_can_at_branch: CS5 không');
select ok(app.ticket_task_next_approver((select id from app.branch where code = 'CS2'), 'QUAN_LY_CO_SO') like '%Giả bm4%', '(e) ticket_task_next_approver: Trưởng cơ sở thành viên CS2 nằm trong người duyệt dự kiến');
select ok(app.ticket_task_next_approver((select id from app.branch where code = 'CS5'), 'QUAN_LY_CO_SO') not like '%Giả bm4%', '(b) ticket_task_next_approver: không là người duyệt ở CS5');

-- Biểu mẫu Tạo/Sửa lớp: phòng và nhóm lớp theo cơ sở phải còn (lỗi cũ: so mã phòng với người dùng nên mảng rỗng).
insert into app.room (branch_id, code, name) select id, 'PW865', 'Phòng thử 865' from app.branch where code = 'CS2';
insert into app.class_group (branch_id, grade_code) select id, 'K09' from app.branch where code = 'CS2';
set local role authenticated;
select pg_temp.claims((select id from u where key = 'bm4'), 'aal1');
select is(jsonb_array_length(app.list_class_form_options((select id from app.branch where code = 'CS2')) -> 'rooms') >= 1, true, '(c) list_class_form_options CS2: có phòng của CS2');
select is(jsonb_array_length(app.list_class_form_options((select id from app.branch where code = 'CS2')) -> 'groups') >= 1, true, '(c) list_class_form_options CS2: có nhóm lớp của CS2');
reset role;

-- ============ (d) Tắt thành viên ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select app.admin_set_branch_members((select id from u where key = 'bm4'), '{}');
select pg_temp.claims((select id from u where key = 'bm4'), 'aal1');
select is(pg_temp.class_codes(), array['LPWCS4'], '(d) Tắt thành viên: list_classes mất lớp CS2 ngay');
select is(pg_temp.err($$select app.report_overview(current_date - 30, current_date, (select id from app.branch where code = 'CS2'))$$), 'HMT_KHONG_CO_QUYEN', '(d) report_overview: mất quyền ngay');
reset role;
select ok(app.ticket_task_next_approver((select id from app.branch where code = 'CS2'), 'QUAN_LY_CO_SO') not like '%Giả bm4%', '(d) Tắt thành viên: không còn là người duyệt dự kiến ở CS2');

-- ============ (g) Người khác không đổi ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'khac'), 'aal1');
select is(pg_temp.class_codes(), array['LPWCS5'], '(g) Trưởng cơ sở CS5: chỉ thấy lớp CS5');
select pg_temp.claims((select id from u where key = 'bm2'), 'aal1');
select is(pg_temp.class_codes(), array['LPWCS2'], '(g) Trưởng cơ sở CS2: chỉ thấy lớp CS2');
reset role;

select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'app' and p.proname in ('list_classes', 'list_students', 'enrollment_list', 'session_list', 'list_my_work', 'report_overview', 'report_teaching_hours',
                                                       'teaching_hours_view', 'user_can_at_branch', 'ticket_task_next_approver', 'user_can_execute_ticket_task', 'change_session_staff')
              and p.prosrc ~ 'in_my_branches|v_my_branches|v_branches|user_in_branch'), 12, 'Các hàm đào tạo, báo cáo, người duyệt đã dùng cơ sở thành viên');

select * from finish();
rollback;
