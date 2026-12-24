-- Mig 1090 (Soi UX cau-hinh-quan-tri dòng 2, CH-01 Gói bán): danh sách ở máy chủ có lọc Khối, sắp mã theo số tự nhiên,
-- Group By có số đếm; quyền giữ nguyên RLS của bảng (Cấu hình bán hàng · Xem).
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
create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả: Admin (có Cấu hình bán hàng · Xem), giáo viên (không có) ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1090.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1090.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('gv', 'TEACHER')) as v (key, role) on v.key = u.key;

-- ---------- Gói giả (mã ZZT-… để tách khỏi dữ liệu mẫu) ----------
insert into app.sales_package (code, name, package_type_code, subject_code, grade_codes, is_active) values
  ('ZZT-LC-10', 'Gói thử mười', 'LC', 'TOAN', array['K08', 'K09'], true),
  ('ZZT-LC-4', 'Gói thử bốn', 'LC', 'TOAN', array['K04'], true),
  ('ZZT-LC-2', 'Gói thử hai', 'LC', 'TOAN', array['K02', 'K03', 'K04'], false),
  ('ZZT-KR-1', 'Gói thử kèm', 'KR', 'VAN', array['K09'], true),
  ('ZZT-TL-1', 'Tài liệu thử', 'TL', null, '{}', true);

set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'));

-- Luật sắp: đang bán trước, mã theo số tự nhiên (ZZT-LC-4 trước ZZT-LC-10).
select is(
  (select array_agg(r ->> 'code' order by n) from jsonb_array_elements(
     app.list_sales_packages('{"q": "ZZT-LC"}'::jsonb) -> 'rows') with ordinality as t(r, n)),
  array['ZZT-LC-4', 'ZZT-LC-10', 'ZZT-LC-2'],
  '1090: sắp mã theo số tự nhiên, đang bán trước ngừng');
select is((app.list_sales_packages('{"q": "ZZT-"}'::jsonb) ->> 'total')::int, 5, '1090: tổng đếm theo bộ lọc tìm');
select is(jsonb_array_length(app.list_sales_packages('{"q": "ZZT-"}'::jsonb, null, 2, 0) -> 'rows'), 2, '1090: phân trang theo p_limit');
select is((app.list_sales_packages('{"q": "ZZT-"}'::jsonb, null, 2, 4) -> 'rows' -> 0 ->> 'code'), 'ZZT-LC-2', '1090: trang sau theo p_offset');

-- Luật lọc Khối: khối chọn nằm trong danh sách khối của sản phẩm.
select is(
  (select array_agg(r ->> 'code' order by r ->> 'code') from jsonb_array_elements(
     app.list_sales_packages('{"q": "ZZT-", "grade": "K09"}'::jsonb) -> 'rows') r),
  array['ZZT-KR-1', 'ZZT-LC-10'], '1090: lọc Khối 9');
select is((app.list_sales_packages('{"q": "ZZT-", "grade": "K04"}'::jsonb) ->> 'total')::int, 2,
          '1090: lọc Khối 4 gồm gói nhiều khối có khối 4');
select is((app.list_sales_packages('{"q": "ZZT-", "grade": "K12"}'::jsonb) ->> 'total')::int, 0,
          '1090: lọc Khối không gói nào có thì rỗng');

-- Lọc cũ vẫn chạy: trạng thái, loại, môn, gói không môn.
select is((app.list_sales_packages('{"q": "ZZT-", "status": "inactive"}'::jsonb) ->> 'total')::int, 1, '1090: lọc Ngừng');
select is((app.list_sales_packages('{"q": "ZZT-", "type": "LC", "status": "active"}'::jsonb) ->> 'total')::int, 2, '1090: lọc loại và trạng thái');
select is((app.list_sales_packages('{"q": "ZZT-", "subject": "VAN"}'::jsonb) ->> 'total')::int, 1, '1090: lọc môn');
select is((app.list_sales_packages('{"q": "ZZT-", "no_subject": true}'::jsonb) -> 'rows' -> 0 ->> 'code'), 'ZZT-TL-1', '1090: nhóm «Chưa có» môn');

-- Group By có số đếm.
select is(
  app.sales_package_group_counts('{"q": "ZZT-"}'::jsonb, array['type']) -> 'groups',
  jsonb_build_array(
    jsonb_build_object('k1', 'LC', 'l1', 'Lớp chung', 'k2', null, 'l2', null, 'count', 3),
    jsonb_build_object('k1', 'KR', 'l1', 'Kèm riêng', 'k2', null, 'l2', null, 'count', 1),
    jsonb_build_object('k1', 'TL', 'l1', 'Tài liệu', 'k2', null, 'l2', null, 'count', 1)),
  '1090: nhóm theo Loại gói, thứ tự danh mục, có nhãn');
select is((app.sales_package_group_counts('{"q": "ZZT-"}'::jsonb, array['subject']) -> 'groups' -> 0 ->> 'l1'), 'Chưa có',
          '1090: nhóm Môn trống là «Chưa có», đứng đầu');
select is((select count(*)::int from jsonb_array_elements(
             app.sales_package_group_counts('{"q": "ZZT-"}'::jsonb, array['type', 'status']) -> 'groups')), 4,
          '1090: hai cấp Loại gói × Trạng thái');
select is((app.sales_package_group_counts('{"q": "ZZT-", "grade": "K09"}'::jsonb, array['status']) ->> 'total')::int, 2,
          '1090: số đếm nhóm theo cùng bộ lọc Khối');
select is(pg_temp.err($$select app.sales_package_group_counts('{}'::jsonb, array['branch'])$$), 'HMT_NHOM_SAI', '1090 chặn: trường nhóm lạ');
select is(pg_temp.err($$select app.sales_package_group_counts('{}'::jsonb, array['type', 'type'])$$), 'HMT_NHOM_SAI', '1090 chặn: hai trường trùng');
select is(pg_temp.err($$select app.sales_package_group_counts('{}'::jsonb, array['type', 'subject', 'status'])$$), 'HMT_NHOM_SAI', '1090 chặn: quá hai cấp');

-- Quyền giữ RLS: giáo viên không có Cấu hình bán hàng · Xem thì không thấy gói nào.
select pg_temp.claims((select id from u where key = 'gv'));
select is((app.list_sales_packages('{"q": "ZZT-"}'::jsonb) ->> 'total')::int, 0, '1090 chặn: không có quyền Xem thì danh sách rỗng (RLS)');
select is((app.sales_package_group_counts('{"q": "ZZT-"}'::jsonb, array['type']) ->> 'total')::int, 0, '1090 chặn: không có quyền Xem thì số đếm 0 (RLS)');
reset role;

select ok(not has_function_privilege('anon', 'app.list_sales_packages(jsonb, text, integer, integer)', 'execute'), '1090 chặn: khách không gọi được');
select is(app.natural_sort_key('A-2'), 'A-0000000002', '1090: khoá sắp đệm số');

select * from finish();
rollback;
