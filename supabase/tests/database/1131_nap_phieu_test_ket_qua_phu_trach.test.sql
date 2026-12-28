-- Code D (migration 1131, Chat 19:55, 19:58 28/12): nạp Phiếu Test nhận trinh_do, phan_loai, nhan_xet, nguoi_phu_trach;
-- người phụ trách (Cơ hội, Phiếu Test) khớp theo legacy_ref, username, rồi email, trùng thì lỗi. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
grant select (legacy_ref) on app.student_test to authenticated;

create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.opp(p_n integer, p_owner text default 'sale.cs5.n1131') returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', '09011310' || lpad(p_n::text, 2, '0'), 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', '09011310' || lpad(p_n::text, 2, '0'), 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', p_owner,
    'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2') $$;
create function pg_temp.hs(p_n integer) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', 'HS1131-' || p_n, 'ho_ten', 'Em Một', 'ngay_sinh', '2013-01-01',
    'sdt_ph', '09011310' || lpad(p_n::text, 2, '0'), 'khoi', '7', 'co_so', 'CS5') $$;
create function pg_temp.pt(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', 'PT1131-' || p_n, 'sdt_ph', '09011310' || lpad(p_n::text, 2, '0'),
    'ngay_test', '2026-09-14', 'gio_test', '17:30', 'ho_ten_hs', 'Em Một', 'khoi', '7', 'diem', '7,5', 'trang_thai_phieu', 'Hoàn thành') || p_over $$;
grant execute on all functions in schema pg_temp to public;

-- sale5: mã cũ sale.cs5.n1131; sale5b: chỉ username sale.moi.n1131; sale5c: chỉ email; trung1, trung2: email chỉ khác hoa thường.
create temp table u (key text primary key, id uuid not null default gen_random_uuid(), login text, legacy text, uname text);
insert into u (key, login, legacy, uname) values
  ('admin', 'admin@nap1131.hoamatoan.invalid', null, null),
  ('sale5', 'sale5@nap1131.hoamatoan.invalid', 'sale.cs5.n1131', null),
  ('sale5b', 'sale5b@nap1131.hoamatoan.invalid', null, 'sale.moi.n1131'),
  ('sale5c', 'Sale.Email@nap1131.hoamatoan.invalid', null, null),
  ('trung1', 'trung@nap1131.hoamatoan.invalid', null, null),
  ('trung2', 'TRUNG@nap1131.hoamatoan.invalid', null, null);
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', lower(key) || '@auth1131.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref, username)
select u.id, 'Giả ' || u.key, u.login, (select id from app.branch where code = 'CS5'), false, u.legacy, u.uname from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');

