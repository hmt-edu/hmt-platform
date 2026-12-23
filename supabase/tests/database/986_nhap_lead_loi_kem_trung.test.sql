-- Mig 986: dòng nhập lô vừa lỗi vừa trùng SĐT thì báo cả hai (kiểm staging 22/12, #1658).
begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.res(p_result jsonb, p_row integer) returns jsonb language sql immutable as
  'select r from jsonb_array_elements($1 -> ''rows'') r where (r ->> ''row'')::integer = $2';
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t986.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select id, 'Giả ' || key, key || '@t986.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'SALES' from u;

set local role authenticated;
select pg_temp.claims((select id from u where key = 'sales1'));
-- Lead có sẵn mang SĐT 0900009860.
select app.create_lead(jsonb_build_object('parent_name', 'Chị Có Sẵn 986', 'parent_phone', '0900009860', 'student_name', 'Em Toán',
                       'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));
create temp table prev as select app.import_leads(jsonb_build_array(
  -- Dòng 2: thiếu nguồn và trùng SĐT.
  jsonb_build_object('row', 2, 'parent_name', 'Chị Hai', 'parent_phone', '0900009860'),
  -- Dòng 3: thiếu nguồn, SĐT mới.
  jsonb_build_object('row', 3, 'parent_name', 'Chị Ba', 'parent_phone', '0900009863'),
  -- Dòng 4: đủ nguồn, chỉ trùng SĐT.
  jsonb_build_object('row', 4, 'parent_name', 'Chị Bốn', 'parent_phone', '0900009860', 'source_type_code', 'MARKETING',
                     'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM')
), false, '{}'::jsonb) as p;

select is((select pg_temp.res(p, 2) ->> 'status' from prev), 'LOI', 'Dòng vừa lỗi vừa trùng: trạng thái vẫn Lỗi');
select ok((select pg_temp.res(p, 2) ->> 'message' from prev) like '%Cũng trùng SĐT với LD%', 'Dòng vừa lỗi vừa trùng: câu báo nêu cả trùng SĐT kèm mã');
select is((select (pg_temp.res(p, 2) ->> 'duplicate')::boolean from prev), true, 'Dòng vừa lỗi vừa trùng: cờ duplicate bật');
select is((select (pg_temp.res(p, 3) ->> 'duplicate')::boolean from prev), false, 'Dòng chỉ lỗi: không báo trùng');
select ok((select pg_temp.res(p, 3) ->> 'message' from prev) not like '%trùng%', 'Dòng chỉ lỗi: câu báo không nhắc trùng');
select is((select pg_temp.res(p, 4) ->> 'status' from prev), 'TRUNG', 'Dòng chỉ trùng: vẫn là Trùng SĐT như cũ');

select * from finish();
rollback;
