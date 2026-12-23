-- Code C (migration 813, KHO 3.4): nạp Phụ huynh, Học sinh, Ghi danh, Số dư theo luật hiện hành (anh chốt 08/12/2026). Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap813.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap813.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n813' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Ngày chốt riêng của CS5 (ghi đè theo cơ sở, mig 812).
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Phụ huynh: email =================
create temp table ph (j jsonb);
grant all on ph to public;
insert into ph select app.import_records('PHU_HUYNH', '[
 {"row":2,"ma_cu":"PH813-1","ho_ten":"Phụ huynh giả một","sdt":"0900813001","email":"Ph.Mot@Vi-Du.example","co_so":"CS5"},
 {"row":3,"ma_cu":"PH813-2","ho_ten":"Phụ huynh giả hai","sdt":"0900813002","email":"khong-phai-email","co_so":"CS5"}]'::jsonb, true, 'ph.csv');
select is((select email from app.parent where legacy_ref = 'PH813-1'), 'ph.mot@vi-du.example', 'Email phụ huynh nạp được, lưu chữ thường (mig 709)');
select is(pg_temp.line((select j from ph), 3, 'status'), 'LOI', 'Chặn: email phụ huynh sai định dạng');

-- ================= Học sinh: chỉ năm sinh; nối em của cơ hội =================
-- Cơ hội nạp trước (phụ huynh mới từ SĐT), có em «Em Giả Nối» năm sinh 2013.
select is((select app.import_records('CO_HOI', jsonb_build_array(jsonb_build_object('row', 2, 'ma_cu', '0900813009', 'ngay_tao', '2026-09-15',
  'ho_ten_ph', 'Phụ huynh giả cơ hội', 'sdt_ph', '0900813009', 'danh_sach_em', 'Em Giả Nối', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
  'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n813',
  'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2')), true, 'ch.csv') ->> 'imported'), '1', 'Cơ hội nền nạp được');
create temp table hs (j jsonb);
grant all on hs to public;
insert into hs select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS813-1","ho_ten":"Em Giả Năm","ngay_sinh":"2014","sdt_ph":"0900813001","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS813-2","ho_ten":"Em Giả Nối","ngay_sinh":"2013-03-03","sdt_ph":"0900813009","khoi":"7","co_so":"CS5"},
 {"row":4,"ma_cu":"HS813-3","ho_ten":"Em Giả Sai","ngay_sinh":"03/2013","sdt_ph":"0900813001","khoi":"7","co_so":"CS5"}]'::jsonb, true, 'hs.csv');
select is((select birth_year::text || '/' || coalesce(birth_date::text, 'trống') from app.student where legacy_ref = 'HS813-1'), '2014/trống',
          'Chỉ có năm sinh: vẫn nạp, ngày sinh trống (anh chốt 08/12)');
select is(pg_temp.line((select j from hs), 2, 'warnings')::jsonb ->> 0, 'Chỉ có năm sinh: thiếu ngày sinh, bổ sung sau ở hồ sơ học sinh.', 'Đánh dấu thiếu ngày sinh bằng cảnh báo');
select is(pg_temp.line((select j from hs), 4, 'status'), 'LOI', 'Chặn: ngày sinh sai dạng (không phải yyyy-mm-dd hay yyyy)');
select is((select count(*)::int from app.prospect_student ps join app.student s on s.id = ps.student_id where s.legacy_ref = 'HS813-2'), 1,
          'Em của cơ hội được nối với hồ sơ học sinh vừa nạp (cùng phụ huynh, tên, năm sinh)');
select is((select count(*)::int from app.prospect_student ps join app.student s on s.id = ps.student_id where s.legacy_ref = 'HS813-1'), 0,
          'Học sinh không có em trùng thì không nối gì');

-- ================= Ghi danh =================
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L813-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"},
 {"row":3,"ma_lop_cu":"L813-DONG","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đã đóng","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"0","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv') ->> 'imported'),
          '1', 'Lớp nền: lớp mở nạp, lớp đóng không nạp');
