-- Migration 1057: app.enrollment_list trả 'class_info' (môn, khối, phân loại, trình độ của lớp đang xếp) để tab Học tập ở hồ sơ học sinh
-- hiện tên lớp như danh sách Lớp (Soi UX LOP-01 dòng 16). Dữ liệu giả, mã lớp giả LOP10571.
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
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m1057.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m1057.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Một em, hai ghi danh: một đang xếp lớp LOP10571 (Toán, K09, Cơ bản, trình độ A), một chưa có lớp.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH10571', 'Phụ huynh Mười Năm Bảy', '0910570001', (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HS10571', p.id, 'Em Mười Năm Bảy', 2011, p.branch_id from app.parent p where p.code = 'PH10571'$$);
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions, status_code)
  select 'LOP10571', id, '2627', 'TOAN', 'K09', 'CB', 'A', current_date - 30, 40, 'DA_DUYET' from app.branch where code = 'CS5'$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, status_code, subject_code)
  select v.code, s.id, s.parent_id, s.branch_id, v.st, 'TOAN' from app.student s, (values ('GD10571', 'DANG_HOC'), ('GD10572', 'CHO_XEP_LOP')) as v (code, st)
   where s.code = 'HS10571'$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  select e.id, c.id, c.branch_id, current_date - 30 from app.enrollment e, app.class c where e.code = 'GD10571' and c.code = 'LOP10571'$$);
create temp table res (j jsonb);
grant all on res to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into res select app.enrollment_list(jsonb_build_object('student_id', (select id from app.student where code = 'HS10571')), 'code_asc', 50, 0);
reset role;

select is((select r -> 'class_info' ->> 'grade_code' from res, jsonb_array_elements(j -> 'rows') r where r ->> 'code' = 'GD10571'), 'K09',
          'Tab Học tập: ghi danh đang xếp lớp trả khối của lớp');
select is((select r -> 'class_info' ->> 'subject_name' from res, jsonb_array_elements(j -> 'rows') r where r ->> 'code' = 'GD10571'),
          (select name from app.catalog_item where catalog_code = 'SUBJECT' and code = 'TOAN'),
          'Tab Học tập: trả tên môn của lớp trong danh mục');
select is((select r -> 'class_info' ->> 'class_type_name' from res, jsonb_array_elements(j -> 'rows') r where r ->> 'code' = 'GD10571'),
          (select name from app.catalog_item where catalog_code = 'CLASS_TYPE' and code = 'CB'),
          'Tab Học tập: trả phân loại của lớp trong danh mục');
select is((select r -> 'class_info' ->> 'level_name' from res, jsonb_array_elements(j -> 'rows') r where r ->> 'code' = 'GD10571'),
          (select name from app.catalog_item where catalog_code = 'LEVEL' and code = 'A'),
          'Tab Học tập: trả trình độ của lớp trong danh mục');
select ok((select r -> 'class_info' = 'null'::jsonb or not (r ? 'class_info') from res, jsonb_array_elements(j -> 'rows') r where r ->> 'code' = 'GD10572'),
          'Tab Học tập: ghi danh chưa có lớp thì không có thông tin lớp');
-- Mig 1029 vẫn giữ: thân hàm còn past_class.
select ok(pg_get_functiondef('app.enrollment_list(jsonb, text, integer, integer)'::regprocedure) like '%past_class%',
          'Tab Học tập: vẫn giữ lớp đã học (mig 1029)');

select * from finish();
rollback;
