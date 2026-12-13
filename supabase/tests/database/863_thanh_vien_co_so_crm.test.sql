-- Mig 863: Thành viên cơ sở, nhóm CRM. Danh sách lead, cơ hội, danh sách người giao việc, kiểm tra người phụ trách, gộp trùng.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale4'), ('sale2'), ('bm4'), ('khac');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@test.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@test.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('sale4', 'CS4'), ('sale2', 'CS2'), ('bm4', 'CS4'), ('khac', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sale4', 'SALES'), ('sale2', 'SALES'), ('bm4', 'BRANCH_MANAGER'), ('khac', 'SALES')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

insert into app.lead (code, parent_name, parent_phone, branch_id, owner_id, source_type_code, source_code, stage_code)
select v.code, 'Phụ huynh ' || v.code, v.phone, (select id from app.branch where code = v.cs), (select id from u where key = 'sale2'), 'MARKETING', 'WEBSITE', 'C1'
  from (values ('LDW2', '0900000202', 'CS2'), ('LDW4', '0900000204', 'CS4'), ('LDW5', '0900000205', 'CS5')) as v (code, phone, cs);

create function pg_temp.lead_codes() returns text[] language sql as $$
  select array_agg(r ->> 'code' order by r ->> 'code') from jsonb_array_elements(app.list_leads('{}', 'created_desc', 100) -> 'rows') r where r ->> 'code' like 'LDW%'
$$;
grant execute on all functions in schema pg_temp to public;

-- ============ Chưa là thành viên ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is(pg_temp.lead_codes(), array['LDW4'], '(a)(b) list_leads: SALES CS4 chưa là thành viên chỉ thấy lead CS4');
reset role;

-- Admin thêm CS2 cho sale4 và bm4.
set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS2']);
select app.admin_set_branch_members((select id from u where key = 'bm4'), array['CS2']);
reset role;

set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is(pg_temp.lead_codes(), array['LDW2', 'LDW4'], '(c) list_leads: thành viên CS2 thấy lead CS2 và CS4, không thấy CS5');
select is((app.list_leads('{}', 'created_desc', 100) ->> 'total')::int >= 2, true, 'list_leads: tổng đếm tính cả cơ sở thành viên');
select is(pg_temp.err($$select app.get_lead((select id from app.lead where code = 'LDW2'))$$), null, '(c) get_lead: xem được lead CS2');
select is(pg_temp.err($$select app.get_lead((select id from app.lead where code = 'LDW5'))$$), 'HMT_KHONG_TIM_THAY', '(b) get_lead: lead CS5 vẫn bị chặn (không lộ là có tồn tại)');
reset role;

-- ============ Người thuộc cơ sở gồm thành viên ============
select is(pg_temp.err($$select app.assert_staff_in_branch((select id from u where key = 'sale4'), (select id from app.branch where code = 'CS2'))$$), null,
          '(e) assert_staff_in_branch: thành viên CS2 làm người phụ trách ở CS2 được');
select is(pg_temp.err($$select app.assert_staff_in_branch((select id from u where key = 'sale4'), (select id from app.branch where code = 'CS5'))$$), 'HMT_NGUOI_PHU_TRACH_SAI',
          '(e) assert_staff_in_branch: không thuộc CS5 thì từ chối');
select is(pg_temp.err($$select app.assert_staff_in_branch((select id from u where key = 'sale4'), (select id from app.branch where code = 'CS4'))$$), null, 'assert_staff_in_branch: cơ sở chính vẫn được');

set local role authenticated;
select pg_temp.claims((select id from u where key = 'bm4'), 'aal1');
select ok((select count(*) from app.list_assignable_staff('LEAD', (select id from app.branch where code = 'CS2')) s where s.id = (select id from u where key = 'sale4')) = 1,
          '(e) list_assignable_staff CS2: có thành viên sale4 (cơ sở chính CS4)');
select ok((select count(*) from app.list_assignable_staff('LEAD', (select id from app.branch where code = 'CS2')) s where s.id = (select id from u where key = 'sale2')) = 1,
          'list_assignable_staff CS2: có người cơ sở chính CS2');
select is(pg_temp.err($$select * from app.list_assignable_staff('LEAD', (select id from app.branch where code = 'CS5'))$$), 'HMT_KHONG_CO_QUYEN',
          '(b) list_assignable_staff: cơ sở không thuộc bị chặn');
reset role;

-- ============ (d) Tắt thành viên ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select app.admin_set_branch_members((select id from u where key = 'sale4'), '{}');
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is(pg_temp.lead_codes(), array['LDW4'], '(d) Tắt thành viên: list_leads mất lead CS2 ngay');
select is(pg_temp.err($$select app.get_lead((select id from app.lead where code = 'LDW2'))$$), 'HMT_KHONG_TIM_THAY', '(d) get_lead mất quyền ngay');
reset role;
select is(pg_temp.err($$select app.assert_staff_in_branch((select id from u where key = 'sale4'), (select id from app.branch where code = 'CS2'))$$), 'HMT_NGUOI_PHU_TRACH_SAI',
          '(d) Tắt thành viên: không còn là người phụ trách hợp lệ ở CS2');

-- ============ (g) Người khác không đổi ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'khac'), 'aal1');
select is(pg_temp.lead_codes(), array['LDW5'], '(g) SALES CS5: chỉ thấy lead CS5');
select pg_temp.claims((select id from u where key = 'sale2'), 'aal1');
select is(pg_temp.lead_codes(), array['LDW2'], '(g) SALES CS2: chỉ thấy lead CS2');
reset role;

-- ============ Số hàm đã vá ============
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'app' and p.proname in ('list_leads', 'lead_board', 'list_opportunities', 'opportunity_board', 'list_appointments', 'export_leads',
                                                       'list_assignable_staff', 'list_test_graders', 'merge_candidates', 'merge_common', 'assert_staff_in_branch', 'get_opportunity')
              and p.prosrc ~ 'my_branch_ids|in_my_branches|user_in_branch|v_my_branches'), 12, 'Các hàm CRM chính đã dùng cơ sở thành viên');

select * from finish();
rollback;
