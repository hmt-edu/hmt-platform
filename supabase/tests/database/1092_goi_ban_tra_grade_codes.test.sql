-- Mig 1092 (Chat 15:48 24/12): danh sách Gói bán và Bảng giá trả grade_codes để cột Khối hiện theo danh sách khối của gói
-- (gói {6, 8} không phải «6 đến 8»). Lọc, sắp, quyền không đổi.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1092.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1092.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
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

select is(app.list_sales_packages('{"q": "ZZT-LC-10"}'::jsonb) -> 'rows' -> 0 -> 'grade_codes', '["K08", "K09"]'::jsonb,
          '1092: danh sách Gói bán trả danh sách khối của gói');
select is(app.list_sales_packages('{"q": "ZZT-TL-1"}'::jsonb) -> 'rows' -> 0 -> 'grade_codes', '[]'::jsonb,
          '1092: gói không khối trả mảng rỗng');
select is(app.list_package_prices(current_date, '{"q": "ZZT-LC-2"}') -> 'rows' -> 0 -> 'grade_codes', '["K02", "K03", "K04"]'::jsonb,
          '1092: Bảng giá trả danh sách khối của gói');
-- Lỗi CI #1951 e2e bang-gia: chú thích «--» giữa dòng làm mất 'is_active' (mọi gói hiện «(ngừng)»). Giữ đủ trường cũ.
select is(app.list_package_prices(current_date, '{"q": "ZZT-LC-4"}') -> 'rows' -> 0 -> 'is_active', 'true'::jsonb,
          '1092: Bảng giá vẫn trả is_active (gói đang bán không hiện ngừng)');
select is(app.list_package_prices(current_date, '{"q": "ZZT-LC-2"}') -> 'rows' -> 0 -> 'is_active', 'false'::jsonb,
          '1092: Bảng giá trả is_active false cho gói ngừng');
-- Luật cũ giữ nguyên: sắp số tự nhiên (1090), trạng thái ô giá (mig 75).
select is(app.list_sales_packages('{"q": "ZZT-LC"}'::jsonb) -> 'rows' -> 0 ->> 'code', 'ZZT-LC-4', '1092: sắp mã theo số tự nhiên không đổi');
select is(app.list_package_prices(current_date, '{"q": "ZZT-LC-4"}') -> 'rows' -> 0 -> 'offline' ->> 'state', 'CHUA_CO_GIA',
          '1092: ô giá Bảng giá không đổi');

-- Quyền không đổi.
select pg_temp.claims((select id from u where key = 'gv'));
select is((app.list_sales_packages('{"q": "ZZT-"}'::jsonb) ->> 'total')::int, 0, '1092 chặn: Gói bán vẫn theo RLS (giáo viên thấy rỗng)');
select is(pg_temp.err($$select app.list_package_prices(current_date, '{}')$$), 'HMT_KHONG_CO_QUYEN', '1092 chặn: Bảng giá vẫn cần Cấu hình bán hàng · Xem');
reset role;

select * from finish();
rollback;
