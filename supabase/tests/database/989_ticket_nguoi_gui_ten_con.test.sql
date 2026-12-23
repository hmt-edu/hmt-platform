-- Migration 989 (soi UX CSKH dòng 12): ô Người gửi của Tạo ticket hiện tên con, cơ sở để phân biệt phụ huynh trùng tên. Dữ liệu giả.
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('cskh'), ('gv');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p989.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p989.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('cskh', 'CSKH'), ('gv', 'TEACHER')) as v (key, role) on v.key = u.key;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on function pg_temp.uid(text) to public;

-- Hai phụ huynh trùng tên giả ở hai cơ sở; A có hai con (một hồ sơ con đã gộp), B một con.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values
  ('P989A', 'Phụ huynh trùng tên 989', '0900989001', (select id from app.branch where code = 'CS1')),
  ('P989B', 'Phụ huynh trùng tên 989', '0900989002', (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select v.c, p.id, v.n, 2013, p.branch_id from app.parent p join (values ('H989A1', 'P989A', 'Em An 989'), ('H989A2', 'P989A', 'Em Bình 989'),
    ('H989B1', 'P989B', 'Em Châu 989')) v (c, pc, n) on v.pc = p.code$$);
select pg_temp.sudo($$update app.student set record_status = 'DA_GOP', merged_into_id = (select id from app.student where code = 'H989A1') where code = 'H989A2'$$);

select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is((select jsonb_agg(r ->> 'code' order by r ->> 'code') from jsonb_array_elements(app.ticket_sender_options('trùng tên 989') -> 'rows') r),
  '["P989A", "P989B"]'::jsonb, 'Người gửi (989): tìm theo tên ra cả hai phụ huynh trùng tên');
select is((select r -> 'children' from jsonb_array_elements(app.ticket_sender_options('0900989001') -> 'rows') r where r ->> 'code' = 'P989A'),
  '["Em An 989"]'::jsonb, 'Người gửi (989): kèm tên con đang dùng (không kèm hồ sơ đã gộp)');
select is((select r ->> 'branch_code' from jsonb_array_elements(app.ticket_sender_options('0900989002') -> 'rows') r), 'CS5',
  'Người gửi (989): kèm cơ sở của phụ huynh');
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select is(pg_temp.err($$select app.ticket_sender_options('989')$$), 'HMT_KHONG_CO_QUYEN', 'Người gửi (989) chặn: giáo viên không có quyền xem phụ huynh');

select * from finish();
rollback;