-- ================= Người phụ trách ở bộ nạp Cơ hội =================
create temp table co (j jsonb);
grant all on co to public;
insert into co select app.import_records('CO_HOI', jsonb_build_array(
  pg_temp.opp(1), pg_temp.opp(2), pg_temp.opp(3), pg_temp.opp(4), pg_temp.opp(5), pg_temp.opp(6), pg_temp.opp(7),
  pg_temp.opp(8, 'SALE.CS5.N1131'),
  pg_temp.opp(9, 'sale.email@NAP1131.hoamatoan.invalid'),
  pg_temp.opp(10, 'trung@nap1131.hoamatoan.invalid'),
  pg_temp.opp(11, 'Giả sale5')), true, 'co.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from co), '9/2', 'Cơ hội: 9 nạp, 2 lỗi người phụ trách');
select is((select owner_id from app.opportunity where legacy_ref = '0901131008'), (select id from u where key = 'sale5'),
          'Cơ hội: mã cũ khớp không phân biệt hoa thường');
select is((select owner_id from app.opportunity where legacy_ref = '0901131009'), (select id from u where key = 'sale5c'),
          'Cơ hội: khớp người phụ trách theo email, không phân biệt hoa thường');
select is(pg_temp.line((select j from co), 10, 'error_code'), 'HMT_NGUOI_PHU_TRACH_TRUNG', 'Chặn: email khớp hai tài khoản thì lỗi dòng, không đoán');
select is(pg_temp.line((select j from co), 11, 'error_code'), 'HMT_NGUOI_PHU_TRACH_SAI', 'Chặn: không khớp theo họ tên');

select is((select (app.import_records('HOC_SINH', jsonb_build_array(pg_temp.hs(1), pg_temp.hs(2), pg_temp.hs(3), pg_temp.hs(4), pg_temp.hs(5),
            pg_temp.hs(6), pg_temp.hs(7)), true, 'hs.csv')) ->> 'imported'), '7', 'Nền: 7 học sinh nạp được');

-- ================= Phiếu Test =================
create temp table pt (j jsonb);
grant all on pt to public;
insert into pt select app.import_training_records('PHIEU_TEST', jsonb_build_array(
  pg_temp.pt(1),
  pg_temp.pt(2, '{"trinh_do":"A","phan_loai":"Nâng cao","nhan_xet":"Em làm tốt phần hình học","ghi_chu":"Phụ huynh muốn học tối Thứ 3","nguoi_phu_trach":"sale.moi.n1131"}'),
  pg_temp.pt(3, '{"ghi_chu":"Chỉ có ghi chú","nguoi_phu_trach":"SALE.EMAIL@nap1131.hoamatoan.invalid","co_so_test":"Ha Dong"}'),
  pg_temp.pt(4, '{"trinh_do":"Z"}'),
  pg_temp.pt(5, '{"phan_loai":"Siêu khó"}'),
  pg_temp.pt(6, '{"nguoi_phu_trach":"khong.co.ai"}'),
  pg_temp.pt(7, '{"nguoi_phu_trach":"TRUNG@nap1131.hoamatoan.invalid"}')), true, 'pt.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from pt), '3/4', 'Phiếu test: 3 nạp, 4 lỗi');

-- Trống: như cũ.
select is((select coalesce(t.suggested_level_code, '-') || '/' || coalesce(t.suggested_framework_code, '-') || '/' || coalesce(t.result_note, '-')
             from app.student_test t where t.legacy_ref = 'PT1131-1'), '-/-/-', 'Cột mới trống: bỏ qua');
select is((select t.owner_id from app.student_test t where t.legacy_ref = 'PT1131-1'), (select id from u where key = 'sale5'),
          'nguoi_phu_trach trống: người phụ trách của cơ hội (như cũ)');
-- Đúng.
select is((select t.suggested_level_code || '/' || t.suggested_framework_code from app.student_test t where t.legacy_ref = 'PT1131-2'), 'A/NC',
          'Trình độ, phân loại đề xuất ghi đúng chỗ màn Nhập kết quả (LEVEL, FRAMEWORK_LEVEL)');
select is((select t.result_note from app.student_test t where t.legacy_ref = 'PT1131-2'), 'Em làm tốt phần hình học', 'Nhận xét vào ô Nhận xét (result_note)');
select is((select n.body from app.note n join app.student_test t on t.id = n.entity_id where n.entity_type = 'STUDENT_TEST' and t.legacy_ref = 'PT1131-2'),
          'Phụ huynh muốn học tối Thứ 3', 'Có cả nhận xét và ghi chú: ghi chú thành ghi chú của phiếu, không mất');
select is((select t.owner_id from app.student_test t where t.legacy_ref = 'PT1131-2'), (select id from u where key = 'sale5b'), 'Người phụ trách theo username');
select is((select t.result_note from app.student_test t where t.legacy_ref = 'PT1131-3'), 'Chỉ có ghi chú', 'Không có nhận xét: ghi chú vào result_note như cũ');
select is((select count(*)::int from app.note n join app.student_test t on t.id = n.entity_id where n.entity_type = 'STUDENT_TEST' and t.legacy_ref = 'PT1131-3'),
          0, 'Không có nhận xét: không tạo ghi chú phiếu thừa');
select is((select t.owner_id from app.student_test t where t.legacy_ref = 'PT1131-3'), (select id from u where key = 'sale5c'), 'Người phụ trách theo email');
select is((select t.test_branch_id from app.student_test t where t.legacy_ref = 'PT1131-3'), (select id from app.branch where code = 'CS4'),
          'co_so_test nhận tên cơ sở như danh sách chọn trên Sheet (bỏ dấu, hoa thường)');
-- Sai.
select is(pg_temp.line((select j from pt), 4, 'error_code'), 'HMT_NAP_TRINH_DO_SAI', 'Chặn: trình độ ngoài danh mục');
select is(pg_temp.line((select j from pt), 5, 'error_code'), 'HMT_NAP_PHAN_LOAI_SAI', 'Chặn: phân loại ngoài danh mục');
select is(pg_temp.line((select j from pt), 6, 'error_code'), 'HMT_NGUOI_PHU_TRACH_SAI', 'Chặn: người phụ trách không có tài khoản');
select is(pg_temp.line((select j from pt), 7, 'error_code'), 'HMT_NGUOI_PHU_TRACH_TRUNG', 'Chặn: người phụ trách khớp hai tài khoản');
-- Chạy lại trùng mã.
select is(pg_temp.line(app.import_training_records('PHIEU_TEST', jsonb_build_array(pg_temp.pt(2, '{"trinh_do":"C"}')), true, 'pt.csv'), 2, 'status'),
          'TRUNG', 'Chạy lại cùng mã cũ: báo trùng');
select is((select t.suggested_level_code from app.student_test t where t.legacy_ref = 'PT1131-2'), 'A', 'Chạy lại trùng mã không ghi đè kết quả');

reset role;
select is((select has_function_privilege('authenticated', 'app.import_find_owner(text)', 'execute')), false,
          'import_find_owner chỉ dùng nội bộ (người dùng không gọi thẳng)');

select * from finish();
rollback;
