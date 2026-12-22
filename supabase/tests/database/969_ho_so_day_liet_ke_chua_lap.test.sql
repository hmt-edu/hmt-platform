-- Mig 969 (QT-L1): danh sách hồ sơ dạy liệt kê cả tài khoản giáo viên, trợ giảng chưa lập hồ sơ («Chưa lập»). Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gvA'), ('gvB'), ('taC'), ('gvKhoa'), ('sale');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', lower(key) || '@qt969.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, is_locked)
select u.id, 'Giả969 ' || u.key, lower(u.key) || '@qt969.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false, u.key = 'gvKhoa' from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('gvA', 'TEACHER'), ('gvB', 'TEACHER'), ('taC', 'TA'), ('gvKhoa', 'TEACHER'), ('sale', 'SALES')) v (key, role) on v.key = u.key;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.save_teaching_profile(jsonb_build_object('user_id', pg_temp.uid('gvA'), 'subject_codes', jsonb_build_array('TOAN')));

create temp table r as
  select x from jsonb_array_elements(app.list_teaching_profiles('{"search": "Giả969"}', 'name_asc', 50) -> 'rows') x;
select is((select string_agg((x ->> 'name') || ':' || (x ->> 'has_profile'), ',' order by x ->> 'name') from r),
          'Giả969 gvA:true,Giả969 gvB:false,Giả969 taC:false', 'Danh sách có hồ sơ và dòng «Chưa lập» của giáo viên, trợ giảng chưa có hồ sơ');
select is((select x ->> 'kind' from r where x ->> 'name' = 'Giả969 taC'), 'TG', 'Dòng «Chưa lập» của trợ giảng là loại TG');
select ok((select x ->> 'id' from r where x ->> 'name' = 'Giả969 gvB') is null, 'Dòng «Chưa lập» không có id hồ sơ');
select ok(not exists (select from r where x ->> 'name' in ('Giả969 gvKhoa', 'Giả969 sale', 'Giả969 admin')),
          'Chặn: tài khoản đã khoá, người không có vai Giáo viên, Trợ giảng không hiện');
select is((app.list_teaching_profiles('{"search": "Giả969", "missing": true}') ->> 'total')::int, 2, 'Lọc «Chưa lập»: chỉ hai tài khoản chưa có hồ sơ');
select is((app.list_teaching_profiles('{"search": "Giả969", "subject": "TOAN"}') ->> 'total')::int, 1, 'Lọc theo môn: không kèm dòng «Chưa lập»');
select is((app.list_teaching_profiles('{"search": "Giả969", "active": true}') ->> 'total')::int, 1, 'Lọc Tình trạng: không kèm dòng «Chưa lập»');
select is((app.list_teaching_profiles('{"search": "Giả969", "kind": "TG"}') ->> 'total')::int, 1, 'Lọc Loại áp cho dòng «Chưa lập»');
select is((app.list_teaching_profiles('{"search": "Giả969"}', 'name_asc', 1, 1) -> 'rows' -> 0 ->> 'name'), 'Giả969 gvB', 'Phân trang chung cho cả hai loại dòng');

select * from finish();
rollback;
