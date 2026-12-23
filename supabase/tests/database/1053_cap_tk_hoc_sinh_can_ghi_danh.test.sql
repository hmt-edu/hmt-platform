-- Migration 1053 (KH 12): chỉ cấp tài khoản app cho học sinh có ghi danh đang hiệu lực (Chờ xếp lớp, Đã xếp lớp, Đang học). Dữ liệu giả.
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
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m1053.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m1053.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Một phụ huynh, năm em: chưa ghi danh (Tiềm năng), Chờ xếp lớp, Đang học, Bảo lưu, Dừng.
insert into app.parent (code, full_name, phone, branch_id)
values ('PH1053', 'Phụ huynh Mười Năm Ba', '0910530001', (select id from app.branch where code = 'CS1'));
insert into app.student (code, parent_id, full_name, birth_year, branch_id)
select c.code, (select id from app.parent where code = 'PH1053'), c.name, 2012, (select id from app.branch where code = 'CS1')
  from (values ('HS105301', 'Em Một'), ('HS105302', 'Em Hai'), ('HS105303', 'Em Ba'), ('HS105304', 'Em Bốn'), ('HS105305', 'Em Năm')) as c (code, name);
insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, status_code)
select 'GD' || s.code, s.id, s.parent_id, s.branch_id, 'TOAN', v.st
  from app.student s join (values ('HS105302', 'CHO_XEP_LOP'), ('HS105303', 'DANG_HOC'), ('HS105304', 'BAO_LUU'), ('HS105305', 'DUNG')) as v (code, st)
    on v.code = s.code;

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(pg_temp.err($$select app.admin_check_student_account('HS105301')$$), 'HMT_CHUA_CO_GHI_DANH',
          'Luật cấp tài khoản cần ghi danh: em chưa có ghi danh bị chặn');
select is(app.admin_check_student_account('HS105302') ->> 'display_name', 'Em Hai',
          'Luật cấp tài khoản cần ghi danh: em Chờ xếp lớp được cấp');
select is(app.admin_check_student_account('HS105303') ->> 'display_name', 'Em Ba',
          'Luật cấp tài khoản cần ghi danh: em Đang học được cấp');
select is(pg_temp.err($$select app.admin_check_student_account('HS105304')$$), 'HMT_CHUA_CO_GHI_DANH',
          'Luật cấp tài khoản cần ghi danh: em chỉ có ghi danh Bảo lưu bị chặn');
select is(pg_temp.err($$select app.admin_check_student_account('HS105305')$$), 'HMT_CHUA_CO_GHI_DANH',
          'Luật cấp tài khoản cần ghi danh: em chỉ có ghi danh Dừng bị chặn');
reset role;

select * from finish();
rollback;
