-- Migration 922 (16.4): nạp ghi danh «Dừng» kèm phiếu dừng đã duyệt, không giữ giờ, không đơn đầu kỳ; đối soát so_ghi_danh_dung, so_ghi_danh_bao_luu. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap922.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap922.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH922-1","ho_ten":"Phụ huynh giả","sdt":"0900922001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS922-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900922001","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS922-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900922001","khoi":"7","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L922-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"},
 {"row":3,"ma_lop_cu":"L922-DONG","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đã đóng","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"0","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '1', 'Lớp nền: lớp mở nạp, lớp đóng không nạp');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS922-1', 'ma_lop_cu', 'L922-A', 'tinh_trang_moi', 'Dừng', 'ngay_vao_lop', '2026-08-01',
    'ngay_dung', '2026-11-20', 'ly_do_dung', 'Khó khăn tài chính',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '30', 'gio_con_lai', '0', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on function pg_temp.gd(integer, jsonb) to public;
create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD922-DUNG"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD922-CON","hoc_sinh_ma_cu":"HS922-2","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000","ly_do_dung":""}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD922-THIEU-NGAY","ngay_dung":""}'),
  pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD922-NGAY-SAI","ngay_dung":"20/11/2026"}'),
  pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD922-LY-DO-SAI","ly_do_dung":"Lý do giả không có"}'),
  pg_temp.gd(7, '{"ma_ghi_danh_cu":"GD922-TRUOC-VAO","ngay_dung":"2026-07-01"}'),
  pg_temp.gd(8, '{"ma_ghi_danh_cu":"GD922-HOC","tinh_trang_moi":"Đang học","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000","ngay_dung":"","ly_do_dung":""}'),
  pg_temp.gd(9, '{"ma_ghi_danh_cu":"GD922-BL","tinh_trang_moi":"Bảo lưu","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000","ngay_dung":"","ly_do_dung":"","bao_luu_den":"2027-03-01"}')),
  true, 'gd.csv');

select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from gd), '5/3', 'Ghi danh: 5 nạp (3 Dừng gồm 1 thiếu ngày dừng (mig 947), 1 Đang học, 1 Bảo lưu), 3 lỗi cột dừng học');

-- ================= Luật 922: ghi danh Dừng có phiếu dừng đã duyệt =================
select is((select s.status_code || '|' || s.reason_code || '|' || s.note || '|' || s.legacy_stop_date::text from app.enrollment_stop s
            join app.enrollment e on e.id = s.enrollment_id where e.legacy_ref = 'GD922-DUNG'),
          'DA_DUYET|TAI_CHINH|Nạp dữ liệu cũ|2026-11-20', 'Đúng: Dừng tạo phiếu dừng đã duyệt, lý do theo danh mục, ghi chú, ngày dừng cũ');
select is((select s.hours_left + s.hours_paid_left + s.hours_cancelled + s.unit_price_net + s.balance_amount from app.enrollment_stop s
            join app.enrollment e on e.id = s.enrollment_id where e.legacy_ref = 'GD922-DUNG'), 0::numeric, 'Đúng: phiếu dừng nạp không tự xử tiền, giờ (số liệu 0)');
select is((select manager_by::text || accountant_by::text from app.enrollment_stop s join app.enrollment e on e.id = s.enrollment_id where e.legacy_ref = 'GD922-DUNG'),
          null, 'Đúng: phiếu dừng nạp không ghi người duyệt (dữ liệu cũ)');
select is((select status_code from app.enrollment where legacy_ref = 'GD922-DUNG'), 'DUNG', 'Đúng: ghi danh ở tình trạng Dừng');
-- Mig 997: lớp còn chạy, Dừng đủ ngày vào và ngày dừng thì có MỘT dòng xếp lớp đã đóng (không có dòng đang mở).
select is((select string_agg(ec.start_date::text || '..' || ec.end_date::text || '|' || ec.end_reason, ',') from app.enrollment_class ec
             join app.enrollment e on e.id = ec.enrollment_id where e.legacy_ref = 'GD922-DUNG'), '2026-08-01..2026-11-20|DUNG',
          'Đúng: ghi danh Dừng chỉ có dòng xếp lớp đã đóng tới ngày dừng (mig 997)');

-- ================= Luật 922: ghi danh Dừng không giữ giờ, không đơn đầu kỳ =================
select is(app.enrollment_hours_balance((select id from app.enrollment where legacy_ref = 'GD922-CON')), 0::numeric,
          'Đúng: ghi danh Dừng còn giờ ở file vẫn ghi sổ 0 giờ');
