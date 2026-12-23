-- Migration 935 (16.7): đối soát từng dòng bằng mã băm từng trường (app.legacy_row_fingerprints). Dữ liệu giả.
-- Bộ ví dụ chuẩn hoá và mã băm TRÙNG scripts/doi-soat/tung-dong.test.ts: hai phía băm giống nhau.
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

-- ================= Chuẩn hoá và mã băm: cùng bộ ví dụ với Vitest =================
select is(app.legacy_canon('chu', '  Nguyễn   Văn Đức '), 'nguyen van duc', 'Chuẩn hoá chữ: bỏ dấu, chữ thường, gộp khoảng trắng');
select is(app.legacy_canon('sdt', '+84 912 345 678'), '0912345678', 'Chuẩn hoá SĐT: 84… về 0…');
select is(app.legacy_canon('sdt', '912345678'), '0912345678', 'Chuẩn hoá SĐT: thiếu số 0 đầu thì thêm');
select is(app.legacy_canon('ngay', '2026-09-15T00:00'), '2026-09-15', 'Chuẩn hoá ngày: yyyy-mm-dd');
select is(app.legacy_canon('so', '1.500000'), '1.5', 'Chuẩn hoá số: bỏ số 0 thừa');
select is(app.legacy_canon('so', '18,00'), '18', 'Chuẩn hoá số: dấu phẩy thập phân');
select is(app.legacy_canon('so', '1800000'), '1800000', 'Chuẩn hoá số: số nguyên giữ nguyên');
select is(app.legacy_canon('so', '0.1234567'), '0.123457', 'Chuẩn hoá số: làm tròn 6 chữ số lẻ');
select is(app.legacy_canon('so', '-0.0000001'), '0', 'Chuẩn hoá số: âm rất nhỏ làm tròn về 0');
select is(app.legacy_canon('nam', '2014-01-01'), '2014', 'Chuẩn hoá năm: 4 chữ số đầu');
select is(app.legacy_canon('chu', 'Toán'), 'toan', 'Chuẩn hoá chữ: tên môn');
select is(app.legacy_canon('so', 'abc'), 'abc', 'Chuẩn hoá số: không đọc được số thì như chữ');
select is(app.legacy_canon('chu', '   '), null, 'Chuẩn hoá: ô trống là trống');
select is(app.legacy_canon('ten', '  Nguyễn   Văn ĐỨC '), 'nguyễn văn đức', 'Chuẩn hoá họ tên: GIỮ DẤU, chữ thường, gộp khoảng trắng');
select isnt(app.legacy_canon('ten', 'Nguyen Van Duc'), app.legacy_canon('ten', 'Nguyễn Văn Đức'), 'Chặn khớp sai: họ tên sai dấu không trùng');
select is(app.legacy_hash('muoi-thu-0935-abcdef', 'ho_ten', 'nguyễn văn đức'),
          'd8893fd2655bdc9ac78b864c71fbe0c7e5329c24b78304b3b2d682b483dcc8da', 'Mã băm họ tên có dấu trùng mã băm của script TS');
select is(app.legacy_hash('muoi-thu-0935-abcdef', 'ho_ten', 'nguyen van duc'),
          '00f9025c9dd6cf44066b6aa1e7e2e4bdfa2f28637fea9ef6d0f3128c6dd3b762', 'Mã băm trường trùng mã băm của script TS');
select is(app.legacy_hash('muoi-thu-0935-abcdef', 'ref', 'HS935-1'),
          'ac7b280440482add045cc5bdd1b53a0b50eee87652cf9db88c1cf0752fccbdf8', 'Mã băm mã cũ trùng mã băm của script TS');

-- ================= Nền: tài khoản, dữ liệu nạp giả =================
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5'), ('qtcs4');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap935.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap935.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n935' end from u;
update app.user_account set branch_id = (select id from app.branch where code = 'CS4') where id = (select id from u where key = 'qtcs4');
insert into app.user_role (user_id, role_code) select id, case key when 'sale5' then 'SALES' else 'ADMIN' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);
select pg_temp.sudo($$delete from app.deployment_env$$);
select pg_temp.sudo($$insert into app.deployment_env (env_code) values ('STAGING')$$);

