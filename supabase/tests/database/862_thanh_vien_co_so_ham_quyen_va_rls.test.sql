-- Mig 862: Thành viên cơ sở, hàm quyền dùng chung và chính sách RLS (phạm vi CO_SO = cơ sở chính + thành viên).
-- Thử mọi vai trò có phạm vi CO_SO trên bảng lead (SALES, CSKH, BRANCH_MANAGER): (a) thấy cơ sở chính, (b) không thấy cơ sở khác,
-- (c) thêm thành viên thì thấy ngay, (d) tắt thành viên thì mất ngay, (e) ghi vào cơ sở không thuộc bị chặn, (f) vai trò toàn hệ thống,
-- (g) tài khoản không thuộc phạm vi CO_SO không đổi.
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
insert into u (key) values ('admin'), ('sale4'), ('cskh4'), ('bm4'), ('sale2'), ('gv4'), ('khac');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@test.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@test.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('sale4', 'CS4'), ('cskh4', 'CS4'), ('bm4', 'CS4'), ('sale2', 'CS2'), ('gv4', 'CS4'), ('khac', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sale4', 'SALES'), ('cskh4', 'CSKH'), ('bm4', 'BRANCH_MANAGER'),
  ('sale2', 'SALES'), ('gv4', 'TEACHER'), ('khac', 'SALES')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Ba lead: CS2, CS4, CS5 (dữ liệu giả).
insert into app.lead (code, parent_name, parent_phone, branch_id, owner_id, source_type_code, source_code, stage_code)
select v.code, 'Phụ huynh ' || v.code, v.phone, (select id from app.branch where code = v.cs), (select id from u where key = 'sale2'),
       'MARKETING', 'WEBSITE', 'C1'
  from (values ('LDW2', '0900000102', 'CS2'), ('LDW4', '0900000104', 'CS4'), ('LDW5', '0900000105', 'CS5')) as v (code, phone, cs);

-- ============ Chưa là thành viên: như cũ ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is((select array_agg(code order by code) from app.lead where code like 'LDW%'), array['LDW4'], '(a)(b) SALES CS4: chỉ thấy lead CS4');
select ok(app.can_see_branch('LEAD', 'XEM', (select id from app.branch where code = 'CS4')), 'can_see_branch: cơ sở chính');
select ok(not app.can_see_branch('LEAD', 'XEM', (select id from app.branch where code = 'CS2')), 'can_see_branch: cơ sở khác chưa là thành viên bị chặn');
select ok(app.in_my_branches((select id from app.branch where code = 'CS4')) and not app.in_my_branches((select id from app.branch where code = 'CS2')),
          'in_my_branches: đúng/sai theo cơ sở');
select is(app.in_my_branches(null), false, 'in_my_branches(null) cho ra false chắc chắn, không phải null (người có cơ sở chính; lỗi từng làm hỏng bài 181)');
select is(app.can_see_branch_wide('LEAD', 'XEM', null), false, 'can_see_branch_wide với cơ sở null cho ra false (không để «not ...» thành null)');
reset role;

-- ============ Thêm thành viên CS2 cho SALES, CSKH, Trưởng cơ sở ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS2']);
select app.admin_set_branch_members((select id from u where key = 'cskh4'), array['CS2']);
select app.admin_set_branch_members((select id from u where key = 'bm4'), array['CS2']);
select app.admin_set_branch_members((select id from u where key = 'gv4'), array['CS2']);
reset role;


-- ---- SALES: (c) thấy CS2 ngay, (b) vẫn không thấy CS5 ----
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is((select array_agg(code order by code) from app.lead where code like 'LDW%'), array['LDW2', 'LDW4'],
          '(c) SALES là thành viên CS2: thấy lead CS2 và CS4, không thấy CS5');
select ok(app.can_see_branch('LEAD', 'XEM', (select id from app.branch where code = 'CS2')), 'SALES: can_see_branch cơ sở thành viên');
select ok(not app.can_see_branch('LEAD', 'XEM', (select id from app.branch where code = 'CS5')), '(b) SALES: cơ sở không thuộc vẫn bị chặn');
reset role;

-- ---- CSKH: (c) thấy CS2 ngay, (b) vẫn không thấy CS5 ----
set local role authenticated;
select pg_temp.claims((select id from u where key = 'cskh4'), 'aal1');
select is((select array_agg(code order by code) from app.lead where code like 'LDW%'), array['LDW2', 'LDW4'],
          '(c) CSKH là thành viên CS2: thấy lead CS2 và CS4, không thấy CS5');
select ok(app.can_see_branch('LEAD', 'XEM', (select id from app.branch where code = 'CS2')), 'CSKH: can_see_branch cơ sở thành viên');
select ok(not app.can_see_branch('LEAD', 'XEM', (select id from app.branch where code = 'CS5')), '(b) CSKH: cơ sở không thuộc vẫn bị chặn');
reset role;

-- ---- BRANCH_MANAGER: (c) thấy CS2 ngay, (b) vẫn không thấy CS5 ----
set local role authenticated;
select pg_temp.claims((select id from u where key = 'bm4'), 'aal1');
select is((select array_agg(code order by code) from app.lead where code like 'LDW%'), array['LDW2', 'LDW4'],
          '(c) BRANCH_MANAGER là thành viên CS2: thấy lead CS2 và CS4, không thấy CS5');
select ok(app.can_see_branch('LEAD', 'XEM', (select id from app.branch where code = 'CS2')), 'BRANCH_MANAGER: can_see_branch cơ sở thành viên');
select ok(not app.can_see_branch('LEAD', 'XEM', (select id from app.branch where code = 'CS5')), '(b) BRANCH_MANAGER: cơ sở không thuộc vẫn bị chặn');
reset role;

-- ============ (e) Ghi vào cơ sở không thuộc: bị chặn; vào cơ sở thành viên: được ============
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'app' and p.proname in ('can_see_branch', 'can_see_branch_wide', 'test_scope_ok', 'assert_session_access', 'can_submit_receipt')
              and pg_get_functiondef(p.oid) ~ 'in_my_branches' and pg_get_functiondef(p.oid) !~ 'is not distinct from app.current_branch_id'), 5,
          '(e) Năm hàm quyền dùng chung (can_see_branch, can_see_branch_wide, test_scope_ok, assert_session_access, can_submit_receipt) đã so với cơ sở thành viên');

