-- Mig 990 (Chat 22:47 22/12): nạp Bảo lưu có ngày bắt đầu, không có hạn: giữ «bảo lưu từ ngày», không tạo bảo lưu giả. Dữ liệu giả; setup chép từ 813.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap990.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap990.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n990' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Ngày chốt riêng của CS5 (ghi đè theo cơ sở, mig 812).
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');


select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH990-1","ho_ten":"Phụ huynh giả một","sdt":"0900990001","co_so":"CS5"}]'::jsonb, true, 'ph.csv') ->> 'imported'),
          '1', 'Nền: phụ huynh nạp được');
select is((select app.import_records('HOC_SINH', '[{"row":2,"ma_cu":"HS990-1","ho_ten":"Em Giả Chín","ngay_sinh":"2014","sdt_ph":"0900990001","khoi":"6","co_so":"CS5"}]'::jsonb, true, 'hs.csv') ->> 'imported'),
          '1', 'Nền: học sinh nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L990-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv') ->> 'imported'),
          '1', 'Nền: lớp Toán nạp được');
create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS990-1', 'ma_lop_cu', 'L990-A', 'tinh_trang_moi', 'Bảo lưu', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on function pg_temp.gd(integer, jsonb) to public;
create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD990-TU","bao_luu_tu":"2026-11-02"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD990-DU","bao_luu_tu":"2026-11-02","bao_luu_den":"2027-06-30"}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD990-TRONG"}')), true, 'gd.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from gd), '3/0', 'Ba ghi danh Bảo lưu nạp được');

-- Luật 990: có ngày bắt đầu, không có hạn → giữ ngày bắt đầu, không tạo bảo lưu giả, vẫn cảnh báo lập phiếu tay.
select is((select legacy_hold_from from app.enrollment where legacy_ref = 'GD990-TU'), '2026-11-02'::date,
          'Bảo lưu thiếu hạn: giữ «bảo lưu từ ngày» của dữ liệu cũ');
select is((select count(*)::int from app.enrollment_hold h join app.enrollment e on e.id = h.enrollment_id where e.legacy_ref = 'GD990-TU'), 0,
          'Bảo lưu thiếu hạn: KHÔNG tạo bản ghi bảo lưu, không đoán hạn');
select ok(pg_temp.line((select j from gd), 2, 'warnings') like '%Bảo lưu chưa có hạn%', 'Bảo lưu thiếu hạn: vẫn cảnh báo lập phiếu tay');
select is((select status_code from app.enrollment where legacy_ref = 'GD990-TU'), 'BAO_LUU', 'Ghi danh vẫn ở Bảo lưu');

-- Có hạn: bảo lưu thật từ bao_luu_tu (luật 968 giữ nguyên), cột dữ liệu cũ để trống.
select is((select h.status_code || '/' || h.start_date::text || '/' || h.end_date::text from app.enrollment_hold h join app.enrollment e on e.id = h.enrollment_id
            where e.legacy_ref = 'GD990-DU'), 'DANG_BAO_LUU/2026-11-02/2027-06-30', 'Có hạn: tạo bảo lưu đang chạy như cũ');
select is((select legacy_hold_from from app.enrollment where legacy_ref = 'GD990-DU'), null::date, 'Có hạn: không ghi cột «bảo lưu từ ngày» (dùng bảo lưu thật)');

-- Không có cả hai ngày: không có gì để giữ.
select is((select legacy_hold_from from app.enrollment where legacy_ref = 'GD990-TRONG'), null::date, 'Không có ngày bắt đầu: cột trống');

-- Màn hình đọc cột thẳng từ bảng qua RLS enrollment_read (đang ở vai authenticated, không phải chủ bảng).
select is((select legacy_hold_from from app.enrollment where legacy_ref = 'GD990-TU'), '2026-11-02'::date,
          'Đọc được «bảo lưu từ ngày» qua RLS như màn Ghi danh');

-- Hàm nạp con vẫn không gọi thẳng được.
select throws_ok($$select app.import_enrollment_hold(gen_random_uuid(), '{}'::jsonb)$$, '42501', null, 'Chặn: gọi thẳng hàm nạp bảo lưu');

select * from finish();
rollback;
