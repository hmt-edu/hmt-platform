-- Mig 1097 (Q-191 cách a 17:33, Q-192 17:43 24/12): nạp Chờ xếp lớp giờ trống, có tiền chưa có giờ, giờ âm; khoá hoàn, dừng, chuyển phí tới khi bấm «Đã kiểm giờ».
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
insert into u (key) values ('admin'), ('gv'), ('ph');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1097.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1097.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'gv' then 'TEACHER' when 'ph' then 'PARENT' else 'ADMIN' end from u;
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

-- Hàm phụ tạo dưới vai chủ (postgres) để security definer ghi được sổ giờ.
reset role;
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
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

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
  pg_temp.gd(8, '{"ma_ghi_danh_cu":"GD1097-RO","hoc_sinh_ma_cu":"HS1097-2","gio_du_kien":"20","gio_da_hoc":"5","gio_con_lai":"15","hoc_phi_con_du_dong":"1500000"}'),
  pg_temp.gd(9, '{"ma_ghi_danh_cu":"GD1097-AM","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-03-02","gio_du_kien":"10","gio_da_hoc":"12","gio_con_lai":"-2"}'),
  pg_temp.gd(10, '{"ma_ghi_danh_cu":"GD1097-AM-TIEN","hoc_sinh_ma_cu":"HS1097-2","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-03-02","gio_du_kien":"10","gio_da_hoc":"13.5","gio_con_lai":"-3.5","hoc_phi_con_du_dong":"500000"}'),
  pg_temp.gd(11, '{"ma_ghi_danh_cu":"GD1097-AM-LECH","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-03-02","gio_du_kien":"10","gio_da_hoc":"12","gio_con_lai":"-1"}'),
  pg_temp.gd(12, '{"ma_ghi_danh_cu":"GD1097-KHONG","hoc_sinh_ma_cu":"HS1097-2","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-03-02","gio_du_kien":"10","gio_da_hoc":"10","gio_con_lai":"0"}')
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

-- ================= L6 (Q-192): giờ âm =================
reset role;
create function pg_temp.fl(p_ref text) returns numeric language sql security definer as
  $$ select k.file_hours_left from app.legacy_enrollment_check k join app.enrollment e on e.id = k.enrollment_id where e.legacy_ref = p_ref $$;
create function pg_temp.bal(p_ref text) returns numeric language sql security definer as
  $$ select app.enrollment_hours_balance(e.id) from app.enrollment e where e.legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.line((select j from gr), 9, 'status'), 'HOP_LE', 'Q-192: Đang học giờ còn lại âm nạp được (trước đây LỖI HMT_NAP_GIO_AM)');
select is(pg_temp.bal('GD1097-AM'), 0::numeric, 'Q-192: giờ âm thì sổ giờ ghi 0');
select is(pg_temp.unknown('GD1097-AM'), true, 'Q-192: giờ âm bật cờ «Cần kiểm giờ»');
select is(pg_temp.fl('GD1097-AM'), -2::numeric, 'Q-192: giữ số giờ âm của file ở dòng đối chiếu');
select ok(pg_temp.line((select j from gr), 9, 'warnings') like '%[GIO_AM]%', 'Q-192: cảnh báo [GIO_AM]');
select is(pg_temp.line((select j from gr), 10, 'status'), 'HOP_LE', 'Q-192: giờ âm còn học phí dư nạp được');
select is((pg_temp.ln('GD1097-AM-TIEN')).quantity, 0::numeric, 'Q-192: giờ âm có tiền: đơn đầu kỳ 0 giờ');
select is((pg_temp.ln('GD1097-AM-TIEN')).opening_amount, 500000::bigint, 'Q-192: đơn đầu kỳ giữ đúng tiền');
select is(pg_temp.fl('GD1097-AM-TIEN'), -3.5::numeric, 'Q-192: giữ số giờ âm có phần lẻ');
select is(pg_temp.line((select j from gr), 11, 'error_code'), 'HMT_NAP_GIO_LECH', 'Chặn: giờ âm mà lệch dự kiến trừ đã học vẫn LỖI R-V2-32 (kiểm trên số của file)');
select is(pg_temp.line((select j from gr), 12, 'status'), 'HOP_LE', 'Giờ còn lại 0: nạp như cũ');
select is(pg_temp.unknown('GD1097-KHONG'), false, 'Giờ còn lại 0: không bật cờ');
select is(pg_temp.fl('GD1097-KHONG'), 0::numeric, 'Giờ còn lại 0: dòng đối chiếu ghi 0');
select is(pg_temp.fl('GD1097-TRONG'), null::numeric, 'Giờ trống: dòng đối chiếu để trống (không số 0 giả)');
select is(pg_temp.fl('GD1097-RO'), 15::numeric, 'Có giờ: dòng đối chiếu ghi đúng số của file');

