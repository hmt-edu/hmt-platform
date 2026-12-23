-- Migration 985 (LUAT-DOI 1.6): đối soát từng dòng thêm phụ huynh, số dư, trường mới của học sinh và ghi danh; gộp cặp Đại/Hình;
-- đếm bản ghi không có mã cũ. Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

-- ================= Nền: tài khoản, dữ liệu nạp giả =================
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap985.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap985.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'sale5' then 'SALES' else 'ADMIN' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2026-10-31', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);
select pg_temp.sudo($$delete from app.deployment_env$$);
select pg_temp.sudo($$insert into app.deployment_env (env_code) values ('STAGING')$$);

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH985-1","ho_ten":"Phụ huynh giả","sdt":"0900985001","sdt_2":"0900985009",
  "ho_ten_2":"Người thân giả","dia_chi":"Số 1 Phố Giả","email":"PH985@vi-du.invalid","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Nền: phụ huynh giả nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS985-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-03-04","gioi_tinh":"Nữ","truong":"Trường Mẫu Một","ghi_chu":"Năm sinh ước theo khối, cần xác nhận","sdt_ph":"0900985001","co_so":"CS5"},
 {"row":3,"ma_cu":"HS985-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-05-06","sdt_ph":"0900985001","co_so":"CS5"},
 {"row":4,"ma_cu":"HS985-3","ho_ten":"Em Giả Ba","ngay_sinh":"2011-07-08","sdt_ph":"0900985001","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '3', 'Nền: ba học sinh giả nạp được');
create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp chung', 'mon', 'Đại số', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
    'ngay_khai_giang', '2026-07-18', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5', 'phan_loai', 'CB', 'trinh_do', 'A', 'so_buoi', '10', 'nam_hoc', '2627') || p_over $$;
grant execute on all functions in schema pg_temp to public;
select is((select app.import_training_records('LOP', jsonb_build_array(
  pg_temp.lop(2, '9Z85-Đ', '{"ten_nhom":"9Z85"}'),
  pg_temp.lop(3, '9Z85-H', '{"ten_nhom":"9Z85","mon":"Hình học","lich_hoc":"Thứ 5 (18h00-20h00)"}')), true, 'lop.csv')
          ->> 'imported'), '2', 'Nền: lớp Đại và lớp Hình cùng nhóm nạp được');
select is((select app.import_training_records('GHI_DANH', '[
 {"row":2,"ma_ghi_danh_cu":"GD985-1","hoc_sinh_ma_cu":"HS985-1","ma_lop_cu":"9Z85-Đ","ma_lop_cu_2":"9Z85-H","tinh_trang_moi":"Đang học",
  "ngay_vao_lop":"2026-08-01","thoi_luong_buoi":"1.75","gio_da_hoc_cu":"3","gio_du_kien":"35","gio_da_hoc":"14","gio_con_lai":"21","hoc_phi_con_du_dong":"2100001"},
 {"row":3,"ma_ghi_danh_cu":"GD985-2","hoc_sinh_ma_cu":"HS985-2","ma_lop_cu":"9Z85-Đ","tinh_trang_moi":"Dừng","ngay_vao_lop":"2026-08-01",
  "ngay_dung":"2026-11-20","ly_do_dung":"","thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"30","gio_con_lai":"0","hoc_phi_con_du_dong":"0"},
 {"row":4,"ma_ghi_danh_cu":"GD985-3","hoc_sinh_ma_cu":"HS985-3","ma_lop_cu":"9Z85-Đ","tinh_trang_moi":"Bảo lưu","ngay_vao_lop":"2026-08-01",
  "bao_luu_tu":"2026-11-01","bao_luu_den":"2027-01-31","thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}]'::jsonb,
  true, 'gd.csv') ->> 'imported'), '3', 'Nền: ghi danh cặp Đại/Hình, Dừng, Bảo lưu nạp được');
select is((select app.import_training_records('SO_DU', '[
 {"row":2,"hoc_sinh_ma_cu":"HS985-1","cong_no_phai_thu_dong":"500000","tien_thu_thua_dong":"0","ngay_chot":"2026-10-31"},
 {"row":3,"hoc_sinh_ma_cu":"HS985-2","cong_no_phai_thu_dong":"0","tien_thu_thua_dong":"250000"}]'::jsonb, true, 'sd.csv')
          ->> 'imported'), '2', 'Nền: số dư giả nạp được');

create temp table fp (kind text, j jsonb);
grant all on fp to public;
create function pg_temp.h(p_kind text, p_ref text, p_field text, p_canon text) returns boolean language sql stable as $$
  select (r -> 'h' -> p_field) ? app.legacy_hash('muoi-thu-0985-abcdef', p_field, p_canon)
    from fp, jsonb_array_elements(fp.j -> 'rows') r
   where fp.kind = p_kind and r ->> 'ref' = app.legacy_hash('muoi-thu-0985-abcdef', 'ref', p_ref) $$;
create function pg_temp.trong(p_kind text, p_ref text, p_field text) returns boolean language sql stable as $$
  select (r -> 'h' -> p_field) = '[]'::jsonb
    from fp, jsonb_array_elements(fp.j -> 'rows') r
   where fp.kind = p_kind and r ->> 'ref' = app.legacy_hash('muoi-thu-0985-abcdef', 'ref', p_ref) $$;
create function pg_temp.co(p_kind text, p_ref text) returns boolean language sql stable as $$
  select exists (select from fp, jsonb_array_elements(fp.j -> 'rows') r
                  where fp.kind = p_kind and r ->> 'ref' = app.legacy_hash('muoi-thu-0985-abcdef', 'ref', p_ref)) $$;
grant execute on all functions in schema pg_temp to public;
insert into fp select k, app.legacy_row_fingerprints(k, 'CS5', 'muoi-thu-0985-abcdef')
  from unnest(array['phu_huynh', 'hoc_sinh', 'ghi_danh', 'so_du']) k;

-- ================= Luật (1): học sinh thêm ngày sinh, giới tính, trường, ghi chú =================
select ok(pg_temp.h('hoc_sinh', 'HS985-1', 'ngay_sinh', '2011-03-04'), 'Học sinh: mã băm ngày sinh đủ ngày');
select ok(not pg_temp.h('hoc_sinh', 'HS985-1', 'ngay_sinh', '2011-03-05'), 'Chặn khớp sai: ngày sinh khác không khớp');
select ok(pg_temp.h('hoc_sinh', 'HS985-1', 'gioi_tinh', 'nu'), 'Học sinh: giới tính Nữ khớp chữ «Nữ» và mã NU');
select ok(pg_temp.h('hoc_sinh', 'HS985-1', 'truong', 'trường mẫu một'), 'Học sinh: trường giữ dấu');
select ok(pg_temp.h('hoc_sinh', 'HS985-1', 'ghi_chu', 'năm sinh ước theo khối, cần xác nhận'), 'Học sinh: ghi chú (nhóm năm sinh ước)');
select ok(pg_temp.trong('hoc_sinh', 'HS985-2', 'gioi_tinh'), 'Học sinh: giới tính trống thì mảng rỗng');

-- ================= Luật (2): ghi danh gộp cặp Đại/Hình về mã gốc, cộng giờ và tiền =================
select ok(pg_temp.co('ghi_danh', 'GD985-1'), 'Ghi danh cặp Đại/Hình: một dòng theo mã gốc của file');
select ok(not pg_temp.co('ghi_danh', 'GD985-1#DAI') and not pg_temp.co('ghi_danh', 'GD985-1#HINH'),
          'Ghi danh cặp Đại/Hình: không còn dòng riêng cho từng nửa');
select ok(pg_temp.h('ghi_danh', 'GD985-1', 'gio_con_lai', '21'), 'Ghi danh cặp: giờ còn lại cộng hai nửa bằng file');
select ok(pg_temp.h('ghi_danh', 'GD985-1', 'gio_du_kien', '35'), 'Ghi danh cặp: giờ dự kiến cộng hai nửa bằng file');
select ok(pg_temp.h('ghi_danh', 'GD985-1', 'gio_da_hoc', '14'), 'Ghi danh cặp: giờ đã học cộng hai nửa bằng file');
select ok(pg_temp.h('ghi_danh', 'GD985-1', 'gio_da_hoc_cu', '3'), 'Ghi danh cặp: giờ đã học cũ cộng hai nửa bằng file');
select ok(pg_temp.h('ghi_danh', 'GD985-1', 'so_du', '2100001'), 'Ghi danh cặp: học phí còn dư cộng hai nửa bằng file');
select ok(pg_temp.h('ghi_danh', 'GD985-1', 'ma_lop_cu', app.legacy_canon('chu', '9Z85-Đ')), 'Ghi danh cặp: ma_lop_cu là lớp nửa Đại');
select ok(pg_temp.h('ghi_danh', 'GD985-1', 'ma_lop_cu_2', app.legacy_canon('chu', '9Z85-H')), 'Ghi danh cặp: ma_lop_cu_2 là lớp nửa Hình');
select ok(pg_temp.trong('ghi_danh', 'GD985-2', 'ma_lop_cu_2'), 'Ghi danh một lớp: ma_lop_cu_2 rỗng');
select ok(pg_temp.h('ghi_danh', 'GD985-2', 'ngay_dung', '2026-11-20'), 'Ghi danh Dừng: ngày dừng');
select ok(pg_temp.h('ghi_danh', 'GD985-2', 'ly_do_dung', 'khac'), 'Ghi danh Dừng thiếu lý do: «Lý do khác» như hàm nạp');
select ok(pg_temp.h('ghi_danh', 'GD985-2', 'mon', 'dai'), 'Ghi danh: môn theo danh mục');
select ok(pg_temp.h('ghi_danh', 'GD985-3', 'bao_luu_tu', '2026-11-01'), 'Ghi danh Bảo lưu: ngày bắt đầu bảo lưu');
select ok(pg_temp.h('ghi_danh', 'GD985-3', 'bao_luu_den', '2027-01-31'), 'Ghi danh Bảo lưu: ngày hết bảo lưu');
select ok(pg_temp.trong('ghi_danh', 'GD985-2', 'bao_luu_den'), 'Ghi danh không bảo lưu: ngày bảo lưu rỗng');
-- Chat 23:18: ghi danh Dừng có cột giờ riêng lấy từ dòng đối chiếu; ghi danh không Dừng thì rỗng.
select ok(pg_temp.h('ghi_danh', 'GD985-2', 'gio_con_lai_dung', '0'), 'Ghi danh Dừng: giờ còn lại theo dòng đối chiếu');
select ok(pg_temp.trong('ghi_danh', 'GD985-1', 'gio_con_lai_dung'), 'Ghi danh không Dừng: cột giờ Dừng rỗng');
-- Chat 22:51: nửa Hình so riêng tình trạng và ngày vào lớp.
select ok(pg_temp.h('ghi_danh', 'GD985-1', 'trang_thai_2', 'dang_hoc'), 'Ghi danh cặp: tình trạng nửa Hình');
select ok(pg_temp.h('ghi_danh', 'GD985-1', 'ngay_vao_lop_2', '2026-08-01'), 'Ghi danh cặp: ngày vào lớp nửa Hình');
select ok(pg_temp.trong('ghi_danh', 'GD985-2', 'trang_thai_2') and pg_temp.trong('ghi_danh', 'GD985-2', 'ngay_vao_lop_2'),
          'Ghi danh một lớp: trường nửa Hình rỗng');
select pg_temp.sudo($s$update app.enrollment set start_date = date '2026-08-08' where legacy_ref = 'GD985-1#HINH'$s$);
insert into fp select 'ghi_danh_sau', app.legacy_row_fingerprints('ghi_danh', 'CS5', 'muoi-thu-0985-abcdef');
select ok(pg_temp.h('ghi_danh_sau', 'GD985-1', 'ngay_vao_lop', '2026-08-01')
          and pg_temp.h('ghi_danh_sau', 'GD985-1', 'ngay_vao_lop_2', '2026-08-08')
          and not pg_temp.h('ghi_danh_sau', 'GD985-1', 'ngay_vao_lop_2', '2026-08-01'),
          'Chặn khớp sai: nửa Hình khác ngày vào lớp thì chỉ ngay_vao_lop_2 đổi, script ra LỆCH');

-- ================= Luật (3): phụ huynh =================
select ok(pg_temp.h('phu_huynh', 'PH985-1', 'ho_ten', 'phụ huynh giả'), 'Phụ huynh: họ tên giữ dấu');
select ok(pg_temp.h('phu_huynh', 'PH985-1', 'sdt', '0900985001'), 'Phụ huynh: SĐT chính');
select ok(pg_temp.h('phu_huynh', 'PH985-1', 'sdt_2', '0900985009'), 'Phụ huynh: SĐT thứ hai');
select ok(not pg_temp.h('phu_huynh', 'PH985-1', 'sdt', '0900985009'), 'Chặn khớp sai: SĐT thứ hai không khớp ô SĐT chính');
select ok(pg_temp.h('phu_huynh', 'PH985-1', 'ho_ten_2', 'người thân giả'), 'Phụ huynh: người thân');
select ok(pg_temp.h('phu_huynh', 'PH985-1', 'dia_chi', 'số 1 phố giả'), 'Phụ huynh: địa chỉ');
select ok(pg_temp.h('phu_huynh', 'PH985-1', 'email', 'ph985@vi-du.invalid'), 'Phụ huynh: email chữ thường');
select ok(pg_temp.h('phu_huynh', 'PH985-1', 'co_so', 'cs5'), 'Phụ huynh: cơ sở');

-- ================= Luật (4): số dư theo mã HS cũ =================
select ok(pg_temp.h('so_du', 'HS985-1', 'cong_no', '500000'), 'Số dư: công nợ trả số dương như file');
select ok(pg_temp.h('so_du', 'HS985-1', 'thu_thua', '0'), 'Số dư: không có thu thừa thì 0');
select ok(pg_temp.h('so_du', 'HS985-1', 'ngay_chot', '2026-10-31'), 'Số dư: ngày chốt');
select ok(pg_temp.h('so_du', 'HS985-2', 'thu_thua', '250000') and pg_temp.h('so_du', 'HS985-2', 'cong_no', '0'),
          'Số dư: thu thừa, không có công nợ thì 0');
select ok(not pg_temp.co('so_du', 'HS985-3'), 'Số dư: em không có dòng số dư thì không có dòng đối soát');

select ok(not exists (select from fp where j::text ~* '(Em Gi|Phụ huynh|0900985|HS985|PH985|GD985|9Z85|500000|2100001|vi-du|Phố)'),
          'Chặn lộ dữ liệu: kết quả không chứa tên, SĐT, mã cũ, tiền, email hay địa chỉ gốc');

-- ================= Luật (5): đếm bản ghi không có mã cũ =================
select is((app.legacy_rows_without_ref('CS5') ->> 'ghi_danh')::int,
          (select count(*)::int from app.enrollment e join app.branch b on b.id = e.branch_id where b.code = 'CS5' and e.legacy_ref is null),
          'Đếm ghi danh không có mã cũ đúng số bản ghi');
select ok(app.legacy_rows_without_ref('CS5') ?& array['phu_huynh', 'hoc_sinh', 'lop', 'ghi_danh', 'co_hoi', 'so_du', 'doanh_so'],
          'Đếm không có mã cũ: đủ bảy bảng');
select is((app.legacy_rows_without_ref('CS5') ->> 'phu_huynh')::int,
          (select count(*)::int from app.parent p join app.branch b on b.id = p.branch_id where b.code = 'CS5' and p.legacy_ref is null),
          'Đếm phụ huynh không có mã cũ đúng số bản ghi (hồ sơ ngoài file nạp)');
select is((app.legacy_rows_without_ref('CS5') ->> 'so_du')::int, 0, 'Đếm số dư không có mã cũ: dòng nạp đều có mã cũ');

-- ================= Luật chặn =================
select is(pg_temp.err($$select app.legacy_row_fingerprints('khong_co', 'CS5', 'muoi-thu-0985-abcdef')$$), 'HMT_NAP_LOAI_SAI', 'Chặn: loại không có');
select is(pg_temp.err($$select app.legacy_rows_without_ref('CS99')$$), 'HMT_KHONG_TIM_THAY', 'Chặn: đếm không mã cũ với cơ sở không có');
select pg_temp.claims(pg_temp.uid('sale5'), 'aal1');
select is(pg_temp.err($$select app.legacy_row_fingerprints('phu_huynh', 'CS5', 'muoi-thu-0985-abcdef')$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn: người không phải Admin không xuất mã băm phụ huynh');
select is(pg_temp.err($$select app.legacy_rows_without_ref('CS5')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: người không phải Admin không đếm');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select pg_temp.sudo($$delete from app.deployment_env$$);
select is(pg_temp.err($$select app.legacy_rows_without_ref('CS5')$$), 'HMT_DOI_SOAT_CHUA_BAT', 'Chặn: đếm không mã cũ ngoài staging khi tham số tắt');
-- throws_ok chạy bằng vai hiện tại (authenticated); pg_temp.err là security definer nên không dùng ở đây.
select throws_ok($$select app.legacy_fp_so_du(null, 'muoi-thu-0985-abcdef', null, 1)$$, '42501', null,
                 'Chặn: hàm con không gọi thẳng được');

select * from finish();
rollback;
