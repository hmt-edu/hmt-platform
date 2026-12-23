-- Migration 821: nạp ghi danh, học phí còn dư có phần lẻ thì dòng Lỗi HMT_NAP_TIEN_SAI (không ép làm tròn). Dữ liệu giả, dựng như bài 814.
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
create function pg_temp.j(p_sql text) returns jsonb language plpgsql security definer as $$
declare v jsonb; begin execute p_sql into v; return v; end $$;
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap821.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap821.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, học sinh, lớp mở, lớp đóng.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH821-1","ho_ten":"Phụ huynh giả","sdt":"0900821001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS821-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900821001","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS821-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900821001","khoi":"7","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L821-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"},
 {"row":3,"ma_lop_cu":"L821-DONG","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đã đóng","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"0","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '1', 'Lớp nền: lớp mở nạp, lớp đóng không nạp');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS821-1', 'ma_lop_cu', 'L821-A', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '1800000') || p_over $$;
grant execute on function pg_temp.gd(integer, jsonb) to public;
create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD821-NGUYEN"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD821-LE","hoc_phi_con_du_dong":"1800000.5"}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD821-LE2","hoc_phi_con_du_dong":"0.4"}')),
  true, 'gd.csv');

-- ================= Luật: học phí còn dư là số đồng nguyên =================
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from gd), '1/2', 'Ghi danh: 1 nạp (tiền nguyên), 2 lỗi (tiền có phần lẻ)');
select is(pg_temp.line((select j from gd), 2, 'error_code'), null, 'Đúng: học phí còn dư đồng nguyên nạp được');
select is((select l.opening_amount from app.sales_order_line l join app.enrollment e on e.order_line_id = l.id where e.legacy_ref = 'GD821-NGUYEN'),
          1800000::bigint, 'Đúng: đơn đầu kỳ giữ đúng số tiền');
select is(pg_temp.line((select j from gd), 3, 'error_code'), 'HMT_NAP_TIEN_SAI', 'Chặn: học phí còn dư có phần lẻ là dòng Lỗi, không làm tròn');
select is(pg_temp.line((select j from gd), 4, 'error_code'), 'HMT_NAP_TIEN_SAI', 'Chặn: phần lẻ dưới 0,5 cũng Lỗi (không làm tròn về 0)');
select is(pg_temp.line((select j from gd), 3, 'message'), 'Cột hoc_phi_con_du_dong phải là số tiền đồng nguyên, từ 0 trở lên.',
          'Câu lỗi như app.import_money: chỉ nêu tên cột, không in giá trị');
select is((select count(*)::int from app.enrollment where legacy_ref in ('GD821-LE', 'GD821-LE2')), 0, 'Dòng Lỗi không tạo ghi danh, không sinh đơn');

select * from finish();
rollback;
