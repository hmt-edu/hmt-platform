-- Mig 1097 (Q-191 cách a, anh chốt 17:33 24/12): nạp Chờ xếp lớp giờ trống, có tiền chưa có giờ; khoá hoàn, dừng, chuyển phí tới khi Điều chỉnh giờ.
-- Dữ liệu giả, mã lớp giả 9Z97.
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
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.n(p_sql text) returns numeric language plpgsql security definer as $$ declare v numeric; begin execute p_sql into v; return v; end $$;
create function pg_temp.t(p_sql text) returns text language plpgsql security definer as $$ declare v text; begin execute p_sql into v; return v; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1097.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1097.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1097-1","ho_ten":"Phụ huynh giả","sdt":"0900109701","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1097-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0900109701","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1097-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0900109701","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');

create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp riêng', 'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
    'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Kết thúc', 'co_so', 'CS5', 'so_buoi', '0', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627') || p_over $$;
create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.unknown(p_ref text) returns boolean language sql security definer as
  $$ select k.hours_unknown from app.legacy_enrollment_check k join app.enrollment e on e.id = k.enrollment_id where e.legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

create function pg_temp.ln(p_ref text) returns app.sales_order_line language sql security definer as
  $$ select l.* from app.sales_order_line l join app.enrollment e on e.order_line_id = l.id where e.legacy_ref = p_ref $$;
create function pg_temp.orders(p_ref text) returns integer language sql security definer as
  $$ select count(*)::integer from app.sales_order o where o.is_opening and o.legacy_ref = p_ref $$;
create function pg_temp.adjust(p_ref text, p_hours numeric) returns void language sql security definer as $$
  insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, reason_code, note)
  select e.id, e.branch_id, 'DIEU_CHINH', p_hours,
         (select code from app.catalog_item where catalog_code = 'HOURS_ADJUST_REASON' and is_active order by sort_order limit 1), 'Thử 1097'
    from app.enrollment e where e.legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp nền đang chạy (Chờ xếp lớp nạp vào mã lớp này nhưng chưa có dòng xếp lớp).
select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z97-CHAY', 'loai_lop', 'Lớp riêng',
  'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
  'so_buoi', '20', 'so_buoi_da_hoc', '0', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp nền nạp được');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS1097-1', 'ma_lop_cu', '9Z97-CHAY', 'tinh_trang_moi', 'Chờ xếp lớp',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '', 'gio_da_hoc', '', 'gio_con_lai', '', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on all functions in schema pg_temp to public;
create temp table gr (j jsonb);
grant all on gr to public;
create temp table rows1097 (j jsonb);
grant all on rows1097 to public;
insert into rows1097 values (jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD1097-TRONG"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD1097-TIEN","hoc_phi_con_du_dong":"3000000"}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD1097-TIEN0","hoc_sinh_ma_cu":"HS1097-2","gio_du_kien":"0","gio_da_hoc":"0","gio_con_lai":"0","hoc_phi_con_du_dong":"2000000"}'),
  pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD1097-THIEU1","gio_du_kien":"10","gio_da_hoc":"0"}'),
  pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD1097-DH-TRONG","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-03-02"}'),
  pg_temp.gd(7, '{"ma_ghi_danh_cu":"GD1097-DH-TIEN","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-03-02","gio_du_kien":"0","gio_da_hoc":"0","gio_con_lai":"0","hoc_phi_con_du_dong":"1000000"}'),
  pg_temp.gd(8, '{"ma_ghi_danh_cu":"GD1097-RO","hoc_sinh_ma_cu":"HS1097-2","gio_du_kien":"20","gio_da_hoc":"5","gio_con_lai":"15","hoc_phi_con_du_dong":"1500000"}')
));
insert into gr select app.import_training_records('GHI_DANH', (select j from rows1097), true, 'gd.csv');

-- ================= L1: Chờ xếp lớp giờ trống =================
select is(pg_temp.line((select j from gr), 2, 'status'), 'HOP_LE', 'Chờ xếp lớp để trống cả ba cột giờ: nạp được (trước đây LỖI thiếu cột)');
select is(pg_temp.unknown('GD1097-TRONG'), true, 'Giờ trống: bật cờ giờ chưa rõ');
select ok(pg_temp.line((select j from gr), 2, 'warnings') like '%[GIO_CHUA_RO]%', 'Cảnh báo [GIO_CHUA_RO]');
select is((pg_temp.e('GD1097-TRONG')).status_code, 'CHO_XEP_LOP', 'Tình trạng Chờ xếp lớp');
select ok((pg_temp.e('GD1097-TRONG')).order_line_id is null, 'Giờ trống, không còn tiền: không tạo đơn đầu kỳ');

-- ================= L2: có tiền chưa có giờ =================
select is(pg_temp.line((select j from gr), 3, 'status'), 'HOP_LE', 'Chờ xếp lớp có tiền, giờ trống: nạp được');
select is((pg_temp.ln('GD1097-TIEN')).quantity, 0::numeric, 'Đơn đầu kỳ 0 giờ');
select is((pg_temp.ln('GD1097-TIEN')).opening_amount, 3000000::bigint, 'Đơn đầu kỳ giữ đúng học phí còn dư');
select is(pg_temp.unknown('GD1097-TIEN'), true, 'Có tiền chưa có giờ: bật cờ giờ chưa rõ');
select is(pg_temp.line((select j from gr), 4, 'status'), 'HOP_LE', 'Chờ xếp lớp ghi rõ 0 giờ mà có tiền: nạp được');
select is((pg_temp.ln('GD1097-TIEN0')).quantity, 0::numeric, 'Ghi rõ 0 giờ có tiền: đơn đầu kỳ 0 giờ');
select is(pg_temp.unknown('GD1097-TIEN0'), true, 'Ghi rõ 0 giờ có tiền: bật cờ');
select ok(pg_temp.line((select j from gr), 4, 'warnings') like '%[TIEN_CHO_GIO]%', 'Cảnh báo [TIEN_CHO_GIO]');