-- Chỉ nhân viên có quyền duyệt điểm danh đọc dòng đối chiếu (RLS); giáo viên, phụ huynh không đọc được số giờ âm.
create temp table seen (who text, n integer);
grant all on seen to public;
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
insert into seen select 'gv', count(*)::int from app.legacy_enrollment_check where file_hours_left is not null;
select pg_temp.claims(pg_temp.uid('ph'), 'aal1');
insert into seen select 'ph', count(*)::int from app.legacy_enrollment_check where file_hours_left is not null;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into seen select 'admin', count(*)::int from app.legacy_enrollment_check where file_hours_left is not null;
select is((select n from seen where who = 'gv'), 0, 'Chặn: giáo viên không đọc được cột giờ của file');
select is((select n from seen where who = 'ph'), 0, 'Chặn: phụ huynh không đọc được cột giờ của file');
select ok((select n from seen where who = 'admin') > 0, 'Quản trị đọc được để kiểm giờ');

-- ================= Nạp lại không trùng =================
create temp table gr2 (j jsonb);
grant all on gr2 to public;
insert into gr2 select app.import_training_records('GHI_DANH', (select j from rows1097), true, 'gd.csv');
select is(pg_temp.line((select j from gr2), 3, 'status'), 'TRUNG', 'Nạp lại: dòng có tiền chưa có giờ báo trùng');
select is(pg_temp.line((select j from gr2), 2, 'status'), 'TRUNG', 'Nạp lại: dòng giờ trống báo trùng');
select is(pg_temp.line((select j from gr2), 9, 'status'), 'TRUNG', 'Nạp lại: dòng giờ âm báo trùng');
select is(pg_temp.orders((pg_temp.e('GD1097-AM-TIEN')).legacy_ref), 1, 'Nạp lại: giờ âm có tiền không sinh đơn thứ hai');
select is(pg_temp.orders((pg_temp.e('GD1097-TIEN')).legacy_ref), 1, 'Nạp lại: không sinh đơn đầu kỳ thứ hai');
select is((select count(*)::int from app.enrollment where legacy_ref = 'GD1097-TIEN'), 1, 'Nạp lại: không sinh ghi danh thứ hai');

-- ================= L3: ràng buộc dòng đơn =================
reset role;
select is((select pg_get_constraintdef(oid) from pg_constraint where conname = 'sales_order_line_quantity_check'),
  'CHECK (((quantity > (0)::numeric) OR ((quantity = (0)::numeric) AND (opening_amount IS NOT NULL))))',
  'Chặn: chỉ dòng đơn đầu kỳ mới được 0 giờ, dòng bán thường vẫn phải > 0');

-- ================= L4: khoá hoàn, dừng, chuyển phí =================
select throws_like(format($$select app.compute_refund(%L, 'TOAN_BO')$$, (pg_temp.e('GD1097-TIEN')).id), '%Cần kiểm giờ%',
  'Chặn: hoàn học phí ghi danh có tiền chưa có giờ');
select throws_like(format($$select app.compute_stop_balance(%L)$$, (pg_temp.e('GD1097-TIEN')).id), '%Cần kiểm giờ%',
  'Chặn: dừng học, chuyển phí (số dư) ghi danh giờ chưa rõ, không lỗi chia 0');
select lives_ok(format($$select app.compute_stop_balance(%L)$$, (pg_temp.e('GD1097-RO')).id), 'Ghi danh có giờ: số dư tính như cũ');

-- ================= L5, L7: Điều chỉnh giờ không tắt cờ; «Đã kiểm giờ» =================
-- Mã ghi danh tra dưới vai chủ, để bài chặn quyền đúng là chặn ở hàm (không phải người gọi không thấy ghi danh).
create function pg_temp.eid(p_ref text) returns uuid language sql security definer as $$ select id from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.kiem(p_ref text, p_note text) returns jsonb language sql as
  $$ select app.mark_enrollment_hours_checked(pg_temp.eid(p_ref), p_note) $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.adjust('GD1097-TIEN', -1);
