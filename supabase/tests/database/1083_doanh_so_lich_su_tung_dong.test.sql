-- Mig 1083 (Chat 10:17 24/12): app.legacy_revenue_rows trả từng dòng doanh số lịch sử của một cơ sở, chỉ Admin. Dữ liệu giả; phần dựng chép từ bài 934.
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
create function pg_temp.err(p_sql text) returns text language plpgsql security definer as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh'), ('gv');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1083.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1083.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' when 'gv' then 'TEACHER' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, hai học sinh CS5 (khối 6, khối 8), một học sinh CS4.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1083-1","ho_ten":"Phụ huynh giả","sdt":"0900108301","co_so":"CS5"},
 {"row":3,"ma_cu":"PH1083-2","ho_ten":"Phụ huynh giả hai","sdt":"0900108302","co_so":"CS4"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '2', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1083-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900108301","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1083-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900108301","khoi":"8","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1083-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2013-01-01","sdt_ph":"0900108302","khoi":"7","co_so":"CS4"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '3', 'Học sinh nền nạp được');

create function pg_temp.r(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_dong_cu', 'LT1083-' || p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS1083-1', 'ngay', '2025-09-10',
    'so_tien_dong', '6000000', 'loai', 'MOI', 'mon', 'DAI') || p_over $$;
grant execute on all functions in schema pg_temp to public;

-- Ba dòng CS5 (hai Mới, một Tái tục khối 8), một dòng CS4.
select is((app.import_legacy_revenue(jsonb_build_array(
  pg_temp.r(1),
  pg_temp.r(2, '{"ngay": "2025-10-01", "so_tien_dong": "4500000"}'),
  pg_temp.r(3, '{"hoc_sinh_ma_cu": "HS1083-2", "loai": "TAI_TUC", "ngay": "2025-11-05", "so_tien_dong": "3000000", "mon": "HINH"}'),
  pg_temp.r(4, '{"co_so": "CS4", "hoc_sinh_ma_cu": "HS1083-4"}')), false) ->> 'tao'), '4', 'Nền: nạp 4 dòng doanh số lịch sử');

create function pg_temp.page(p_branch text, p_after text, p_limit integer) returns jsonb language sql as $$
  select app.legacy_revenue_rows(p_branch, p_after, p_limit) $$;
grant execute on all functions in schema pg_temp to public;

-- Đúng: Admin đọc từng dòng, giá trị thật.
select is(pg_temp.page('CS5', null, 500) ->> 'total', '3', '1083: đếm đúng số dòng của cơ sở (không lẫn CS4)');
select is(pg_temp.page('cs5', null, 500) -> 'rows' -> 0,
  jsonb_build_object('ma_dong_cu', 'LT1083-1', 'ngay', '2025-09-10', 'mon', 'DAI', 'khoi', (pg_temp.page('CS5', null, 500) -> 'rows' -> 0 ->> 'khoi'),
                     'loai', 'Mới', 'so_tien', 6000000),
  '1083: dòng có mã dòng cũ, ngày, môn, khối, loại, số tiền thật');
select is(pg_temp.page('CS5', null, 500) -> 'rows' -> 2 ->> 'loai', 'Tái tục', '1083: loại Tái tục ghi chữ như màn');
select ok(pg_temp.page('CS5', null, 500) -> 'rows' -> 2 ->> 'khoi' is not null, '1083: có khối (chụp lúc nạp)');
-- Trang theo mã dòng cũ.
select is(pg_temp.page('CS5', null, 2) ->> 'more', 'true', '1083: trang 2 dòng, còn trang sau');
select is(pg_temp.page('CS5', null, 2) ->> 'last', 'LT1083-2', '1083: mã dòng cũ cuối trang');
select is(pg_temp.page('CS5', 'LT1083-2', 2) -> 'rows' -> 0 ->> 'ma_dong_cu', 'LT1083-3', '1083: trang sau bắt đầu sau mã cuối trang trước');
select is(pg_temp.page('CS5', 'LT1083-2', 2) ->> 'more', 'false', '1083: trang cuối hết dòng');
-- Chặn.
select is(pg_temp.err($$select app.legacy_revenue_rows('CS-KHONG', null, 500)$$), 'HMT_KHONG_TIM_THAY', '1083 chặn: mã cơ sở không có');
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is(pg_temp.err($$select app.legacy_revenue_rows('CS5', null, 500)$$), 'HMT_KHONG_CO_QUYEN', '1083 chặn: CSKH không xem được');
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select is(pg_temp.err($$select app.legacy_revenue_rows('CS5', null, 500)$$), 'HMT_KHONG_CO_QUYEN', '1083 chặn: giáo viên không xem được');
reset role;
select ok(not has_function_privilege('anon', 'app.legacy_revenue_rows(text, text, integer)', 'execute'), '1083 chặn: chưa đăng nhập không gọi được');

select * from finish();
rollback;