-- ================= Chặn như cũ =================
select is(pg_temp.line((select j from gr), 5, 'error_code'), 'HMT_NAP_THIEU_COT', 'Chặn: Chờ xếp lớp trống một cột giờ vẫn LỖI thiếu cột');
select is(pg_temp.line((select j from gr), 6, 'error_code'), 'HMT_NAP_THIEU_COT', 'Chặn: Đang học để trống giờ vẫn LỖI thiếu cột');
select is(pg_temp.line((select j from gr), 7, 'error_code'), 'HMT_NAP_TIEN_KHONG_GIO', 'Chặn: Đang học còn tiền mà 0 giờ vẫn LỖI');
select is(pg_temp.line((select j from gr), 8, 'status'), 'HOP_LE', 'Chờ xếp lớp có đủ giờ: nạp như cũ');
select is((pg_temp.ln('GD1097-RO')).quantity, 15::numeric, 'Có giờ: đơn đầu kỳ đúng giờ còn lại');
select is(pg_temp.unknown('GD1097-RO'), false, 'Có giờ: không bật cờ');

-- ================= Nạp lại không trùng =================
create temp table gr2 (j jsonb);
grant all on gr2 to public;
insert into gr2 select app.import_training_records('GHI_DANH', (select j from rows1097), true, 'gd.csv');
select is(pg_temp.line((select j from gr2), 3, 'status'), 'TRUNG', 'Nạp lại: dòng có tiền chưa có giờ báo trùng');
select is(pg_temp.line((select j from gr2), 2, 'status'), 'TRUNG', 'Nạp lại: dòng giờ trống báo trùng');
select is(pg_temp.orders((pg_temp.e('GD1097-TIEN')).legacy_ref), 1, 'Nạp lại: không sinh đơn đầu kỳ thứ hai');
select is((select count(*)::int from app.enrollment where legacy_ref = 'GD1097-TIEN'), 1, 'Nạp lại: không sinh ghi danh thứ hai');

-- ================= L3: ràng buộc dòng đơn =================
reset role;
select is((select pg_get_constraintdef(oid) from pg_constraint where conname = 'sales_order_line_quantity_check'),
  'CHECK (((quantity > (0)::numeric) OR ((quantity = (0)::numeric) AND (opening_amount IS NOT NULL))))',
  'Chặn: chỉ dòng đơn đầu kỳ mới được 0 giờ, dòng bán thường vẫn phải > 0');

-- ================= L4: khoá hoàn, dừng, chuyển phí =================
select throws_like(format($$select app.compute_refund(%L, 'TOAN_BO')$$, (pg_temp.e('GD1097-TIEN')).id), '%Giờ chưa rõ%',
  'Chặn: hoàn học phí ghi danh có tiền chưa có giờ');
select throws_like(format($$select app.compute_stop_balance(%L)$$, (pg_temp.e('GD1097-TIEN')).id), '%Giờ chưa rõ%',
  'Chặn: dừng học, chuyển phí (số dư) ghi danh giờ chưa rõ, không lỗi chia 0');
select lives_ok(format($$select app.compute_stop_balance(%L)$$, (pg_temp.e('GD1097-RO')).id), 'Ghi danh có giờ: số dư tính như cũ');

-- ================= L5: Điều chỉnh giờ =================
select pg_temp.adjust('GD1097-TIEN', -1);
select is(pg_temp.unknown('GD1097-TIEN'), true, 'Điều chỉnh làm số dư không dương: giữ cờ');
select is((pg_temp.ln('GD1097-TIEN')).quantity, 0::numeric, 'Số dư không dương: dòng đơn giữ 0 giờ');
select pg_temp.adjust('GD1097-TIEN', 31);
select is(pg_temp.unknown('GD1097-TIEN'), false, 'Điều chỉnh giờ dương: tắt cờ');
select is((pg_temp.ln('GD1097-TIEN')).quantity, 30::numeric, 'Dòng đơn đầu kỳ nhận số dư giờ sau điều chỉnh (30)');
select is((pg_temp.ln('GD1097-TIEN')).opening_amount, 3000000::bigint, 'Tiền đầu kỳ giữ nguyên');
select is((app.compute_stop_balance((pg_temp.e('GD1097-TIEN')).id) ->> 'unit_price_net')::numeric, 100000::numeric,
  'Sau điều chỉnh: đơn giá đầu kỳ = tiền ÷ giờ (3.000.000 ÷ 30)');
select lives_ok(format($$select app.compute_refund(%L, 'TOAN_BO')$$, (pg_temp.e('GD1097-TIEN')).id), 'Sau điều chỉnh: tính được tiền hoàn');
select pg_temp.adjust('GD1097-TRONG', 10);
select is(pg_temp.unknown('GD1097-TRONG'), false, 'Giờ trống không đơn: Điều chỉnh giờ tắt cờ như mig 1069');

select * from finish();
rollback;
