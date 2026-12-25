-- Q-199 (anh OK 16:50 25/12, Chat 17:07): ghi danh lớp riêng lệch giờ hai file vẫn nạp, gắn dấu «Cần kiểm giờ» dù giờ còn lại DƯƠNG (cột
-- gio_chua_ro = «Có», mig 1069, 1097). Bài chỉ kiểm hàm có sẵn trên main, không thêm migration: dấu bật, sổ giờ giữ đúng số file, Hoàn phí,
-- Dừng học, Chuyển phí bị khoá tới khi bấm «Đã kiểm». Dựng chép từ bài 1097; dữ liệu giả, mã lớp giả 9Z99.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1199.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1199.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1199-1","ho_ten":"Phụ huynh giả","sdt":"0900119901","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1199-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0900119901","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1199-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0900119901","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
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
         (select code from app.catalog_item where catalog_code = 'HOURS_ADJUST_REASON' and is_active order by sort_order limit 1), 'Thử Q-199'
    from app.enrollment e where e.legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Lớp nền đang chạy (Chờ xếp lớp nạp vào mã lớp này nhưng chưa có dòng xếp lớp).
select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z99-CHAY', 'loai_lop', 'Lớp riêng',
  'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
  'so_buoi', '20', 'so_buoi_da_hoc', '0', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp nền nạp được');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS1199-1', 'ma_lop_cu', '9Z99-CHAY', 'tinh_trang_moi', 'Chờ xếp lớp',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '', 'gio_da_hoc', '', 'gio_con_lai', '', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on all functions in schema pg_temp to public;
create temp table gr (j jsonb);
grant all on gr to public;
insert into gr select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD1199-DUONG","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-03-02","gio_du_kien":"20","gio_da_hoc":"5","gio_con_lai":"15","hoc_phi_con_du_dong":"1500000","gio_chua_ro":"Có"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD1199-THUONG","hoc_sinh_ma_cu":"HS1199-2","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-03-02","gio_du_kien":"20","gio_da_hoc":"5","gio_con_lai":"15","hoc_phi_con_du_dong":"1500000"}')
), true, 'gd.csv');

-- ================= Nạp: dấu bật, giữ giờ dương =================
select is(pg_temp.line((select j from gr), 2, 'status'), 'HOP_LE', 'Q-199: giờ dương có gio_chua_ro = «Có» vẫn nạp được');
select is(pg_temp.unknown('GD1199-DUONG'), true, 'Q-199: giờ dương có gio_chua_ro = «Có» bật dấu «Cần kiểm giờ»');
select is(pg_temp.unknown('GD1199-THUONG'), false, 'Ghi danh cùng số giờ, không có gio_chua_ro: không bật dấu');
reset role;
select is(app.enrollment_hours_balance((pg_temp.e('GD1199-DUONG')).id), 15::numeric, 'Q-199: sổ giờ giữ đúng 15 giờ của file (không đưa về 0)');
select is((select k.file_hours_left from app.legacy_enrollment_check k where k.enrollment_id = (pg_temp.e('GD1199-DUONG')).id), 15::numeric,
          'Q-199: dòng đối chiếu giữ giờ còn lại dương của file');

-- ================= Khoá Hoàn phí, Dừng học, Chuyển phí khi giờ dương =================
select throws_like(format($$select app.compute_refund(%L, 'TOAN_BO')$$, (pg_temp.e('GD1199-DUONG')).id), '%Cần kiểm giờ%',
  'Chặn: Hoàn phí ghi danh giờ dương còn dấu «Cần kiểm giờ»');
select throws_like(format($$select app.compute_stop_balance(%L)$$, (pg_temp.e('GD1199-DUONG')).id), '%Cần kiểm giờ%',
  'Chặn: Dừng học (số dư) ghi danh giờ dương còn dấu');
select throws_like(format($$select app.compute_fee_transfer(%L)$$, (pg_temp.e('GD1199-DUONG')).id), '%Cần kiểm giờ%',
  'Chặn: Chuyển phí ghi danh giờ dương còn dấu');
select lives_ok(format($$select app.compute_stop_balance(%L)$$, (pg_temp.e('GD1199-THUONG')).id), 'Ghi danh không dấu: Dừng học tính như cũ');
select lives_ok(format($$select app.compute_refund(%L, 'TOAN_BO')$$, (pg_temp.e('GD1199-THUONG')).id), 'Ghi danh không dấu: Hoàn phí tính như cũ');

-- ================= Điều chỉnh giờ không gỡ dấu; «Đã kiểm» gỡ dấu, mở khoá =================
select pg_temp.adjust('GD1199-DUONG', 1);
select is(pg_temp.unknown('GD1199-DUONG'), true, 'Điều chỉnh giờ không gỡ dấu (mig 1097)');
create function pg_temp.eid(p_ref text) returns uuid language sql security definer as $$ select id from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.kiem(p_ref text, p_note text) returns jsonb language sql as
  $$ select app.mark_enrollment_hours_checked(pg_temp.eid(p_ref), p_note) $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select lives_ok($$select pg_temp.kiem('GD1199-DUONG', 'Đã đối giờ hai file')$$, 'Quản trị bấm «Đã kiểm» ghi danh giờ dương được');
reset role;
select is(pg_temp.unknown('GD1199-DUONG'), false, '«Đã kiểm»: gỡ dấu');
select is(app.enrollment_hours_balance((pg_temp.e('GD1199-DUONG')).id), 16::numeric, '«Đã kiểm»: sổ giờ giữ nguyên (15 + điều chỉnh 1)');
select lives_ok(format($$select app.compute_refund(%L, 'TOAN_BO')$$, (pg_temp.e('GD1199-DUONG')).id), 'Đã kiểm: Hoàn phí mở khoá');
select lives_ok(format($$select app.compute_stop_balance(%L)$$, (pg_temp.e('GD1199-DUONG')).id), 'Đã kiểm: Dừng học mở khoá');

select * from finish();
rollback;
