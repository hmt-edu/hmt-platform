-- Mig 1048 (Soi UX TS dòng 56): nhập Lead từ file, năm sinh không đủ 4 số phải báo rõ ở Xem trước, kể cả dòng trùng SĐT.
-- Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.res(p_result jsonb, p_row integer) returns jsonb language sql immutable as
  $$ select r from jsonb_array_elements(p_result -> 'rows') r where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@ns1048.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select id, 'Giả ' || key, key || '@ns1048.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'SALES' from u;

set local role authenticated;
select pg_temp.claims((select id from u where key = 'sales1'), 'aal1');
-- Lead có sẵn để dòng trong file trùng SĐT.
select app.create_lead(jsonb_build_object('parent_name', 'Chị Có Sẵn', 'parent_phone', '0900005601', 'student_name', 'Em Có Sẵn',
  'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));

create temp table pv as select app.import_leads(jsonb_build_array(
  jsonb_build_object('row', 2, 'parent_name', 'Chị Hai', 'parent_phone', '0900005602', 'student_name', 'Em Hai', 'student_birth_year', '13'),
  jsonb_build_object('row', 3, 'parent_name', 'Chị Ba', 'parent_phone', '0900005601', 'student_name', 'Em Ba', 'student_birth_year', '13'),
  jsonb_build_object('row', 4, 'parent_name', 'Chị Bốn', 'parent_phone', '0900005604', 'student_name', 'Em Bốn', 'student_birth_year', '2012'),
  jsonb_build_object('row', 5, 'parent_name', 'Chị Năm', 'parent_phone', '0900005605', 'student_name', 'Em Năm', 'student_birth_year', '1850')),
  false, jsonb_build_object('source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM')) as p;

select is(pg_temp.res((select p from pv), 2) ->> 'status', 'LOI', 'Năm sinh «13»: dòng Lỗi ở Xem trước');
select is(pg_temp.res((select p from pv), 2) ->> 'message', 'Năm sinh ghi đủ 4 số, ví dụ 2012.', 'Năm sinh «13»: câu tiếng Việt rõ ràng');
select is(pg_temp.res((select p from pv), 3) ->> 'status', 'LOI', 'Năm sinh «13» mà trùng SĐT: vẫn là dòng Lỗi (không chỉ báo trùng)');
select ok(pg_temp.res((select p from pv), 3) ->> 'message' like 'Năm sinh ghi đủ 4 số, ví dụ 2012. Cũng trùng SĐT với %',
          'Năm sinh «13» mà trùng SĐT: báo cả năm sinh lẫn trùng');
select is(pg_temp.res((select p from pv), 4) ->> 'status', 'HOP_LE', 'Năm sinh «2012»: hợp lệ');
select is(pg_temp.res((select p from pv), 5) ->> 'message', 'Năm sinh ghi đủ 4 số, ví dụ 2012.', 'Năm sinh «1850» (dưới mốc của bảng): báo cùng câu');
select is((select count(*)::int from app.lead where parent_phone in ('0900005602', '0900005604')), 0, 'Xem trước không ghi lead nào');

select * from finish();
rollback;
