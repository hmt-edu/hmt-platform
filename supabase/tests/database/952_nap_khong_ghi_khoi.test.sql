-- Mig 952 (Q-124): nạp học sinh không bắt buộc, không lưu cột khoi; khối trong file khác khối tính từ năm sinh thì cảnh báo. Dữ liệu giả.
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.imp(p_kind text, p_rows jsonb) returns jsonb language sql as
  $$ select app.import_records(p_kind, p_rows, true, 'nap952.csv') $$;
create function pg_temp.hs(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.warn(p_res jsonb, p_row integer) returns text language sql as
  $$ select coalesce(string_agg(w, ' | '), '') from jsonb_array_elements(p_res -> 'rows') r, jsonb_array_elements_text(r -> 'warnings') w
      where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap952.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap952.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
create function pg_temp.g(p_year integer) returns integer language sql stable security definer as $$
  select app.student_grade(p_year, (select id from app.branch where code = 'CS5'))::integer $$;
grant execute on function pg_temp.g(integer) to public;
create temp table kq (k text primary key, j jsonb);
grant all on kq to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into kq select 'PH', pg_temp.imp('PHU_HUYNH', '[{"row":2,"ma_cu":"PH952-1","ho_ten":"Phụ huynh giả 952","sdt":"0900952001","co_so":"CS5"}]'::jsonb);
insert into kq select 'HS', pg_temp.imp('HOC_SINH', jsonb_build_array(
  jsonb_build_object('row', 2, 'ma_cu', 'HS952-1', 'ho_ten', 'Em Giả Không Khối', 'ngay_sinh', '2014', 'sdt_ph', '0900952001', 'co_so', 'CS5'),
  jsonb_build_object('row', 3, 'ma_cu', 'HS952-2', 'ho_ten', 'Em Giả Khớp Khối', 'ngay_sinh', '2013', 'sdt_ph', '0900952001', 'co_so', 'CS5',
                     'khoi', pg_temp.g(2013)::text),
  jsonb_build_object('row', 4, 'ma_cu', 'HS952-3', 'ho_ten', 'Em Giả Lệch Khối', 'ngay_sinh', '2012', 'sdt_ph', '0900952001', 'co_so', 'CS5',
                     'khoi', (pg_temp.g(2012) - 1)::text),
  jsonb_build_object('row', 5, 'ma_cu', 'HS952-4', 'ho_ten', 'Em Giả Khối Sai', 'ngay_sinh', '2012', 'sdt_ph', '0900952001', 'co_so', 'CS5',
                     'khoi', '13')));
reset role;

select is((select pg_temp.hs(j, 2, 'status') from kq where k = 'HS'), 'HOP_LE', 'Đúng: không có cột khoi vẫn nạp (khối tính từ năm sinh)');
select is((select pg_temp.hs(j, 3, 'status') from kq where k = 'HS'), 'HOP_LE', 'Đúng: khối khớp năm sinh nạp được');
select ok((select pg_temp.warn(j, 3) not like '%khác khối tính%' from kq where k = 'HS'), 'Khối khớp: không cảnh báo');
select is((select pg_temp.hs(j, 4, 'status') from kq where k = 'HS'), 'HOP_LE', 'Khối lệch năm sinh: vẫn nạp');
select ok((select pg_temp.warn(j, 4) like '%khác khối tính từ năm sinh%' from kq where k = 'HS'), 'Khối lệch năm sinh: cảnh báo dòng');
select is((select pg_temp.hs(j, 5, 'status') from kq where k = 'HS'), 'LOI', 'Chặn: khối ngoài 1..12 vẫn là lỗi dòng');
select is((select count(*)::int from app.student where legacy_ref like 'HS952-%' and grade is not null), 0, 'Không lưu cột khối cũ');
select is((select count(*)::int from app.student where legacy_ref like 'HS952-%'), 3, 'Ba dòng hợp lệ đã nạp');

select * from finish();
rollback;
