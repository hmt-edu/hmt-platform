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
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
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
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAO_LUU', id, true from app.branch where code = 'CS5'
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
  -- Ngày bắt đầu cũ lùi 60 ngày so với hôm nay: quá giới hạn lùi ngày thường (30 ngày) để thử ngoại lệ của 990.
  pg_temp.gd(2, jsonb_build_object('ma_ghi_danh_cu', 'GD990-TU', 'bao_luu_tu', to_char(current_date - 60, 'YYYY-MM-DD'))),
  pg_temp.gd(5, jsonb_build_object('ma_ghi_danh_cu', 'GD990-TU2', 'bao_luu_tu', to_char(current_date - 60, 'YYYY-MM-DD'))),
  pg_temp.gd(6, jsonb_build_object('ma_ghi_danh_cu', 'GD990-TU3', 'bao_luu_tu', to_char(current_date - 10, 'YYYY-MM-DD'))),
  -- Bảo lưu cũ từ 8 tháng trước (quá 6 tháng tối đa): số tháng tính từ hôm nay (Chat 00:10).
  pg_temp.gd(7, jsonb_build_object('ma_ghi_danh_cu', 'GD990-CU', 'bao_luu_tu', to_char(current_date - interval '8 months', 'YYYY-MM-DD'))),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD990-DU","bao_luu_tu":"2026-11-02","bao_luu_den":"2027-06-30"}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD990-TRONG"}')), true, 'gd.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from gd), '6/0', 'Sáu ghi danh Bảo lưu nạp được');

