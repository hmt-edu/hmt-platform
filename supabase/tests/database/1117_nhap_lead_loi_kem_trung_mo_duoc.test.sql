-- Mig 1117 (Soi UX TS dòng 56): nhập Lead từ file, dòng vừa lỗi vừa trùng SĐT trả id, loại, mã hồ sơ trùng để mở được,
-- cùng luật với dòng chỉ trùng (mig 1002): ngoài phạm vi không lộ (E67), trùng dòng trước trong file không trả id. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select plan(11);

create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.res(p_result jsonb, p_row integer) returns jsonb language sql immutable as
  $$ select r from jsonb_array_elements(p_result -> 'rows') r where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1117.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select id, 'Giả ' || key, key || '@t1117.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'SALES' from u;

-- Lead ở CS5 (ngoài phạm vi của sale CS1) mang SĐT 0900011705. Dựng thẳng (tắt trigger) chỉ để thử nhánh E67.
set local session_replication_role = replica;
insert into app.lead (id, code, parent_name, parent_phone, branch_id, owner_id, source_type_code, source_code)
values (gen_random_uuid(), 'LDT1117', 'Chị CS5 giả', '0900011705', (select id from app.branch where code = 'CS5'), gen_random_uuid(), 'MARKETING', 'WEBSITE');
set local session_replication_role = origin;

set local role authenticated;
select pg_temp.claims((select id from u where key = 'sales1'));
-- Lead có sẵn trong phạm vi để dòng lỗi trùng SĐT.
select app.create_lead(jsonb_build_object('parent_name', 'Chị Có Sẵn 1117', 'parent_phone', '0900011701', 'student_name', 'Em Có Sẵn',
  'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));

create temp table pv as select app.import_leads(jsonb_build_array(
  -- Dòng 2: năm sinh sai, trùng lead xem được.
  jsonb_build_object('row', 2, 'parent_name', 'Chị Hai', 'parent_phone', '0900011701', 'student_name', 'Em Hai', 'student_birth_year', '13'),
  -- Dòng 3: năm sinh sai, trùng lead ngoài phạm vi.
  jsonb_build_object('row', 3, 'parent_name', 'Chị Ba', 'parent_phone', '0900011705', 'student_name', 'Em Ba', 'student_birth_year', '13'),
  -- Dòng 4 hợp lệ tạo lead mới; dòng 5 năm sinh sai, trùng chính dòng 4.
  jsonb_build_object('row', 4, 'parent_name', 'Chị Bốn', 'parent_phone', '0900011704', 'student_name', 'Em Bốn', 'student_birth_year', '2012'),
  jsonb_build_object('row', 5, 'parent_name', 'Chị Năm', 'parent_phone', '0900011704', 'student_name', 'Em Năm', 'student_birth_year', '13'),
  -- Dòng 6: năm sinh sai, không trùng ai.
  jsonb_build_object('row', 6, 'parent_name', 'Chị Sáu', 'parent_phone', '0900011706', 'student_name', 'Em Sáu', 'student_birth_year', '13')),
  false, jsonb_build_object('source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM')) as p;
grant select on pv to authenticated;

select is(pg_temp.res((select p from pv), 2) ->> 'status', 'LOI', 'Dòng lỗi trùng SĐT: vẫn là dòng Lỗi');
select is(pg_temp.res((select p from pv), 2) ->> 'dup_id',
          (select id::text from app.lead where parent_phone = '0900011701' and parent_name = 'Chị Có Sẵn 1117'),
          'Dòng lỗi trùng hồ sơ xem được: trả id lead trùng để mở');
select is(pg_temp.res((select p from pv), 2) ->> 'dup_kind', 'LEAD', 'Dòng lỗi trùng hồ sơ xem được: trả loại hồ sơ LEAD');
select is(pg_temp.res((select p from pv), 2) ->> 'dup_code',
          (select code from app.lead where parent_phone = '0900011701' and parent_name = 'Chị Có Sẵn 1117'),
          'Dòng lỗi trùng hồ sơ xem được: trả mã hồ sơ trùng');
select ok(pg_temp.res((select p from pv), 2) ->> 'message' like 'Năm sinh ghi đủ 4 số, ví dụ 2012. Cũng trùng SĐT với LD%',
          'Dòng lỗi trùng SĐT: câu báo giữ nguyên như mig 986');
select is(pg_temp.res((select p from pv), 3) ->> 'dup_id', null, 'Chặn: dòng lỗi trùng hồ sơ ngoài phạm vi không lộ id (E67)');
select is(pg_temp.res((select p from pv), 3) ->> 'dup_kind', null, 'Chặn: dòng lỗi trùng hồ sơ ngoài phạm vi không lộ loại hồ sơ');
select is(pg_temp.res((select p from pv), 3) ->> 'dup_code', null, 'Chặn: dòng lỗi trùng hồ sơ ngoài phạm vi không lộ mã');
select is(pg_temp.res((select p from pv), 5) ->> 'dup_id', null,
          'Chặn: dòng lỗi trùng lead vừa tạo từ dòng trước trong file không trả id (xem trước lead đó bị hoàn tác)');
select ok(pg_temp.res((select p from pv), 5) ->> 'dup_code' is not null, 'Dòng lỗi trùng dòng trước trong file: mã vẫn hiện');
select is(pg_temp.res((select p from pv), 6) ->> 'dup_id', null, 'Dòng lỗi không trùng ai: không có id hồ sơ trùng');

select * from finish();
rollback;
