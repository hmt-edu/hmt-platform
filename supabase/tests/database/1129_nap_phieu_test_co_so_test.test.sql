-- Code D (migration 1129, Chat 19:09 28/12): nạp Phiếu Test nhận cột co_so_test; hình thức, cấp đề theo danh mục (mig 815). Dữ liệu giả.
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
create function pg_temp.opp(p_n integer) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', '09011290' || lpad(p_n::text, 2, '0'), 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', '09011290' || lpad(p_n::text, 2, '0'), 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n1129',
    'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2') $$;
create function pg_temp.hs(p_n integer) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', 'HS1129-' || p_n, 'ho_ten', 'Em Một', 'ngay_sinh', '2013-01-01',
    'sdt_ph', '09011290' || lpad(p_n::text, 2, '0'), 'khoi', '7', 'co_so', 'CS5') $$;
create function pg_temp.pt(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', 'PT1129-' || p_n, 'sdt_ph', '09011290' || lpad(p_n::text, 2, '0'),
    'ngay_test', '2026-09-14', 'gio_test', '17:30', 'ho_ten_hs', 'Em Một', 'khoi', '7', 'diem', '7,5', 'trang_thai_phieu', 'Hoàn thành') || p_over $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1129.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap1129.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n1129' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');

select is((select (app.import_records('CO_HOI', jsonb_build_array(pg_temp.opp(1), pg_temp.opp(2), pg_temp.opp(3), pg_temp.opp(4), pg_temp.opp(5)),
            true, 'co.csv')) ->> 'imported'), '5', 'Nền: 5 cơ hội nạp được');
select is((select (app.import_records('HOC_SINH', jsonb_build_array(pg_temp.hs(1), pg_temp.hs(2), pg_temp.hs(3), pg_temp.hs(4), pg_temp.hs(5)),
            true, 'hs.csv')) ->> 'imported'), '5', 'Nền: 5 học sinh nạp được');

create temp table pt (j jsonb);
grant all on pt to public;
insert into pt select app.import_training_records('PHIEU_TEST', jsonb_build_array(
  pg_temp.pt(1),
  pg_temp.pt(2, '{"co_so_test":"CS4","hinh_thuc_test":"Online","cap_de":"Cơ bản"}'),
  pg_temp.pt(3, '{"co_so_test":"cs4"}'),
  pg_temp.pt(4, '{"co_so_test":"CS99"}'),
  pg_temp.pt(5, '{"cap_de":"Siêu khó"}')), true, 'pt.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from pt), '3/2', 'Phiếu test: 3 nạp, 2 lỗi');

-- Trống: giữ như cũ.
select is((select t.test_branch_id from app.student_test t where t.legacy_ref = 'PT1129-1'), (select id from app.branch where code = 'CS5'),
          'co_so_test trống: cơ sở test là cơ sở của cơ hội (như cũ)');
select is((select t.mode_code || '/' || t.level_code from app.student_test t where t.legacy_ref = 'PT1129-1'), 'KHONG_RO/KHONG_RO',
          'Hình thức, cấp đề trống: «Không rõ (dữ liệu cũ)» như cũ');
-- Đúng.
select is((select t.test_branch_id from app.student_test t where t.legacy_ref = 'PT1129-2'), (select id from app.branch where code = 'CS4'),
          'co_so_test đúng mã: cơ sở test theo file');
select is((select t.branch_id from app.student_test t where t.legacy_ref = 'PT1129-2'), (select id from app.branch where code = 'CS5'),
          'co_so_test không đổi cơ sở của phiếu (theo cơ hội, phạm vi xem không đổi)');
select is((select t.mode_code || '/' || t.level_code from app.student_test t where t.legacy_ref = 'PT1129-2'), 'ONLINE/CO_BAN',
          'Hình thức, cấp đề theo danh mục');
select is((select t.test_branch_id from app.student_test t where t.legacy_ref = 'PT1129-3'), (select id from app.branch where code = 'CS4'),
          'co_so_test chữ thường vẫn khớp mã cơ sở');
-- Sai.
select is(pg_temp.line((select j from pt), 4, 'error_code'), 'HMT_NAP_CO_SO_TEST_SAI', 'Chặn: co_so_test không đúng mã cơ sở');
select is((select count(*)::int from app.student_test where legacy_ref = 'PT1129-4'), 0, 'Dòng co_so_test sai không tạo phiếu');
select is(pg_temp.line((select j from pt), 5, 'error_code'), 'HMT_NAP_CAP_DE_SAI', 'Chặn: cấp đề không có trong danh mục');
-- Chạy lại trùng mã (R-V2-30): bỏ qua, không ghi đè cơ sở test.
select is(pg_temp.line(app.import_training_records('PHIEU_TEST', jsonb_build_array(pg_temp.pt(2, '{"co_so_test":"CS1"}')), true, 'pt.csv'), 2, 'status'),
          'TRUNG', 'Chạy lại cùng mã cũ: báo trùng');
select is((select t.test_branch_id from app.student_test t where t.legacy_ref = 'PT1129-2'), (select id from app.branch where code = 'CS4'),
          'Chạy lại trùng mã không ghi đè cơ sở test');

select * from finish();
rollback;
