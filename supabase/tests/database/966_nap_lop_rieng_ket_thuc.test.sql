-- Mig 966 (Chat 22/12, OK a–d): nạp LỚP RIÊNG đã kết thúc ở Đã đóng; ghi danh Dừng / Hoàn thành; sổ giờ 0, không đơn đầu kỳ; dòng xếp lớp đã đóng
-- khi biết ngày ra lớp. Dữ liệu giả, mã lớp giả 9Z66.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap966.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap966.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH966-1","ho_ten":"Phụ huynh giả","sdt":"0900966001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS966-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0900966001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS966-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0900966001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');

create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp riêng', 'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
    'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Kết thúc', 'co_so', 'CS5', 'so_buoi', '0', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627') || p_over $$;
create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Lớp =================
create temp table lr (j jsonb);
grant all on lr to public;
insert into lr select app.import_training_records('LOP', jsonb_build_array(
  pg_temp.lop(2, '9Z66-A', '{"ngay_ket_thuc":"2026-06-30"}'),
  pg_temp.lop(3, '9Z66-B', '{"tinh_trang":"Đã đóng","lich_hoc":""}'),
  pg_temp.lop(4, '9Z66-C', '{"loai_lop":"Lớp chung","phan_loai":"CB","trinh_do":"A"}'),
  pg_temp.lop(5, '9Z66-D', '{"tinh_trang":"Huỷ"}'),
  pg_temp.lop(6, '9Z66-E', '{"so_buoi_da_hoc":"0"}'),
  pg_temp.lop(7, '9Z66-F', '{"tinh_trang":"Đang chạy","so_buoi":"0"}')
), true, 'lop.csv');

select is(pg_temp.line((select j from lr), 2, 'status'), 'HOP_LE', 'Lớp riêng «Kết thúc» nạp được');
select is((pg_temp.c('9Z66-A')).status_code, 'DA_DONG', 'Lớp riêng «Kết thúc» ở Đã đóng');
select is((pg_temp.c('9Z66-A')).expected_end_date, '2026-06-30'::date, 'Ngày kết thúc lớp ghi vào ngày kết thúc dự kiến');
select is((pg_temp.c('9Z66-A')).legacy_sessions_done, 20, 'Số buổi đã học giữ theo file');
select is(pg_temp.n(format('select count(*) from app.class_session where class_id = %L', (pg_temp.c('9Z66-A')).id)), 0::numeric, 'Lớp đã kết thúc không sinh buổi');
select is(pg_temp.n(format('select count(*) from app.class_slot where class_id = %L', (pg_temp.c('9Z66-A')).id)), 0::numeric, 'Lớp đã kết thúc không có khung giờ');
select is(pg_temp.t(format('select to_status from app.class_event where class_id = %L and event_code = %L', (pg_temp.c('9Z66-A')).id, 'DONG')), 'DA_DONG',
          'Có sự kiện Đóng kèm lý do nạp');
select ok(pg_temp.line((select j from lr), 2, 'warnings') like '%LOP_KET_THUC%', 'Kết quả dòng có cảnh báo [LOP_KET_THUC]');
select is((pg_temp.c('9Z66-B')).status_code, 'DA_DONG', 'Lớp riêng «Đã đóng», không lịch: nạp ở Đã đóng');
select is(pg_temp.line((select j from lr), 4, 'error_code'), 'HMT_NAP_LOP_DONG', 'Lớp CHUNG «Kết thúc»: vẫn không nạp');
select is(pg_temp.line((select j from lr), 5, 'error_code'), 'HMT_NAP_LOP_DONG', 'Lớp riêng «Huỷ»: vẫn không nạp');
select is(pg_temp.line((select j from lr), 6, 'error_code'), 'HMT_NAP_SO_SAI', 'Lớp đã kết thúc không có buổi đã học: lỗi số buổi');
select is(pg_temp.line((select j from lr), 7, 'error_code'), 'HMT_NAP_SO_SAI', 'Lớp đang chạy so_buoi 0: vẫn lỗi như cũ');

-- ================= Ghi danh =================
create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS966-1', 'ma_lop_cu', '9Z66-A', 'tinh_trang_moi', 'Hoàn thành',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '30', 'gio_con_lai', '0',
    'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on all functions in schema pg_temp to public;
create temp table gr (j jsonb);
grant all on gr to public;
insert into gr select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD966-HT"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD966-HTCON","gio_da_hoc":"27","gio_con_lai":"3","hoc_phi_con_du_dong":"300000"}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD966-HTTHIEU","ma_lop_cu":"9Z66-B"}'),
  pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD966-DUNG","tinh_trang_moi":"Dừng","ngay_dung":"2026-05-15","gio_da_hoc":"20","gio_con_lai":"10","hoc_phi_con_du_dong":"500000"}'),
  pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD966-DUNGTHIEU","tinh_trang_moi":"Dừng"}'),
  pg_temp.gd(7, '{"ma_ghi_danh_cu":"GD966-DH","tinh_trang_moi":"Đang học"}'),
  pg_temp.gd(8, '{"ma_ghi_danh_cu":"GD966-SAI","tinh_trang_moi":"Hoàn thành","ngay_dung":"2026-02-01"}')
), true, 'gd.csv');

