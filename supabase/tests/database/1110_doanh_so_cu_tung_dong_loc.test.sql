-- Mig 1110 (Chat 15:41 25/12): app.legacy_revenue_list đọc từng dòng doanh số cũ có lọc cơ sở, tháng, em, loại, phân trang; chỉ Quản trị. Dữ liệu giả; phần dựng chép từ bài 1110.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1110.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1110.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' when 'gv' then 'TEACHER' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, hai học sinh CS5 (khối 6, khối 8), một học sinh CS4.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1110-1","ho_ten":"Phụ huynh giả","sdt":"0900111001","co_so":"CS5"},
 {"row":3,"ma_cu":"PH1110-2","ho_ten":"Phụ huynh giả hai","sdt":"0900111002","co_so":"CS4"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '2', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1110-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900111001","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1110-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900111001","khoi":"8","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1110-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2013-01-01","sdt_ph":"0900111002","khoi":"7","co_so":"CS4"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '3', 'Học sinh nền nạp được');

create function pg_temp.r(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_dong_cu', 'LT1110-' || p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS1110-1', 'ngay', '2025-09-10',
    'so_tien_dong', '6000000', 'loai', 'MOI', 'mon', 'DAI') || p_over $$;
grant execute on all functions in schema pg_temp to public;

-- Ba dòng CS5 (hai Mới, một Tái tục khối 8), một dòng CS4.
select is((app.import_legacy_revenue(jsonb_build_array(
  pg_temp.r(1),
  pg_temp.r(2, '{"ngay": "2025-10-01", "so_tien_dong": "4500000"}'),
  pg_temp.r(3, '{"hoc_sinh_ma_cu": "HS1110-2", "loai": "TAI_TUC", "ngay": "2025-11-05", "so_tien_dong": "3000000", "mon": "HINH"}'),
  pg_temp.r(4, '{"co_so": "CS4", "hoc_sinh_ma_cu": "HS1110-4"}')), false) ->> 'tao'), '4', 'Nền: nạp 4 dòng doanh số lịch sử');

create function pg_temp.ds(p_month date default null, p_student text default null, p_kind text default null, p_offset integer default 0,
                           p_limit integer default null, p_branch text default 'CS5') returns jsonb language sql as $$
  select app.legacy_revenue_list(p_branch, p_month, p_student, p_kind, p_offset, p_limit) $$;
grant execute on all functions in schema pg_temp to public;

-- Đúng: Quản trị đọc từng dòng, có em, tổng tiền của bộ lọc.
select is(pg_temp.ds() ->> 'total', '3', 'Doanh số cũ: đếm đúng dòng của cơ sở (không lẫn CS4)');
select is(pg_temp.ds() ->> 'tong_tien', '13500000', 'Doanh số cũ: tổng tiền của bộ lọc');
select is(pg_temp.ds() -> 'rows' -> 0 ->> 'ma_dong_cu', 'LT1110-1', 'Doanh số cũ: sắp theo ngày');
select is(pg_temp.ds() -> 'rows' -> 0 ->> 'hoc_sinh_ten', 'Em Giả Một', 'Doanh số cũ: có tên em');
select ok(pg_temp.ds() -> 'rows' -> 0 ->> 'hoc_sinh_ma' is not null, 'Doanh số cũ: có mã học sinh');
select is(pg_temp.ds() -> 'rows' -> 0 ->> 'so_tien', '6000000', 'Doanh số cũ: số tiền thật');
-- Lọc.
select is(pg_temp.ds('2025-10-20') ->> 'total', '1', 'Lọc tháng: chỉ dòng trong tháng 10/2025');
select is(pg_temp.ds('2025-10-20') ->> 'tong_tien', '4500000', 'Lọc tháng: tổng tiền của tháng');
select is(pg_temp.ds(null, 'giả hai') ->> 'total', '1', 'Lọc em: theo một phần tên');
select is(pg_temp.ds(null, 'HS1110-2') ->> 'total', '1', 'Lọc em: theo mã cũ của học sinh');
reset role;
create temp table hs1 as select code from app.student where legacy_ref = 'HS1110-1';
grant select on hs1 to authenticated;
set local role authenticated;
select is(pg_temp.ds(null, (select code from hs1)) ->> 'total', '2', 'Lọc em: theo mã học sinh');
select is(pg_temp.ds(null, null, 'TAI_TUC') ->> 'total', '1', 'Lọc loại: Tái tục');
select is(pg_temp.ds(null, null, 'tai_tuc') -> 'rows' -> 0 ->> 'loai', 'Tái tục', 'Lọc loại: không phân biệt hoa thường, ghi chữ như màn');
select is(pg_temp.ds(null, '%') ->> 'total', '0', 'Lọc em: ký tự % không làm lộ mọi dòng');
-- Phân trang.
select is(jsonb_array_length(pg_temp.ds(null, null, null, 0, 2) -> 'rows'), 2, 'Phân trang: trang đầu 2 dòng');
select is(pg_temp.ds(null, null, null, 2, 2) -> 'rows' -> 0 ->> 'ma_dong_cu', 'LT1110-3', 'Phân trang: trang sau đúng dòng');
select is(pg_temp.ds(null, null, null, 0, 2) ->> 'total', '3', 'Phân trang: tổng không đổi theo trang');
select ok(jsonb_array_length(pg_temp.ds(null, null, null, 0, 1000) -> 'rows') <= 100, 'Phân trang: không vượt số dòng tối đa');

-- Chặn.
select is(pg_temp.err($$select app.legacy_revenue_list('CS-KHONG')$$), 'HMT_KHONG_TIM_THAY', 'Chặn: mã cơ sở không có');
select is(pg_temp.err($$select app.legacy_revenue_list('CS5', null, null, 'KHAC')$$), 'HMT_THAM_SO_SAI', 'Chặn: loại sai mã');
select is(pg_temp.err($$select app.legacy_revenue_list('CS5', null, null, null, -1)$$), 'HMT_THAM_SO_SAI', 'Chặn: vị trí âm');
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is(pg_temp.err($$select app.legacy_revenue_list('CS5')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: CSKH không xem được');
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select is(pg_temp.err($$select app.legacy_revenue_list('CS5')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không xem được');
reset role;
select ok(not has_function_privilege('anon', 'app.legacy_revenue_list(text, date, text, text, integer, integer)', 'execute'),
          'Chặn: chưa đăng nhập không gọi được');

select * from finish();
rollback;
