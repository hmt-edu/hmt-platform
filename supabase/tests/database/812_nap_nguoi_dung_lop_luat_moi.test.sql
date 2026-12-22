-- Code C (migration 812, KHO 3.3): nạp Người dùng và Lớp theo luật hiện hành (anh chốt 08/12/2026). Dữ liệu giả.
-- Luật: tên đăng nhập cùng dạng ràng buộc DB; không nạp ADMIN; mã nhân viên cũ; nhiều cơ sở liệt kê; ngày chốt theo cơ sở; không nạp lớp đóng;
-- tinh_trang chuẩn; lớp riêng CB/NC (mig 771); hình thức học (mig 574); buổi đầu không trước khai giảng (R-LOP-13); ghép giáo viên theo mã cũ.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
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
insert into u (key) values ('admin'), ('gv1'), ('moi1'), ('moi2');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email, encrypted_password) select id, 'authenticated', 'authenticated', key || '@nap812.hoamatoan.invalid', 'băm-giả' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap812.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u where key in ('admin', 'gv1');
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'TEACHER' end from u where key in ('admin', 'gv1');
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'GVCU-812' where id = (select id from pg_temp.u where key = 'gv1')$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Người dùng =================
create temp table ur (r jsonb);
grant all on ur to public;
insert into ur select app.import_users_resolve('[
 {"row":2,"username":"zz.mot","ho_ten":"Người Giả Một","ma_nv":"NV-CU-1","vai_tro":"TEACHER","co_so_truy_cap":"CS1, CS5, CS3"},
 {"row":3,"username":"9zz.hai","ho_ten":"Người Giả Hai","vai_tro":"SALES","co_so_truy_cap":"CS1"},
 {"row":4,"username":"zz.aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","ho_ten":"Người Giả Ba","vai_tro":"SALES","co_so_truy_cap":"CS1"},
 {"row":5,"username":"zz.bon","ho_ten":"Người Giả Bốn","vai_tro":"ADMIN","co_so_truy_cap":"CS1"},
 {"row":6,"username":"zz.nam","ho_ten":"Người Giả Năm","ma_nv":"NV-CU-1","vai_tro":"SALES","co_so_truy_cap":"CS1"},
 {"row":7,"username":"zz.sau","ho_ten":"Người Giả Sáu","ma_nv":"GVCU-812","vai_tro":"SALES","co_so_truy_cap":"CS1"}]'::jsonb);
select is(pg_temp.line((select r from ur), 2, 'status'), 'HOP_LE', 'Dòng đúng hợp lệ');
select is(pg_temp.line((select r from ur), 3, 'status'), 'LOI', 'Chặn: tên đăng nhập bắt đầu bằng số (cùng dạng ràng buộc DB, mig 074)');
select is(pg_temp.line((select r from ur), 4, 'status'), 'LOI', 'Chặn: tên đăng nhập dài quá 40 ký tự');
select is(pg_temp.line((select r from ur), 5, 'message'), 'Không nạp vai trò Quản trị từ file; Admin tạo tay ở màn Người dùng.', 'Chặn: không nạp vai trò ADMIN từ file');
select is(pg_temp.line((select r from ur), 6, 'message'), 'Mã nhân viên cũ (ma_nv) trùng với một dòng trước trong file.', 'Chặn: mã nhân viên cũ trùng trong file');
select is(pg_temp.line((select r from ur), 7, 'message'), 'Mã nhân viên cũ (ma_nv) đã gắn cho tài khoản khác.', 'Chặn: mã nhân viên cũ đã có người dùng');
select is((select r -> 'rows' -> 0 -> 'warnings' ->> 0 from ur), 'Có nhiều cơ sở (CS1, CS5, CS3): cơ sở chính CS1; Admin gán tay các cơ sở còn lại (CS5, CS3).',
          'Nhiều cơ sở: cơ sở đầu là chính, liệt kê các cơ sở còn lại để Admin gán tay');
select is((select r -> 'rows' -> 0 -> 'resolved' ->> 'legacy_staff_code' from ur), 'NV-CU-1', 'Kết quả kiểm mang mã nhân viên cũ cho bước tạo');
-- Dòng Admin đã có tài khoản vẫn ra Trùng (không phải lỗi).
select pg_temp.sudo($$update app.user_account set username = 'zz.admin' where id = (select id from pg_temp.u where key = 'admin')$$);
select is((select app.import_users_resolve('[{"row":2,"username":"zz.admin","ho_ten":"Quản trị giả","vai_tro":"ADMIN","co_so_truy_cap":"CS1"}]') -> 'rows' -> 0 ->> 'status'),
          'TRUNG', 'Dòng ADMIN đã có tài khoản: Trùng, không báo lỗi');