select is((select order_line_id from app.enrollment where legacy_ref = 'GD922-CON'), null, 'Đúng: ghi danh Dừng không sinh đơn đầu kỳ dù file còn học phí dư');
select ok(pg_temp.line((select j from gd), 3, 'warnings') like '%Cần xem: ghi danh Dừng còn giờ%', 'Cần xem: file còn giờ cho dòng Dừng thì cảnh báo');
select ok(pg_temp.line((select j from gd), 3, 'warnings') like '%Cần xem: ghi danh Dừng còn học phí dư%', 'Cần xem: file còn học phí dư cho dòng Dừng thì cảnh báo, không tự xử tiền');
select is((select s.reason_code from app.enrollment_stop s join app.enrollment e on e.id = s.enrollment_id where e.legacy_ref = 'GD922-CON'), 'KHAC',
          'Đúng: thiếu lý do dừng thì ghi «Lý do khác»');
select ok(pg_temp.line((select j from gd), 3, 'warnings') like '%Thiếu lý do dừng%', 'Đúng: thiếu lý do dừng có cảnh báo');
select is((select legacy_stop_date::text from app.enrollment_stop s join app.enrollment e on e.id = s.enrollment_id where e.legacy_ref = 'GD922-HOC'), null,
          'Đúng: ghi danh Đang học không có phiếu dừng');
select ok((select order_line_id from app.enrollment where legacy_ref = 'GD922-HOC') is not null, 'Đúng: ghi danh Đang học vẫn sinh đơn đầu kỳ như cũ');

-- ================= Luật 922: cột dừng học bị chặn =================
-- Mig 947 (Chat 15:25 22/12): ngày dừng không còn bắt buộc; thiếu thì vẫn nạp, cảnh báo [DUNG_THIEU_NGAY].
select is(pg_temp.line((select j from gd), 4, 'status'), 'HOP_LE', 'Mig 947: Dừng thiếu ngay_dung vẫn nạp');
select is(pg_temp.line((select j from gd), 5, 'error_code'), 'HMT_NAP_NGAY_SAI', 'Chặn: ngay_dung sai dạng');
select is(pg_temp.line((select j from gd), 6, 'error_code'), 'HMT_NAP_LY_DO_DUNG_SAI', 'Chặn: ly_do_dung không có trong danh mục');
select is(pg_temp.line((select j from gd), 7, 'error_code'), 'HMT_NAP_NGAY_SAI', 'Chặn: ngày dừng trước ngày vào lớp');
select is((select count(*)::int from app.enrollment where legacy_ref like 'GD922-%' and legacy_ref in ('GD922-NGAY-SAI', 'GD922-LY-DO-SAI', 'GD922-TRUOC-VAO')),
          0, 'Dòng Lỗi không tạo ghi danh, không tạo phiếu dừng');

-- ================= Luật 922: đối soát hai chỉ số mới =================
create temp table rc (j jsonb);
grant all on rc to public;
insert into rc select app.import_reconcile('[
 {"co_so":"CS5","chi_so":"so_ghi_danh_dung","don_vi":"ban_ghi","gia_tri":"3"},
 {"co_so":"CS5","chi_so":"so_ghi_danh_bao_luu","don_vi":"ban_ghi","gia_tri":"2"},
 {"co_so":"CS5","chi_so":"so_ghi_danh_dung","don_vi":"gio","gia_tri":"2"}]'::jsonb);
select is((select r ->> 'result' from rc, jsonb_array_elements(rc.j -> 'rows') with ordinality x(r, k) where k = 1), 'KHOP', 'Đúng: so_ghi_danh_dung khớp số ghi danh Dừng có mã cũ');
select is((select (r ->> 'result') || '|' || (r ->> 'diff') from rc, jsonb_array_elements(rc.j -> 'rows') with ordinality x(r, k) where k = 2), 'LECH|-1',
          'Đúng: so_ghi_danh_bao_luu đếm ghi danh Bảo lưu có mã cũ (hệ thống 1, file 2: lệch)');
select is((select r ->> 'result' from rc, jsonb_array_elements(rc.j -> 'rows') with ordinality x(r, k) where k = 3), 'SAI', 'Chặn: sai đơn vị của chỉ số mới là SAI');

-- Không in dữ liệu cá nhân trong kết quả.
select ok((select j::text from gd) not like '%Em Giả%', 'Kết quả nạp không có họ tên học sinh');

select * from finish();
rollback;
