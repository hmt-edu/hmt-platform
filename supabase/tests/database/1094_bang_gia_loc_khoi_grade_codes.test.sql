-- Mig 1094 (Chat 17:07 24/12): lọc Khối ở Bảng giá so theo grade_codes như Gói bán; «Chọn tất cả theo bộ lọc» cùng luật.
-- Quyền, sắp không đổi.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1094.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1094.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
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

-- Luật: lọc Khối là khối có trong danh sách khối của gói, không chỉ khối đầu.
select is((app.list_package_prices(current_date, '{"q": "ZZT-", "grade": "K03"}') ->> 'total')::int, 1,
          '1094: lọc Khối 3 ra gói {2, 3, 4} (khối giữa)');
select is(app.list_package_prices(current_date, '{"q": "ZZT-", "grade": "K03"}') -> 'rows' -> 0 ->> 'code', 'ZZT-LC-2',
          '1094: đúng gói có Khối 3 trong danh sách');
select is((app.list_package_prices(current_date, '{"q": "ZZT-", "grade": "K09"}') ->> 'total')::int, 2,
          '1094: lọc Khối 9 ra gói {8, 9} (khối cuối) và gói {9}');
select is((app.list_package_prices(current_date, '{"q": "ZZT-", "grade": "K07"}') ->> 'total')::int, 0,
          '1094 chặn: khối không có trong gói nào thì không ra');
-- «Chọn tất cả theo bộ lọc» (chỉ gói đang bán) dùng cùng luật.
select is((app.package_ids_for_filter('{"q": "ZZT-", "grade": "K09"}') ->> 'total')::int, 2,
          '1094: Chọn tất cả theo bộ lọc so theo danh sách khối');
select is((app.package_ids_for_filter('{"q": "ZZT-", "grade": "K03"}') ->> 'total')::int, 0,
          '1094: Chọn tất cả vẫn bỏ gói đã ngừng');

-- Quyền không đổi.
select pg_temp.claims((select id from u where key = 'gv'));
select is(pg_temp.err($$select app.list_package_prices(current_date, '{"grade": "K03"}')$$), 'HMT_KHONG_CO_QUYEN',
          '1094 chặn: Bảng giá vẫn cần Cấu hình bán hàng · Xem');
reset role;

select * from finish();
rollback;