select is(pg_temp.unknown('GD1097-TIEN'), true, 'Điều chỉnh giờ: không tự tắt cờ');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select throws_like($$select pg_temp.kiem('GD1097-TIEN', 'thử')$$, '%quyền%', 'Chặn: giáo viên không bấm «Đã kiểm giờ» được');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select throws_like($$select pg_temp.kiem('GD1097-TIEN', '  ')$$, '%ghi chú%', 'Chặn: «Đã kiểm giờ» cần ghi chú');
select throws_like($$select pg_temp.kiem('GD1097-TIEN', 'đã đối')$$, '%chưa dương%',
  'Chặn: giờ đầu kỳ sau điều chỉnh không dương mà có đơn đầu kỳ: chưa chia được, phải sửa tiền hoặc giờ trước');
reset role;
select is(pg_temp.unknown('GD1097-TIEN'), true, 'Bị chặn: cờ giữ nguyên');
select pg_temp.adjust('GD1097-TIEN', 31);
select is(pg_temp.unknown('GD1097-TIEN'), true, 'Cộng tạm giờ: cờ vẫn bật, vẫn khoá hoàn');
select throws_like(format($$select app.compute_refund(%L, 'TOAN_BO')$$, (pg_temp.e('GD1097-TIEN')).id), '%Cần kiểm giờ%',
  'Chặn: cộng tạm giờ chưa mở khoá hoàn phí');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((pg_temp.kiem('GD1097-TIEN', 'Đã đối giờ với sổ cơ sở') ->> 'opening_hours_checked')::numeric, 30::numeric,
  'Đã kiểm giờ: chốt giờ đầu kỳ = đầu kỳ (0) + điều chỉnh (-1 + 31) = 30');
select throws_like($$select pg_temp.kiem('GD1097-TIEN', 'lần hai')$$, '%không có dấu%', 'Chặn: bấm «Đã kiểm giờ» lần hai');
reset role;
select is(pg_temp.unknown('GD1097-TIEN'), false, 'Đã kiểm giờ: tắt cờ');
select is((select hours_checked_note from app.legacy_enrollment_check k join app.enrollment e on e.id = k.enrollment_id where e.legacy_ref = 'GD1097-TIEN'),
  'Đã đối giờ với sổ cơ sở', 'Đã kiểm giờ: ghi chú, người, lúc kiểm được lưu');
select ok((select hours_checked_by is not null and hours_checked_at is not null from app.legacy_enrollment_check k join app.enrollment e on e.id = k.enrollment_id where e.legacy_ref = 'GD1097-TIEN'),
  'Đã kiểm giờ: có người và lúc kiểm');
select is((pg_temp.ln('GD1097-TIEN')).quantity, 30::numeric, 'Dòng đơn đầu kỳ nhận giờ đã chốt (30)');
select is((pg_temp.ln('GD1097-TIEN')).opening_amount, 3000000::bigint, 'Tiền đầu kỳ giữ nguyên');

-- L8: Dừng học và Hoàn toàn bộ ra cùng một số trên cùng ghi danh (cùng cơ số giờ đầu kỳ đã chốt).
create temp table hai (stop_amt bigint, stop_net numeric, refund_base bigint, refund_net numeric);
grant all on hai to public;
insert into hai select (app.compute_stop_balance(e.id) ->> 'balance_amount')::bigint, (app.compute_stop_balance(e.id) ->> 'unit_price_net')::numeric,
                       (app.compute_refund(e.id, 'TOAN_BO') ->> 'base_amount')::bigint, (app.compute_refund(e.id, 'TOAN_BO') ->> 'unit_price_net')::numeric
  from app.enrollment e where e.legacy_ref = 'GD1097-TIEN';
select is((select stop_net from hai), 100000::numeric, 'Dừng học: đơn giá đầu kỳ = tiền ÷ giờ đã chốt (3.000.000 ÷ 30)');
select is((select stop_amt from hai), 3000000::bigint, 'Dừng học: giờ có từ Điều chỉnh giờ quy ra tiền (trước mig 1097 ra 0)');
select is((select stop_amt from hai), (select refund_base from hai), 'Dừng học và Hoàn toàn bộ ra cùng một số');
select is(round((select refund_net from hai), 2), (select stop_net from hai), 'Hai đường cùng đơn giá');

-- Giờ trống không đơn: bấm «Đã kiểm giờ» tắt cờ, không có dòng đơn để ghi.
select pg_temp.adjust('GD1097-TRONG', 10);
select is(pg_temp.unknown('GD1097-TRONG'), true, 'Giờ trống: Điều chỉnh giờ không tắt cờ');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.kiem('GD1097-TRONG', 'Đã xếp lớp, cộng giờ gói') ->> 'order_line_quantity', null, 'Không có đơn đầu kỳ: không ghi dòng đơn');
reset role;
select is(pg_temp.unknown('GD1097-TRONG'), false, 'Giờ trống không đơn: «Đã kiểm giờ» tắt cờ');

select * from finish();
rollback;