-- Hoàn thành đủ ngày: dòng xếp lớp đã đóng tới ngày kết thúc lớp.
select is(pg_temp.line((select j from gr), 2, 'status'), 'HOP_LE', 'Hoàn thành vào lớp đã đóng: nạp được');
select is((pg_temp.e('GD966-HT')).status_code, 'HOAN_THANH', 'Tình trạng Hoàn thành');
select is(pg_temp.t(format('select end_date::text || %L || end_reason from app.enrollment_class where enrollment_id = %L', '|', (pg_temp.e('GD966-HT')).id)),
          '2026-06-30|KET_THUC', 'Hoàn thành: ra lớp ngày kết thúc lớp, lý do Kết thúc');

-- Hoàn thành còn giờ, còn tiền ở file: sổ giờ 0, không đơn đầu kỳ, số file ở dòng đối chiếu, «Cần xem».
select is(app.enrollment_hours_balance((pg_temp.e('GD966-HTCON')).id), 0::numeric, 'Hoàn thành còn giờ ở file: sổ giờ 0');
select is(pg_temp.n(format('select count(*) from app.sales_order where is_opening and legacy_ref = %L', 'GD966-HTCON')), 0::numeric, 'Không tạo đơn đầu kỳ');
select is(pg_temp.n(format('select remaining_hours from app.legacy_enrollment_check where enrollment_id = %L', (pg_temp.e('GD966-HTCON')).id)), 3::numeric,
          'Dòng đối chiếu giữ giờ còn lại của file');
select ok(pg_temp.line((select j from gr), 3, 'warnings') like '%Cần xem%còn giờ%' and pg_temp.line((select j from gr), 3, 'warnings') like '%học phí dư%',
          'Còn giờ, còn tiền: cảnh báo Cần xem');

-- Hoàn thành thiếu cả ngày dừng lẫn ngày kết thúc lớp: không tạo dòng xếp lớp, không lấy ngày chốt.
select is(pg_temp.n(format('select count(*) from app.enrollment_class where enrollment_id = %L', (pg_temp.e('GD966-HTTHIEU')).id)), 0::numeric,
          'Hoàn thành thiếu ngày: không có dòng xếp lớp (không đoán ngày chốt)');
select ok(pg_temp.line((select j from gr), 4, 'warnings') like '%HOAN_THANH_THIEU_NGAY%', 'Cảnh báo [HOAN_THANH_THIEU_NGAY]');
select is(pg_temp.t(format('select class_id::text from app.legacy_enrollment_check where enrollment_id = %L', (pg_temp.e('GD966-HTTHIEU')).id)),
          (pg_temp.c('9Z66-B')).id::text, 'Ghi danh vẫn trỏ lớp qua dòng đối chiếu');

-- Dừng có ngày: ra lớp ngày dừng; sổ giờ 0.
select is(pg_temp.t(format('select end_date::text || %L || end_reason from app.enrollment_class where enrollment_id = %L', '|', (pg_temp.e('GD966-DUNG')).id)),
          '2026-05-15|DUNG', 'Dừng: ra lớp ngày dừng, lý do Dừng');
select is(app.enrollment_hours_balance((pg_temp.e('GD966-DUNG')).id), 0::numeric, 'Dừng: sổ giờ 0');
-- Dừng thiếu ngày: không dòng xếp lớp, [DUNG_THIEU_NGAY].
select is(pg_temp.n(format('select count(*) from app.enrollment_class where enrollment_id = %L', (pg_temp.e('GD966-DUNGTHIEU')).id)), 0::numeric,
          'Dừng thiếu ngày: không có dòng xếp lớp');
select ok(pg_temp.line((select j from gr), 6, 'warnings') like '%DUNG_THIEU_NGAY%', 'Cảnh báo [DUNG_THIEU_NGAY]');

-- Chặn: ghi danh khác Dừng / Hoàn thành vào lớp đã đóng; ngày ra trước ngày vào.
select is(pg_temp.line((select j from gr), 7, 'error_code'), 'HMT_NAP_LOP_DA_DONG', 'Đang học vào lớp đã kết thúc: chặn');
select is(pg_temp.line((select j from gr), 8, 'error_code'), 'HMT_NAP_NGAY_SAI', 'Ngày dừng trước ngày vào lớp: chặn');

-- Không lọt vào Sắp hết giờ (nguồn của tái tục), không đếm vào lớp đang chạy.
select is(pg_temp.n(format('select count(*) from app.expiring_enrollment_rows(null, %L) where class_id in (%L, %L)', 'TOAN_HE_THONG',
          (pg_temp.c('9Z66-A')).id, (pg_temp.c('9Z66-B')).id)), 0::numeric, 'Lớp đã kết thúc không có em nào trong Sắp hết giờ');
select is(pg_temp.n(format('select count(*) from app.enrollment_class where class_id in (%L, %L) and end_date is null',
          (pg_temp.c('9Z66-A')).id, (pg_temp.c('9Z66-B')).id)), 0::numeric, 'Không có dòng xếp lớp đang mở ở lớp đã kết thúc (không tính sĩ số, tái tục)');

-- Chạy lại: không đổi.
create temp table gr2 (j jsonb);
grant all on gr2 to public;
insert into gr2 select app.import_training_records('GHI_DANH', jsonb_build_array(pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD966-HT"}')), true, 'gd.csv');
select is(pg_temp.line((select j from gr2), 2, 'status'), 'TRUNG', 'Nạp lại: dòng trùng, không đổi');

select * from finish();
rollback;
