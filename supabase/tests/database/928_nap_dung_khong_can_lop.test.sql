-- Migration 928: nạp ghi danh «Dừng» không cần lớp (lớp cũ đã đóng hay không có lớp): ghi danh Dừng 0 giờ, phiếu dừng, không Chờ xếp lớp, không đơn đầu kỳ;
-- nạp lại dòng trùng mã cũ là Dừng thì sửa ghi danh đã nạp nhầm Chờ xếp lớp (chỉ staging, đủ điều kiện). Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap928.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap928.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH928-1","ho_ten":"Phụ huynh giả","sdt":"0900928001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS928-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900928001","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS928-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900928001","khoi":"7","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L928-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"},
 {"row":3,"ma_lop_cu":"L928-DONG","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đã đóng","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"0","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '1', 'Lớp nền: lớp mở nạp, lớp đóng không nạp');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS928-1', 'ma_lop_cu', 'L928-A', 'tinh_trang_moi', 'Dừng', 'ngay_vao_lop', '2026-08-01',
    'ngay_dung', '2026-11-20', 'ly_do_dung', 'Khó khăn tài chính',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '30', 'gio_con_lai', '0', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on function pg_temp.gd(integer, jsonb) to public;
create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select app.import_training_records('GHI_DANH', jsonb_build_array(
  -- Dừng ở lớp đã đóng, file còn giờ và học phí dư (như CS2 16.2).
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD928-DUNG-DONG","ma_lop_cu":"L928-DONG","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}'),
  -- Dừng ở mã lớp không có trong tab Lớp.
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD928-DUNG-KHONG-LOP","hoc_sinh_ma_cu":"HS928-2","ma_lop_cu":"L928-KHONG-CO"}'),
  -- Bị chặn: Đang học ở lớp đã đóng vẫn về Chờ xếp lớp (luật cũ), Đang học không có lớp vẫn lỗi.
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD928-HOC-DONG","hoc_sinh_ma_cu":"HS928-2","ma_lop_cu":"L928-DONG","tinh_trang_moi":"Đang học","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000","ngay_dung":"","ly_do_dung":""}'),
  pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD928-HOC-KHONG-LOP","ma_lop_cu":"L928-KHONG-CO","tinh_trang_moi":"Đang học","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000","ngay_dung":"","ly_do_dung":""}'),
  -- Mig 947: Dừng không lớp thiếu ngày dừng vẫn nạp (trước đây Lỗi theo luật 922).
  pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD928-DUNG-THIEU-NGAY","ma_lop_cu":"L928-DONG","ngay_dung":""}')),
  true, 'gd.csv');

create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
grant execute on function pg_temp.e(text) to public;
create function pg_temp.n(p_sql text) returns bigint language plpgsql security definer as $$ declare v bigint; begin execute p_sql into v; return v; end $$;
grant execute on all functions in schema pg_temp to public;

select is((select j ->> 'imported' from gd), '4', 'Ghi danh: 4 nạp (3 Dừng không lớp, 1 Đang học lớp đóng)');
select is((pg_temp.e('GD928-DUNG-DONG')).status_code, 'DUNG', 'Mig 928: Dừng ở lớp đã đóng giữ Dừng, không chuyển Chờ xếp lớp');
select is((pg_temp.e('GD928-DUNG-KHONG-LOP')).status_code, 'DUNG', 'Mig 928: Dừng không có lớp vẫn nạp được, tình trạng Dừng');
select is(pg_temp.n(format('select count(*) from app.enrollment_stop s join app.enrollment e on e.id = s.enrollment_id where e.legacy_ref in (%L, %L) and s.status_code = ''DA_DUYET''',
                           'GD928-DUNG-DONG', 'GD928-DUNG-KHONG-LOP')), 2::bigint, 'Mig 928: mỗi ghi danh Dừng không lớp có phiếu dừng Đã duyệt');
select is(pg_temp.n(format('select count(*) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.legacy_ref like %L', 'GD928-DUNG%')),
          0::bigint, 'Mig 928: ghi danh Dừng không có dòng xếp lớp');
select is((pg_temp.e('GD928-DUNG-DONG')).order_line_id, null, 'Mig 928: ghi danh Dừng ở lớp đóng không sinh đơn đầu kỳ dù file còn học phí dư');
select is(app.enrollment_hours_balance((pg_temp.e('GD928-DUNG-DONG')).id), 0::numeric, 'Mig 928: Dừng ở lớp đóng ghi sổ 0 giờ (trước đây giữ 18 giờ của file)');
select ok(pg_temp.line((select j from gd), 2, 'warnings') like '%Cần xem: ghi danh Dừng còn giờ%', 'Mig 928: file còn giờ thì cảnh báo Cần xem như 922');
-- Bị chặn
select is((pg_temp.e('GD928-HOC-DONG')).status_code, 'CHO_XEP_LOP', 'Mig 928 chặn: Đang học ở lớp đã đóng vẫn về Chờ xếp lớp (luật mig 812)');
select is(pg_temp.line((select j from gd), 5, 'error_code'), 'HMT_NAP_LOP_CHUA_CO', 'Mig 928 chặn: Đang học không có lớp vẫn báo thiếu lớp');
select is(pg_temp.line((select j from gd), 6, 'status'), 'HOP_LE', 'Mig 947: Dừng không lớp thiếu ngày dừng vẫn nạp');