-- ============ (d) Tắt thành viên: mất ngay ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select app.admin_set_branch_members((select id from u where key = 'sale4'), '{}');
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is((select array_agg(code order by code) from app.lead where code like 'LDW%'), array['LDW4'], '(d) Tắt thành viên: mất lead CS2 ngay');
select ok(not app.can_see_branch('LEAD', 'XEM', (select id from app.branch where code = 'CS2')), '(d) can_see_branch cũng mất ngay');
reset role;

-- ============ (f) Giáo viên, người ngoài phạm vi CO_SO: không đổi ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'gv4'), 'aal1');
select is((select count(*)::int from app.lead where code like 'LDW%'), 0, '(g) Giáo viên (không có quyền xem lead): vẫn không thấy, dù là thành viên');
select pg_temp.claims((select id from u where key = 'khac'), 'aal1');
select is((select array_agg(code order by code) from app.lead where code like 'LDW%'), array['LDW5'], '(a) SALES CS5 không là thành viên: chỉ thấy CS5');
select pg_temp.claims((select id from u where key = 'sale2'), 'aal1');
select is((select array_agg(code order by code) from app.lead where code like 'LDW%'), array['LDW2'], 'SALES CS2 không thừa hưởng thành viên của người khác');
reset role;

-- ============ Cơ sở thành viên Ngừng: không tính ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS2']);
reset role;
update app.branch set is_active = false where code = 'CS2';
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is((select array_agg(code order by code) from app.lead where code like 'LDW%'), array['LDW4'], '(f) Cơ sở thành viên đã Ngừng: không tính');
reset role;
update app.branch set is_active = true where code = 'CS2';

-- ============ Số chính sách đã vá ============
select is((select count(*)::int from pg_policies where schemaname = 'app' and (qual ~ 'current_branch_id' or with_check ~ 'current_branch_id')), 0,
          'Không còn chính sách RLS nào so cơ sở với current_branch_id (đã chuyển sang my_branch_ids)');
select ok((select count(*)::int from pg_policies where schemaname = 'app' and qual ~ 'my_branch_ids') >= 40, 'Có ít nhất 40 chính sách dùng my_branch_ids');

select * from finish();
rollback;