-- Luật 990: có ngày bắt đầu, không có hạn → giữ ngày bắt đầu, không tạo bảo lưu giả, vẫn cảnh báo lập phiếu tay.
select is((select legacy_hold_from from app.enrollment where legacy_ref = 'GD990-TU'), current_date - 60,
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
select is((select legacy_hold_from from app.enrollment where legacy_ref = 'GD990-TU'), current_date - 60,
          'Đọc được «bảo lưu từ ngày» qua RLS như màn Ghi danh');

-- Hàm nạp con vẫn không gọi thẳng được.
select throws_ok($$select app.import_enrollment_hold(gen_random_uuid(), '{}'::jsonb)$$, '42501', null, 'Chặn: gọi thẳng hàm nạp bảo lưu');

-- ================= Phương án b (Chat 23:31): lập bảo lưu thật cho ghi danh Bảo lưu theo dữ liệu cũ =================
reset role;
create function pg_temp.e(p_ref text) returns uuid language sql stable as $$ select id from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.ahd(p_enr uuid, p_start date, p_ret date) returns uuid language sql
  as $$ select app.apply_enrollment_hold_dates(p_enr, p_start, p_ret, 'KHAC', null, 'PNV-990', null) $$;
create function pg_temp.legacy(p_ref text) returns date language sql stable as $$ select legacy_hold_from from app.enrollment where legacy_ref = p_ref $$;

-- Được: bắt đầu đúng ngày dữ liệu cũ (lùi 60 ngày, quá giới hạn 30 ngày thường), người lập nhập ngày học lại.
select lives_ok($$select pg_temp.ahd(pg_temp.e('GD990-TU'), pg_temp.legacy('GD990-TU'), current_date + 30)$$,
                '990 được: lập bảo lưu cho ghi danh Bảo lưu theo dữ liệu cũ, bắt đầu đúng ngày cũ');
select is((select h.status_code || '/' || h.start_date::text || '/' || h.end_date::text || '/' || h.return_status_code
             from app.enrollment_hold h where h.enrollment_id = pg_temp.e('GD990-TU')),
          'DANG_BAO_LUU/' || (current_date - 60)::text || '/' || (current_date + 30)::text || '/DANG_HOC',
          '990: bảo lưu đang chạy từ ngày cũ đến ngày học lại; học lại về Đang học');
select is(pg_temp.legacy('GD990-TU'), null::date, '990: lập xong thì bỏ ngày dữ liệu cũ (chỉ hiện bảo lưu thật)');
select is((select status_code from app.enrollment where id = pg_temp.e('GD990-TU')), 'BAO_LUU', '990: ghi danh vẫn Bảo lưu');
select is(app.enrollment_is_legacy_hold((select e from app.enrollment e where id = pg_temp.e('GD990-TU'))), false,
          '990: đã có bảo lưu thật thì không còn là trường hợp dữ liệu cũ');

-- Bị chặn trước (Chat 00:23): TU3 còn là dữ liệu cũ khi thử các phía bị chặn.
select is(pg_temp.err($$select pg_temp.ahd(pg_temp.e('GD990-TU3'), current_date + 5, current_date + 30)$$), 'HMT_BAO_LUU_NGAY_SAI',
          '990 chặn: đang bảo lưu theo dữ liệu cũ thì ngày bắt đầu không được sau hôm nay');
select is(pg_temp.err($$select pg_temp.ahd(pg_temp.e('GD990-TU3'), current_date - 20, (current_date + interval '7 months')::date)$$),
          'HMT_BAO_LUU_QUA_THOI_GIAN', '990 chặn: dữ liệu cũ vẫn tối đa 6 tháng, tính từ hôm nay');
select is(pg_temp.legacy('GD990-TU3'), current_date - 10, '990: lần bị chặn không đổi ngày dữ liệu cũ');
-- Lúc tạo phiếu kiểm sớm cùng luật ngày: ngày bắt đầu bất kỳ (lùi 90 ngày) qua được ở hàm kiểm.
select is(app.enrollment_hold_check_dates((select e from app.enrollment e where id = pg_temp.e('GD990-TU3')), current_date - 90, current_date + 30, null),
          current_date - 90, '990 được: kiểm ngày lúc tạo phiếu nhận ngày bắt đầu cũ');
select is(pg_temp.err($$select pg_temp.ahd(pg_temp.e('GD990-TU'), current_date - 5, current_date + 30)$$), 'HMT_BAO_LUU_GHI_DANH_SAI',
          '990 chặn: ghi danh đã có bảo lưu (từ lần lập trên) không lập bảo lưu mới');
select is(pg_temp.err($$select pg_temp.ahd(pg_temp.e('GD990-DU'), current_date - 5, current_date + 30)$$), 'HMT_BAO_LUU_GHI_DANH_SAI',
          '990 chặn: ghi danh Bảo lưu có bảo lưu thật (nạp có hạn) không lập bảo lưu mới');

-- Được (Chat 00:23): dữ liệu thật không có ngày bắt đầu: người lập tự nhập, không áp giới hạn lùi ngày.
select lives_ok($$select pg_temp.ahd(pg_temp.e('GD990-TRONG'), current_date - 45, current_date + 30)$$,
                '990 được: ghi danh Bảo lưu từ dữ liệu cũ KHÔNG có ngày bắt đầu, người lập nhập ngày (lùi 45 ngày)');
select is((select h.start_date from app.enrollment_hold h where h.enrollment_id = pg_temp.e('GD990-TRONG')), current_date - 45,
          '990: bảo lưu bắt đầu đúng ngày người lập nhập');
select lives_ok($$select pg_temp.ahd(pg_temp.e('GD990-TU2'), current_date - 50, current_date + 30)$$,
                '990 được: ngày bắt đầu khác ngày dữ liệu cũ cũng không áp giới hạn lùi ngày');
select is(pg_temp.err($$select pg_temp.ahd(pg_temp.e('GD990-CU'), pg_temp.legacy('GD990-CU'), (current_date + interval '7 months')::date)$$),
          'HMT_BAO_LUU_QUA_THOI_GIAN', '990 chặn: bảo lưu cũ từ 8 tháng trước, ngày học lại quá 6 tháng tính từ hôm nay');
select lives_ok($$select pg_temp.ahd(pg_temp.e('GD990-CU'), pg_temp.legacy('GD990-CU'), current_date + 30)$$,
                '990 được: bảo lưu cũ từ 8 tháng trước vẫn lập được, số tháng tính từ hôm nay');

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err($$select app.enrollment_is_legacy_hold(null::app.enrollment)$$), '42501', '990 chặn: không gọi thẳng hàm trong');

select * from finish();
rollback;
