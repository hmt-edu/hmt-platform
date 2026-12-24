-- Mig 1069 (Chat chốt 08:26 24/12): lớp đã kết thúc chưa rõ số buổi đã học, ghi danh giờ chưa rõ; khoá hoàn phí tới khi Điều chỉnh giờ.
-- Dữ liệu giả, mã lớp giả 9Z69.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1069.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1069.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1069-1","ho_ten":"Phụ huynh giả","sdt":"0900106901","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1069-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0900106901","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1069-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0900106901","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');

create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp riêng', 'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
    'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Kết thúc', 'co_so', 'CS5', 'so_buoi', '0', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627') || p_over $$;
create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.unknown(p_ref text) returns boolean language sql security definer as
  $$ select k.hours_unknown from app.legacy_enrollment_check k join app.enrollment e on e.id = k.enrollment_id where e.legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Lớp (L1) =================
create temp table lr (j jsonb);
grant all on lr to public;
insert into lr select app.import_training_records('LOP', jsonb_build_array(
  pg_temp.lop(2, '9Z69-TRONG', '{"so_buoi_da_hoc":""}'),
  pg_temp.lop(3, '9Z69-CO', '{"so_buoi_da_hoc":"0","so_buoi_chua_ro":"Có"}'),
  pg_temp.lop(4, '9Z69-RO'),
  pg_temp.lop(5, '9Z69-KHONG', '{"so_buoi_da_hoc":"0"}'),
  pg_temp.lop(6, '9Z69-CHAY', '{"tinh_trang":"Đang chạy","so_buoi":"0","so_buoi_da_hoc":""}')
), true, 'lop.csv');

select is(pg_temp.line((select j from lr), 2, 'status'), 'HOP_LE', 'Lớp riêng Kết thúc, ô số buổi đã học trống: nạp được (trước đây LỖI)');
select is((pg_temp.c('9Z69-TRONG')).legacy_sessions_unknown, true, 'Bật cờ chưa rõ số buổi đã học');
select is((pg_temp.c('9Z69-TRONG')).legacy_sessions_done, 0, 'Cột số buổi đã học giữ 0 (cờ riêng, không để trống)');
select is((pg_temp.c('9Z69-TRONG')).total_sessions, 0, 'Tổng số buổi đúng file (0), không lấy số giả');
select is((pg_temp.c('9Z69-TRONG')).status_code, 'DA_DONG', 'Vẫn ở Đã đóng như mig 966');
select ok(pg_temp.line((select j from lr), 2, 'warnings') like '%[SO_BUOI_CHUA_RO]%', 'Cảnh báo [SO_BUOI_CHUA_RO]');
select is((pg_temp.c('9Z69-CO')).legacy_sessions_unknown, true, 'Bộ gom đánh dấu so_buoi_chua_ro = Có: bật cờ');
select is((pg_temp.c('9Z69-RO')).legacy_sessions_unknown, false, 'File có số buổi đã học: không bật cờ');
select is((pg_temp.c('9Z69-RO')).total_sessions, 20, 'File có số: tổng số buổi như cũ');
select is(pg_temp.line((select j from lr), 5, 'error_code'), 'HMT_NAP_SO_SAI', 'Chặn: ghi rõ 0 buổi đã học (không đánh dấu chưa rõ) vẫn LỖI như mig 966');
select is(pg_temp.line((select j from lr), 6, 'error_code'), 'HMT_NAP_SO_SAI', 'Chặn: lớp đang chạy không dùng cờ, so_buoi 0 vẫn LỖI');
select is((app.get_class_record((pg_temp.c('9Z69-TRONG')).id) ->> 'legacy_sessions_unknown'), 'true', 'Hồ sơ lớp trả cờ để màn hiện «Chưa rõ số buổi đã học»');
select is((app.get_class_record((pg_temp.c('9Z69-RO')).id) ->> 'legacy_sessions_unknown'), 'false', 'Lớp có số: cờ tắt');
reset role;
select is((select pg_get_constraintdef(oid) from pg_constraint where conname = 'class_total_sessions_check'),
  'CHECK (((total_sessions > 0) OR legacy_sessions_unknown))', 'Chặn: chỉ lớp có cờ mới được tổng số buổi 0');
set local role authenticated;

-- ================= Ghi danh (L2) =================
create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS1069-1', 'ma_lop_cu', '9Z69-TRONG', 'tinh_trang_moi', 'Dừng', 'ngay_dung', '2026-05-15',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '0', 'gio_da_hoc', '0', 'gio_con_lai', '0',
    'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on all functions in schema pg_temp to public;
create temp table gr (j jsonb);
grant all on gr to public;
insert into gr select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD1069-CR","gio_chua_ro":"Có"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD1069-RO","hoc_sinh_ma_cu":"HS1069-2"}')
), true, 'gd.csv');
select is(pg_temp.line((select j from gr), 2, 'status'), 'HOP_LE', 'Ghi danh giờ chưa rõ nạp được');
select is(pg_temp.unknown('GD1069-CR'), true, 'Dòng đối chiếu ghi cờ giờ chưa rõ');
select is(pg_temp.unknown('GD1069-RO'), false, 'Không có cột gio_chua_ro: cờ tắt');

-- ================= Hoàn phí (L3) và Điều chỉnh giờ (L4) =================
reset role;
select throws_like(format($$select app.compute_refund(%L, 'TOAN_BO')$$, (pg_temp.e('GD1069-CR')).id), '%Cần kiểm giờ%',
  'Chặn: giờ chưa rõ thì không tính tiền hoàn (xem trước, tạo phiếu, thực hiện cùng đi qua hàm này)');
select throws_like(format($$select app.compute_refund(%L, 'TOAN_BO')$$, (pg_temp.e('GD1069-RO')).id), '%không có dòng đơn%',
  'Ghi danh không có cờ: qua bước khoá, tới luật cũ (thiếu dòng đơn)');
insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, reason_code, note)
select e.id, e.branch_id, 'DIEU_CHINH', 1, (select code from app.catalog_item where catalog_code = 'HOURS_ADJUST_REASON' and is_active order by sort_order limit 1), 'Thử 1069'
  from app.enrollment e where e.legacy_ref = 'GD1069-CR';
-- Mig 1097 (Chat 17:45): Điều chỉnh giờ không tự tắt cờ nữa; cờ tắt khi bấm «Đã kiểm giờ».
select is(pg_temp.unknown('GD1069-CR'), true, 'Mig 1097: Điều chỉnh giờ KHÔNG tự tắt cờ (cộng tạm khi chưa kiểm xong)');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select lives_ok(format($$select app.mark_enrollment_hours_checked(%L, 'Đã đối giờ với sổ cơ sở')$$, (pg_temp.e('GD1069-CR')).id),
  'Mig 1097: bấm «Đã kiểm giờ»');
reset role;
select is(pg_temp.unknown('GD1069-CR'), false, 'Đã kiểm giờ: cờ tắt');
select throws_like(format($$select app.compute_refund(%L, 'TOAN_BO')$$, (pg_temp.e('GD1069-CR')).id), '%không có dòng đơn%',
  'Sau «Đã kiểm giờ»: hết khoá, hoàn phí theo luật cũ');

select * from finish();
rollback;