-- Tạo tài khoản: lưu mã nhân viên cũ; legacy_ref vẫn là tên đăng nhập cũ.
select is(pg_temp.err(format($$select app.import_user_create(%L, %L)$$, pg_temp.uid('moi1'), (select (r -> 'rows' -> 0 -> 'resolved')::text from ur))), null, 'Tạo tài khoản giáo viên');
select is((select legacy_ref || '/' || legacy_staff_code from app.user_account where id = pg_temp.uid('moi1')), 'zz.mot/NV-CU-1', 'Lưu tên đăng nhập cũ ở legacy_ref, mã nhân viên cũ ở legacy_staff_code');
select is(pg_temp.err(format($$select app.import_user_create(%L, %L)$$, pg_temp.uid('moi2'),
          '{"username":"zz.moi2","display_name":"Giả","email":"zz.moi2@nap812.hoamatoan.invalid","branch_code":"CS1","role":"ADMIN"}')),
          'HMT_NAP_KHONG_NAP_ADMIN', 'Chặn cả ở bước tạo: không tạo tài khoản ADMIN từ file');

-- ================= Lớp =================
create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp chung', 'mon', 'Toán', 'khoi', '4', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
    'ngay_khai_giang', '2026-07-18', 'tinh_trang', 'Đang chạy', 'co_so', 'CS1', 'phan_loai', 'CB', 'trinh_do', 'A', 'so_buoi', '4', 'nam_hoc', '2627') || p_over $$;
grant execute on function pg_temp.lop(integer, text, jsonb) to public;
-- Ngày chốt riêng cho CS1 (ghi đè theo cơ sở): thứ Hai 04/01/2027.
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS1'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);
create temp table lr (j jsonb);
grant all on lr to public;
insert into lr select app.import_training_records('LOP', jsonb_build_array(
  pg_temp.lop(2, 'L812-MO', '{"tinh_trang":"Hoạt động","ma_gv":"GVCU-812"}'),
  pg_temp.lop(3, 'L812-DONG', '{"tinh_trang":"Đã đóng","so_buoi":"0"}'),
  pg_temp.lop(4, 'L812-LA', '{"tinh_trang":"Tạm ngưng"}'),
  pg_temp.lop(5, 'L812-LR-NC', '{"loai_lop":"Lớp riêng","phan_loai":"NC","trinh_do":""}'),
  pg_temp.lop(6, 'L812-LR', '{"loai_lop":"Lớp riêng","phan_loai":"","trinh_do":""}'),
  pg_temp.lop(7, 'L812-ONL', '{"hinh_thuc":"Online"}'),
  pg_temp.lop(8, 'L812-HT-SAI', '{"hinh_thuc":"Qua thư"}'),
  pg_temp.lop(9, 'L812-MUON', '{"ngay_khai_giang":"2027-02-01"}')), true, 'lop.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from lr), '5/3', 'Lớp: 5 nạp, 3 lỗi (lớp đóng, tình trạng lạ, hình thức sai)');
select is(pg_temp.line((select j from lr), 2, 'status'), 'HOP_LE', '«Hoạt động» là lớp mở (không còn bị hiểu là đóng)');
select is((select status_code from app.class where legacy_ref = 'L812-MO'), 'DA_DUYET', 'Lớp mở nạp ở Đã duyệt');
select is(pg_temp.line((select j from lr), 3, 'error_code'), 'HMT_NAP_LOP_DONG', 'Chặn: không nạp lớp đóng (anh chốt 08/12)');
select is((select count(*)::int from app.class where legacy_ref = 'L812-DONG'), 0, 'Lớp đóng không có trong hệ thống');
select is(pg_temp.line((select j from lr), 4, 'error_code'), 'HMT_NAP_TINH_TRANG_SAI', 'Chặn: tình trạng ngoài giá trị chuẩn');
select is((select private_type_code from app.class where legacy_ref = 'L812-LR-NC'), 'NC', 'Lớp riêng nhận Nâng cao từ phan_loai (mig 771)');
select is((select private_type_code from app.class where legacy_ref = 'L812-LR'), 'CB', 'Lớp riêng không ghi phan_loai: Cơ bản');
select is(pg_temp.line((select j from lr), 6, 'warnings')::jsonb ->> 0, 'Lớp riêng chưa ghi phan_loai: đặt Cơ bản.', 'Có cảnh báo khi tự đặt Cơ bản');
select is((select delivery_mode_code from app.class where legacy_ref = 'L812-ONL'), 'ONL', 'Hình thức học Online lấy từ cột hinh_thuc');
select is((select delivery_mode_code from app.class where legacy_ref = 'L812-MO'), 'OFF', 'Không ghi hinh_thuc: Offline');
select is(pg_temp.line((select j from lr), 8, 'error_code'), 'HMT_NAP_HINH_THUC_SAI', 'Chặn: hình thức học không có trong danh mục');
select is((select min(s.session_date) from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L812-MO'), '2027-01-04'::date,
          'Buổi đầu từ ngày chốt RIÊNG của cơ sở (ghi đè theo cơ sở)');
select is((select min(s.session_date) from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L812-MUON'), '2027-02-01'::date,
          'Lớp khai giảng sau ngày chốt: buổi đầu là ngày khai giảng, không bị chặn (R-LOP-13)');
select is((select count(distinct s.teacher_id)::int from app.class_session s join app.class c on c.id = s.class_id
            where c.legacy_ref = 'L812-MO' and s.teacher_id = pg_temp.uid('gv1')), 1, 'Giáo viên ghép theo mã nhân viên cũ (legacy_staff_code)');

select * from finish();
rollback;