-- ================= Mig 928 nhánh dòng trùng: sửa ghi danh đã nạp nhầm Chờ xếp lớp =================
-- Dựng trạng thái cũ (như nạp 16.2): ghi danh Chờ xếp lớp ở lớp đóng, còn 18 giờ, có đơn đầu kỳ.
create temp table cu (j jsonb);
grant all on cu to public;
insert into cu select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD928-CU-1","ma_lop_cu":"L928-DONG","tinh_trang_moi":"Chờ xếp lớp","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000","ngay_dung":"","ly_do_dung":""}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD928-CU-2","hoc_sinh_ma_cu":"HS928-2","ma_lop_cu":"L928-DONG","tinh_trang_moi":"Chờ xếp lớp","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000","ngay_dung":"","ly_do_dung":""}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD928-CU-3","ma_lop_cu":"L928-DONG","tinh_trang_moi":"Chờ xếp lớp","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000","ngay_dung":"","ly_do_dung":""}')),
  true, 'cu.csv');
select is((select j ->> 'imported' from cu), '3', 'Nền: 3 ghi danh Chờ xếp lớp có đơn đầu kỳ');
-- GD928-CU-2 đã có giờ phát sinh (điều chỉnh) → không đủ điều kiện.
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, reason_code, note)
  select id, branch_id, 'DIEU_CHINH', 1, 'KHAC', 'Giả' from app.enrollment where legacy_ref = 'GD928-CU-2'$$);

create function pg_temp.lai(p_file text) returns jsonb language sql as $$
  select app.import_training_records('GHI_DANH', jsonb_build_array(
    pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD928-CU-1","ma_lop_cu":"L928-DONG","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}'),
    pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD928-CU-2","hoc_sinh_ma_cu":"HS928-2","ma_lop_cu":"L928-DONG","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}'),
    pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD928-CU-3","ma_lop_cu":"L928-DONG","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000","ngay_dung":""}')),
    true, p_file) $$;
grant execute on function pg_temp.lai(text) to public;

-- Chặn: không phải staging thì không sửa, chỉ Cần xem.
create temp table lai1 (j jsonb);
grant all on lai1 to public;
insert into lai1 select pg_temp.lai('lai1.csv');
select ok(pg_temp.line((select j from lai1), 2, 'warnings') like '%Cần xem: file là Dừng%không phải staging%', 'Mig 928 chặn: ngoài staging chỉ cảnh báo Cần xem');
select is((pg_temp.e('GD928-CU-1')).status_code, 'CHO_XEP_LOP', 'Mig 928 chặn: ngoài staging ghi danh giữ Chờ xếp lớp');

-- Staging: nạp lại file.
select pg_temp.sudo($$insert into app.deployment_env (env_code) values ('STAGING')$$);
create temp table lai2 (j jsonb);
grant all on lai2 to public;
insert into lai2 select pg_temp.lai('lai2.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'duplicates') from lai2), '0/3', 'Mig 928: nạp lại, ba dòng vẫn đếm Trùng');
select ok(pg_temp.line((select j from lai2), 2, 'warnings') like '%Đã sửa: Chờ xếp lớp → Dừng%', 'Mig 928: đủ điều kiện thì cảnh báo Đã sửa');
select is((pg_temp.e('GD928-CU-1')).status_code, 'DUNG', 'Mig 928: ghi danh nạp nhầm Chờ xếp lớp chuyển Dừng');
select is(app.enrollment_hours_balance((pg_temp.e('GD928-CU-1')).id), 0::numeric, 'Mig 928: giờ còn lại về 0');
select is((select status_code from app.sales_order where id = (pg_temp.e('GD928-CU-1')).order_id), 'HUY', 'Mig 928: đơn đầu kỳ của ghi danh bị huỷ');
select is(pg_temp.n(format('select count(*) from app.enrollment_stop s join app.enrollment e on e.id = s.enrollment_id where e.legacy_ref = %L and s.status_code = ''DA_DUYET''', 'GD928-CU-1')),
          1::bigint, 'Mig 928: có phiếu dừng Đã duyệt');
-- Chặn: có giờ phát sinh. Dòng file thiếu ngày dừng: mig 947 nay được sửa.
select ok(pg_temp.line((select j from lai2), 3, 'warnings') like '%Cần xem: file là Dừng%giờ phát sinh%', 'Mig 928 chặn: ghi danh có giờ phát sinh thì Cần xem');
select is((pg_temp.e('GD928-CU-2')).status_code, 'CHO_XEP_LOP', 'Mig 928 chặn: ghi danh có giờ phát sinh không bị sửa');
select ok(pg_temp.line((select j from lai2), 4, 'warnings') like '%Đã sửa: Chờ xếp lớp → Dừng%[DUNG_THIEU_NGAY]%', 'Mig 947: dòng file thiếu ngày dừng vẫn sửa, kèm cảnh báo thiếu ngày');
select is((select status_code from app.sales_order where id = (pg_temp.e('GD928-CU-3')).order_id), 'HUY', 'Mig 947: thiếu ngày dừng vẫn huỷ đơn đầu kỳ khi sửa sang Dừng');
-- Nạp lại lần nữa: ghi danh đã Dừng thì không đụng, không cảnh báo.
create temp table lai3 (j jsonb);
grant all on lai3 to public;
insert into lai3 select pg_temp.lai('lai3.csv');
select is(pg_temp.line((select j from lai3), 2, 'warnings'), '[]', 'Mig 928: nạp lại lần nữa không sửa lại ghi danh đã Dừng');
select is(pg_temp.n(format('select count(*) from app.enrollment_stop s join app.enrollment e on e.id = s.enrollment_id where e.legacy_ref = %L', 'GD928-CU-1')),
          1::bigint, 'Mig 928: không tạo phiếu dừng thứ hai');

select * from finish();
rollback;
