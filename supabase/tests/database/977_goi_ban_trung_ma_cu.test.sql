-- Migration 977 (QT-L4): báo trùng mã cũ của gói bán khi gõ. Ca đúng và ca bị chặn.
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
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('teacher1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.pkg(p_code text) returns uuid language sql stable security definer as $$ select id from app.sales_package where code = p_code $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email, encrypted_password) select id, 'authenticated', 'authenticated', key || '@g977.hoamatoan.invalid', 'băm-giả' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select id, 'Giả ' || key, key || '@g977.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('teacher1', 'TEACHER')) v(k, role) on v.k = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.save_sales_package(null, '{"code": "LC-ANH-K05", "name": "Lớp chung Anh 5 (977)", "package_type_code": "LC", "subject_code": "ANH", "grade_from_code": "K05", "legacy_ref": "ANH5-977"}');
select app.save_sales_package(null, '{"code": "LC-ANH-K06", "name": "Lớp chung Anh 6 (977)", "package_type_code": "LC", "subject_code": "ANH", "grade_from_code": "K06"}');

set local role authenticated;
select is((select code from app.package_legacy_ref_taken('ANH5-977')), 'LC-ANH-K05',
          'Trùng mã cũ: mã đang dùng ở gói khác thì trả gói đó');
select is((select code from app.package_legacy_ref_taken('  anh5-977 ')), 'LC-ANH-K05',
          'Trùng mã cũ: so không phân biệt hoa thường, bỏ khoảng trắng hai đầu');
select is((select count(*) from app.package_legacy_ref_taken('ANH5-977', pg_temp.pkg('LC-ANH-K05')))::int, 0,
          'Trùng mã cũ: gói đang sửa không tự báo trùng với chính nó');
select is((select count(*) from app.package_legacy_ref_taken('ANH5-977', pg_temp.pkg('LC-ANH-K06')))::int, 1,
          'Trùng mã cũ: sửa gói khác mà gõ mã đã dùng thì báo');
select is((select count(*) from app.package_legacy_ref_taken('MOI-977'))::int, 0, 'Trùng mã cũ: mã chưa ai dùng thì không báo');
select is((select count(*) from app.package_legacy_ref_taken('   '))::int, 0, 'Trùng mã cũ: mã rỗng thì không báo');

-- Bị chặn: không có quyền xem Gói bán thì không thấy gói nào (chính sách đọc của sales_package lọc).
select pg_temp.claims(pg_temp.uid('teacher1'), 'aal1');
select is((select count(*) from app.package_legacy_ref_taken('ANH5-977'))::int, 0,
          'Trùng mã cũ bị chặn: không có quyền xem Gói bán thì không thấy gói nào');
reset role;
set local role anon;
select throws_ok($$select * from app.package_legacy_ref_taken('ANH5-977')$$, '42501', null,
                 'Trùng mã cũ bị chặn: người chưa đăng nhập không gọi được');
reset role;

select * from finish();
rollback;