-- Mig 952: hàm tính khối mong đợi tạo trước khi đổi vai trò (chủ hàm là vai trò quản trị, gọi được app.student_grade).
create function pg_temp.g(p_year integer) returns text language sql stable security definer as $$
  select app.student_grade(p_year, (select id from app.branch where code = 'CS5'))::text $$;
grant execute on function pg_temp.g(integer) to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH935-1","ho_ten":"Phụ huynh giả","sdt":"0900935001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Nền: phụ huynh giả nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS935-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900935001","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS935-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013","sdt_ph":"0900935001","khoi":"7","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Nền: hai học sinh giả nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L935-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","so_buoi_da_hoc":"4","si_so_toi_da":"12","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '1', 'Nền: lớp giả nạp được');
select is((select app.import_training_records('GHI_DANH', '[
 {"row":2,"ma_ghi_danh_cu":"GD935-1","hoc_sinh_ma_cu":"HS935-1","ma_lop_cu":"L935-A","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-08-01",
  "thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}]'::jsonb, true, 'gd.csv')
          ->> 'imported'), '1', 'Nền: ghi danh giả nạp được');
select is((select app.import_records('CO_HOI', jsonb_build_array(jsonb_build_object('row', 2, 'ma_cu', '0900935002', 'ngay_tao', '2026-09-15',
  'ho_ten_ph', 'Phụ huynh giả hai', 'sdt_ph', '0900935002', 'danh_sach_em', 'Em Ba; Em Bốn', 'nam_sinh', '2013;2015', 'khoi', '7', 'nhu_cau', 'Học Toán',
  'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n935',
  'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2')), true, 'co.csv') ->> 'imported'), '1', 'Nền: cơ hội giả nạp được');

create temp table fp (kind text, j jsonb);
grant all on fp to public;
create function pg_temp.h(p_kind text, p_ref text, p_field text, p_canon text) returns boolean language sql stable as $$
  select (r -> 'h' -> p_field) ? app.legacy_hash('muoi-thu-0935-abcdef', p_field, p_canon)
    from fp, jsonb_array_elements(fp.j -> 'rows') r
   where fp.kind = p_kind and r ->> 'ref' = app.legacy_hash('muoi-thu-0935-abcdef', 'ref', p_ref) $$;
grant execute on all functions in schema pg_temp to public;
insert into fp select k, app.legacy_row_fingerprints(k, 'CS5', 'muoi-thu-0935-abcdef') from unnest(array['hoc_sinh', 'lop', 'ghi_danh', 'co_hoi']) k;

-- ================= Luật: trả mã băm từng trường, không trả giá trị gốc =================
select is((select count(*) from fp, jsonb_array_elements(fp.j -> 'rows') r
            where fp.kind = 'hoc_sinh' and r ->> 'ref' in (app.legacy_hash('muoi-thu-0935-abcdef', 'ref', 'HS935-1'),
                                                        app.legacy_hash('muoi-thu-0935-abcdef', 'ref', 'HS935-2'))), 2::bigint,
          'Đúng: mỗi học sinh nạp một dòng, khoá là mã băm mã cũ');
select ok(pg_temp.h('hoc_sinh', 'HS935-1', 'ho_ten', 'em giả một'), 'Học sinh: mã băm họ tên giữ dấu');
select ok(not pg_temp.h('hoc_sinh', 'HS935-1', 'ho_ten', 'em gia mot'), 'Chặn khớp sai: họ tên bỏ dấu không khớp');
select ok(pg_temp.h('hoc_sinh', 'HS935-1', 'nam_sinh', '2014'), 'Học sinh: mã băm năm sinh');
-- Mig 952: khối của mã băm học sinh là khối tính từ năm sinh (app.student_grade), không phải cột khoi của file.
select ok(pg_temp.h('hoc_sinh', 'HS935-1', 'khoi', pg_temp.g(2014)), 'Học sinh: mã băm khối lấy khối tính từ năm sinh');
select ok(pg_temp.h('hoc_sinh', 'HS935-1', 'sdt_ph', '0900935001'), 'Học sinh: mã băm SĐT phụ huynh');
select ok(pg_temp.h('hoc_sinh', 'HS935-1', 'ten_ph', 'phụ huynh giả'), 'Học sinh: mã băm tên phụ huynh giữ dấu');
select ok(pg_temp.h('hoc_sinh', 'HS935-1', 'co_so', 'cs5'), 'Học sinh: cơ sở khớp theo mã cơ sở');
select ok(pg_temp.h('lop', 'L935-A', 'mon', 'toan'), 'Lớp: môn khớp theo tên danh mục');
select ok(pg_temp.h('lop', 'L935-A', 'khoi', '6'), 'Lớp: khối là số (K06 → 6)');
select ok(pg_temp.h('lop', 'L935-A', 'loai', 'nhom'), 'Lớp: loại lớp chung là nhóm');
select ok(pg_temp.h('lop', 'L935-A', 'phan_loai', 'cb'), 'Lớp: phân loại');
select ok(pg_temp.h('lop', 'L935-A', 'trang_thai', 'mo'), 'Lớp: trạng thái theo nhóm mở/đóng');
select ok(pg_temp.h('lop', 'L935-A', 'si_so_toi_da', '12'), 'Lớp: sĩ số tối đa');
select ok(pg_temp.h('lop', 'L935-A', 'so_buoi_da_hoc', '4'), 'Lớp: số buổi đã học ở hệ thống cũ');
select ok(pg_temp.h('lop', 'L935-A', 'ngay_khai_giang', '2026-07-18'), 'Lớp: ngày khai giảng');
select ok(pg_temp.h('lop', 'L935-A', 'lich_hoc', '1 18:00-19:30'), 'Lớp: lịch học dạng chuẩn «thứ HH:MM-HH:MM» từ khung giờ');
select ok(pg_temp.h('ghi_danh', 'GD935-1', 'ma_hs_cu', 'hs935-1'), 'Ghi danh: mã học sinh cũ');
select ok(pg_temp.h('ghi_danh', 'GD935-1', 'ma_lop_cu', 'l935-a'), 'Ghi danh: mã lớp cũ');
select ok(pg_temp.h('ghi_danh', 'GD935-1', 'trang_thai', 'dang hoc'), 'Ghi danh: trạng thái khớp theo tên danh mục');
select ok(pg_temp.h('ghi_danh', 'GD935-1', 'gio_con_lai', '18'), 'Ghi danh: giờ còn lại lúc nạp');
select ok(pg_temp.h('ghi_danh', 'GD935-1', 'ngay_vao_lop', '2026-08-01'), 'Ghi danh: ngày vào lớp');
select ok(pg_temp.h('ghi_danh', 'GD935-1', 'so_du', '1800000'), 'Ghi danh: học phí còn dư');
select ok(pg_temp.h('co_hoi', '0900935002', 'ngay_tao', '2026-09-15'), 'Cơ hội: ngày tạo gốc');
select ok(pg_temp.h('co_hoi', '0900935002', 'nguon', 'facebook ads'), 'Cơ hội: nguồn khớp theo tên danh mục');
select ok(pg_temp.h('co_hoi', '0900935002', 'giai_doan', 'l2'), 'Cơ hội: giai đoạn');
select ok(pg_temp.h('co_hoi', '0900935002', 'nguoi_phu_trach', 'sale.cs5.n935'), 'Cơ hội: người phụ trách theo tên đăng nhập cũ');
select ok(pg_temp.h('co_hoi', '0900935002', 'sdt_ph', '0900935002'), 'Cơ hội: SĐT phụ huynh');
select ok(pg_temp.h('co_hoi', '0900935002', 'ten_hs', 'em ba;em bốn'), 'Cơ hội: danh sách em giữ dấu, nối «;» theo vị trí');
select ok(pg_temp.h('co_hoi', '0900935002', 'nam_sinh', '2013;2015'), 'Cơ hội: năm sinh các em nối «;»');
select is((select (r -> 'h' -> 'nhom_con') from fp, jsonb_array_elements(fp.j -> 'rows') r
            where fp.kind = 'co_hoi' and r ->> 'ref' = app.legacy_hash('muoi-thu-0935-abcdef', 'ref', '0900935002')), '[]'::jsonb,
          'Trường trống ở hệ thống: mảng mã băm rỗng');
select ok(not exists (select from fp where j::text ~* '(Em Gi|em gia|0900935|HS935|L935|GD935|sale\.cs5|1800000|toan|Facebook)'),
          'Chặn lộ dữ liệu: kết quả không chứa tên, SĐT, mã cũ, tiền hay chữ gốc');

-- ================= Luật phân trang =================
select is((select (j ->> 'con_nua') || '/' || jsonb_array_length(j -> 'rows')
             from (select app.legacy_row_fingerprints('hoc_sinh', 'CS5', 'muoi-thu-0935-abcdef', null, 1) j) x), 'true/1',
          'Phân trang: giới hạn 1 dòng thì còn trang sau');
select is((select jsonb_array_length(j -> 'rows')
             from (select app.legacy_row_fingerprints('hoc_sinh', 'CS5', 'muoi-thu-0935-abcdef',
                     (select app.legacy_row_fingerprints('hoc_sinh', 'CS5', 'muoi-thu-0935-abcdef', null, 1) ->> 'next_after'), 1) j) x)
          >= 1, true, 'Phân trang: trang sau lấy tiếp sau mã băm cuối');

-- ================= Luật chặn =================
select is(pg_temp.err($$select app.legacy_row_fingerprints('hoc_sinh', 'CS5', 'ngan')$$), 'HMT_NAP_SO_SAI', 'Chặn: muối dưới 16 ký tự');
select is(pg_temp.err($$select app.legacy_row_fingerprints('khong_co', 'CS5', 'muoi-thu-0935-abcdef')$$), 'HMT_NAP_LOAI_SAI', 'Chặn: loại không có');
select is(pg_temp.err($$select app.legacy_row_fingerprints('lop', 'CS99', 'muoi-thu-0935-abcdef')$$), 'HMT_KHONG_TIM_THAY', 'Chặn: cơ sở không có');

select pg_temp.claims(pg_temp.uid('sale5'), 'aal1');
select is(pg_temp.err($$select app.legacy_row_fingerprints('hoc_sinh', 'CS5', 'muoi-thu-0935-abcdef')$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn: người không phải Admin không xuất mã băm');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Luật phạm vi: quản trị phạm vi cơ sở chỉ lấy cơ sở mình.
-- Giả lập: hạ phạm vi ADMIN·XEM về Cơ sở mình. Dữ liệu thật không có trường hợp này (trigger permission_admin_keeps_admin giữ
-- ADMIN·Quản trị toàn hệ thống); hàm vẫn kiểm để phòng khi luật đổi. Tắt trigger CHỈ trong giao dịch thử, hoàn tác cuối bài.
select pg_temp.sudo($$alter table app.permission disable trigger permission_admin_keeps_admin$$);
select pg_temp.sudo($$update app.permission set scope_code = 'CO_SO' where role_code = 'ADMIN' and module_code = 'ADMIN' and action_code = 'XEM'$$);
select pg_temp.claims(pg_temp.uid('qtcs4'), 'aal2');
select is(pg_temp.err($$select app.legacy_row_fingerprints('hoc_sinh', 'CS5', 'muoi-thu-0935-abcdef')$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn: quản trị phạm vi cơ sở không lấy mã băm cơ sở khác');
select is(pg_temp.err($$select app.legacy_row_fingerprints('hoc_sinh', 'CS4', 'muoi-thu-0935-abcdef')$$), 'KHONG_LOI',
          'Đúng: quản trị phạm vi cơ sở lấy được cơ sở mình');
select pg_temp.sudo($$update app.permission set scope_code = 'TOAN_HE_THONG' where role_code = 'ADMIN' and module_code = 'ADMIN' and action_code = 'XEM'$$);
select pg_temp.sudo($$alter table app.permission enable trigger permission_admin_keeps_admin$$);
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
-- Luật môi trường: bản chính (không có dòng STAGING) bị chặn khi tham số tắt; bật tham số thì chạy.
select pg_temp.sudo($$delete from app.deployment_env$$);
select is(pg_temp.err($$select app.legacy_row_fingerprints('hoc_sinh', 'CS5', 'muoi-thu-0935-abcdef')$$), 'HMT_DOI_SOAT_CHUA_BAT',
          'Chặn: ngoài staging khi tham số legacy_fingerprint_enabled tắt');
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'legacy_fingerprint_enabled'$$);
select is(pg_temp.err($$select app.legacy_row_fingerprints('hoc_sinh', 'CS5', 'muoi-thu-0935-abcdef')$$), 'KHONG_LOI',
          'Đúng: ngoài staging chạy được khi đã bật tham số');

select * from finish();
rollback;
