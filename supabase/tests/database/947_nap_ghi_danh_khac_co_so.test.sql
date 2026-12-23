-- Mig 947: nạp ghi danh học sinh học ở lớp của cơ sở khác cơ sở tiếp nhận (ghi danh theo cơ sở lớp, hồ sơ giữ cơ sở);
-- ghi danh Dừng thiếu ngày dừng vẫn nạp (phiếu dừng không có ngày, cảnh báo). Dữ liệu giả.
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
create function pg_temp.n(p_sql text) returns bigint language plpgsql security definer as $$ declare v bigint; begin execute p_sql into v; return v; end $$;
create function pg_temp.t(p_sql text) returns text language plpgsql security definer as $$ declare v text; begin execute p_sql into v; return v; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap947.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap947.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS4', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code in ('CS4', 'CS5')
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: em 5 hồ sơ CS5, em 4 hồ sơ CS4 (học ở CS5); lớp mở ở CS5 và CS4.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH947-5","ho_ten":"Phụ huynh giả","sdt":"0900947005","co_so":"CS5"},
 {"row":3,"ma_cu":"PH947-4","ho_ten":"Phụ huynh giả hai","sdt":"0900947004","co_so":"CS4"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '2', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS947-5","ho_ten":"Em Giả Năm","ngay_sinh":"2014-01-01","sdt_ph":"0900947005","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS947-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2014-01-01","sdt_ph":"0900947004","khoi":"6","co_so":"CS4"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L947-5","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"},
 {"row":3,"ma_lop_cu":"L947-4","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS4","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '2', 'Lớp nền nạp được');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS947-5', 'ma_lop_cu', 'L947-5', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '1800000') || p_over $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.bc(p_id uuid) returns text language sql security definer as $$ select code from app.branch where id = p_id $$;
grant execute on all functions in schema pg_temp to public;

create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select app.import_training_records('GHI_DANH', jsonb_build_array(
  -- Em hồ sơ CS4 học lớp CS5 (trước đây Hoãn/Lỗi HMT_NAP_KHAC_CO_SO).
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD947-KHAC","hoc_sinh_ma_cu":"HS947-4"}'),
  -- Em cùng cơ sở lớp: không cảnh báo.
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD947-CUNG"}'),
  -- Dừng để trống ngày dừng.
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD947-DUNG-TRONG","tinh_trang_moi":"Dừng","ngay_dung":"","ly_do_dung":"Khó khăn tài chính","gio_da_hoc":"30","gio_con_lai":"0","hoc_phi_con_du_dong":"0"}'),
  -- Dừng có ngày dừng.
  pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD947-DUNG-NGAY","tinh_trang_moi":"Dừng","ngay_dung":"2026-11-20","ly_do_dung":"Khó khăn tài chính","gio_da_hoc":"30","gio_con_lai":"0","hoc_phi_con_du_dong":"0"}'),
  -- Bị chặn: ngày dừng sai dạng vẫn Lỗi.
  pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD947-DUNG-SAI","tinh_trang_moi":"Dừng","ngay_dung":"20/11/2026","ly_do_dung":"Khó khăn tài chính","gio_da_hoc":"30","gio_con_lai":"0","hoc_phi_con_du_dong":"0"}')),
  true, 'gd.csv');

-- ================= Học sinh khác cơ sở lớp =================
select is(pg_temp.line((select j from gd), 2, 'status'), 'HOP_LE', 'Mig 947: học sinh hồ sơ cơ sở khác cơ sở lớp vẫn nạp được');
select is(pg_temp.bc((pg_temp.e('GD947-KHAC')).branch_id), 'CS5', 'Mig 947: ghi danh theo cơ sở lớp');
select is(pg_temp.t(format('select b.code from app.student s join app.branch b on b.id = s.branch_id where s.legacy_ref = %L', 'HS947-4')), 'CS4',
          'Mig 947: hồ sơ học sinh giữ cơ sở tiếp nhận');
select ok(pg_temp.line((select j from gd), 2, 'warnings') like '%[HS_KHAC_CO_SO_LOP]%', 'Mig 947: kèm cảnh báo học sinh khác cơ sở lớp');
select is(pg_temp.t(format('select b.code from app.enrollment_class ec join app.branch b on b.id = ec.branch_id where ec.enrollment_id = %L', (pg_temp.e('GD947-KHAC')).id)),
          'CS5', 'Mig 947: dòng xếp lớp theo cơ sở lớp');
select is(pg_temp.t(format('select b.code from app.legacy_enrollment_check x join app.branch b on b.id = x.branch_id where x.enrollment_id = %L', (pg_temp.e('GD947-KHAC')).id)),
          'CS5', 'Mig 947: dòng đối chiếu theo cơ sở lớp');
select is(pg_temp.t(format('select b.code from app.sales_order o join app.branch b on b.id = o.branch_id where o.id = %L', (pg_temp.e('GD947-KHAC')).order_id)),
          'CS5', 'Mig 947: đơn đầu kỳ theo cơ sở lớp');
select is(app.enrollment_hours_balance((pg_temp.e('GD947-KHAC')).id), 18::numeric, 'Mig 947: số dư giờ của em khác cơ sở nạp đủ');
select ok(pg_temp.line((select j from gd), 3, 'warnings') not like '%HS_KHAC_CO_SO_LOP%', 'Mig 947: cùng cơ sở lớp thì không cảnh báo');

-- ================= Dừng thiếu ngày dừng =================
select is(pg_temp.line((select j from gd), 4, 'status'), 'HOP_LE', 'Mig 947: Dừng để trống ngày dừng vẫn nạp');
select ok(pg_temp.line((select j from gd), 4, 'warnings') like '%[DUNG_THIEU_NGAY]%', 'Mig 947: Dừng trống ngày kèm cảnh báo thiếu ngày');
select is(pg_temp.n(format('select count(*) from app.enrollment_stop where enrollment_id = %L and status_code = ''DA_DUYET'' and legacy_stop_date is null',
                           (pg_temp.e('GD947-DUNG-TRONG')).id)), 1::bigint, 'Mig 947: phiếu dừng Đã duyệt, ngày dừng để trống');
select is(pg_temp.t(format('select legacy_stop_date::text from app.enrollment_stop where enrollment_id = %L', (pg_temp.e('GD947-DUNG-NGAY')).id)),
          '2026-11-20', 'Mig 947: Dừng có ngày vẫn lưu ngày dừng');
select ok(pg_temp.line((select j from gd), 5, 'warnings') not like '%DUNG_THIEU_NGAY%', 'Mig 947: Dừng có ngày thì không cảnh báo thiếu ngày');
select is(pg_temp.line((select j from gd), 6, 'error_code'), 'HMT_NAP_NGAY_SAI', 'Mig 947 chặn: ngày dừng sai dạng vẫn Lỗi');
select is((pg_temp.e('GD947-DUNG-SAI')).id, null, 'Mig 947 chặn: dòng ngày dừng sai dạng không ghi ghi danh');

-- ================= Phạm vi CO_SO: theo cơ sở lớp =================
-- Như bài 942: vai CSKH (tài khoản CS5) được cấp ADMIN · Xem, Tạo phạm vi CO_SO, tắt trigger bảng quyền trong giao dịch thử.
reset role;
select pg_temp.sudo($$alter table app.permission disable trigger user$$);
select pg_temp.sudo($$insert into app.permission (role_code, module_code, action_code, scope_code, is_active)
  values ('CSKH', 'ADMIN', 'XEM', 'CO_SO', true), ('CSKH', 'ADMIN', 'TAO', 'CO_SO', true)
  on conflict (role_code, module_code, action_code) do update set scope_code = 'CO_SO', is_active = true$$);
select pg_temp.sudo($$alter table app.permission enable trigger user$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh'), 'aal2');
create temp table pv (j jsonb);
grant all on pv to public;
insert into pv select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD947-PV-NGOAI","ma_lop_cu":"L947-4"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD947-PV-TRONG","hoc_sinh_ma_cu":"HS947-4"}')),
  true, 'pv.csv');
select is(pg_temp.line((select j from pv), 2, 'error_code'), 'HMT_NAP_NGOAI_CO_SO',
          'Mig 947 chặn: quản trị phạm vi cơ sở không nạp vào lớp cơ sở khác, dù học sinh thuộc cơ sở mình');
select is((pg_temp.e('GD947-PV-NGOAI')).id, null, 'Mig 947 chặn: dòng ngoài phạm vi không ghi ghi danh');
select is(pg_temp.line((select j from pv), 3, 'status'), 'HOP_LE', 'Mig 947: quản trị phạm vi cơ sở nạp lớp cơ sở mình, nhận học sinh cơ sở khác');

select * from finish();
rollback;