create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS813-1', 'ma_lop_cu', 'L813-A', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on function pg_temp.gd(integer, jsonb) to public;
create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD813-1"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD813-2","gio_du_kien":"10","gio_da_hoc":"0","gio_con_lai":"10"}'),
  pg_temp.gd(4, '{"hoc_sinh_ma_cu":"HS813-2","tinh_trang_moi":"Đã xếp lớp","ngay_vao_lop":""}'),
  pg_temp.gd(5, '{"hoc_sinh_ma_cu":"HS813-2","ma_lop_cu":"L813-DONG","ma_ghi_danh_cu":"GD813-DONG"}'),
  pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD813-BL","tinh_trang_moi":"Bảo lưu","bao_luu_den":"2027-06-30"}'),
  pg_temp.gd(7, '{"ma_ghi_danh_cu":"GD813-BL2","tinh_trang_moi":"Bảo lưu"}'),
  pg_temp.gd(8, '{"ma_lop_cu":"L813-CHUA-CO","ma_ghi_danh_cu":"GD813-X"}')), true, 'gd.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') || '/' || (j ->> 'deferred') from gd), '6/0/1', 'Ghi danh: 6 nạp, lớp chưa từng nạp là Hoãn');
select is((select count(*)::int from app.enrollment where legacy_ref in ('GD813-1', 'GD813-2')), 2,
          'Hai ghi danh của một em trong cùng lớp nạp đủ nhờ mã ghi danh cũ (R-GIO-04), không bị coi là trùng');
select is((select status_code from app.enrollment where legacy_ref = 'HS813-2|L813-A'), 'DA_XEP_LOP', '«Đã xếp lớp» giữ Đã xếp lớp (R-GD-05)');
select is((select ec.start_date from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.legacy_ref = 'HS813-2|L813-A'),
          '2027-01-04'::date, 'Đã xếp lớp chưa có ngày vào lớp: dòng xếp lớp từ ngày chốt của cơ sở');
select is((select status_code from app.enrollment where legacy_ref = 'GD813-DONG'), 'CHO_XEP_LOP', 'Em còn giờ ở lớp đóng: ghi danh Chờ xếp lớp (anh chốt 08/12)');
select is((select count(*)::int from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.legacy_ref = 'GD813-DONG'), 0,
          'Ghi danh của lớp đóng không có dòng xếp lớp');
select is((select app.enrollment_hours_balance(id) from app.enrollment where legacy_ref = 'GD813-DONG'), 18.00::numeric, 'Ghi danh của lớp đóng vẫn giữ giờ còn lại');
select is((select h.status_code || '/' || h.end_date::text || '/' || h.start_date::text from app.enrollment_hold h join app.enrollment e on e.id = h.enrollment_id
            where e.legacy_ref = 'GD813-BL'), 'DANG_BAO_LUU/2027-06-30/2027-01-04', 'Bảo lưu có hạn: tạo bảo lưu đang chạy, từ ngày chốt đến bao_luu_den (R-GD-09)');
select is((select count(*)::int from app.enrollment_hold h join app.enrollment e on e.id = h.enrollment_id where e.legacy_ref = 'GD813-BL2'), 0,
          'Bảo lưu thiếu hạn: không tạo bảo lưu');
select ok(pg_temp.line((select j from gd), 7, 'warnings') like '%Bảo lưu chưa có hạn%', 'Bảo lưu thiếu hạn: cảnh báo lập phiếu tay');
select is((select l.entry_date from app.hour_ledger l join app.enrollment e on e.id = l.enrollment_id where e.legacy_ref = 'GD813-1' and l.entry_type = 'DAU_KY'),
          '2027-01-04'::date, 'Dòng Số dư đầu kỳ mang ngày chốt RIÊNG của cơ sở');

-- ================= Số dư: ngày chốt theo cơ sở =================
select is((select app.import_training_records('SO_DU', '[{"row":2,"hoc_sinh_ma_cu":"HS813-1","cong_no_phai_thu_dong":"150000","tien_thu_thua_dong":"0"}]'::jsonb, true, 'sd.csv') ->> 'imported'),
          '1', 'Số dư nạp được');
select is((select entry_date from app.customer_balance_entry where legacy_ref = 'HS813-1'), '2027-01-04'::date, 'Số dư: ngày chốt trống thì theo cơ sở của học sinh');

select * from finish();
rollback;
