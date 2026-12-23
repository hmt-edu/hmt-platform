-- Mig 934 (Chat 11:38 22/12, Q-116): doanh số lịch sử app.legacy_revenue, hàm nạp app.import_legacy_revenue, báo cáo KD cộng dòng lịch sử.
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
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap934.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap934.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, hai học sinh CS5 (khối 6, khối 8), một học sinh CS4.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH934-1","ho_ten":"Phụ huynh giả","sdt":"0900934001","co_so":"CS5"},
 {"row":3,"ma_cu":"PH934-2","ho_ten":"Phụ huynh giả hai","sdt":"0900934002","co_so":"CS4"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '2', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS934-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900934001","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS934-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900934001","khoi":"8","co_so":"CS5"},
 {"row":4,"ma_cu":"HS934-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2013-01-01","sdt_ph":"0900934002","khoi":"7","co_so":"CS4"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '3', 'Học sinh nền nạp được');

create function pg_temp.r(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_dong_cu', 'LT934-' || p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS934-1', 'ngay', '2025-09-10',
    'so_tien_dong', '6000000', 'loai', 'MOI', 'mon', 'DAI') || p_over $$;
create function pg_temp.imp(p_rows jsonb, p_dry boolean) returns jsonb language plpgsql as $$
begin return app.import_legacy_revenue(p_rows, p_dry); end $$;
grant execute on all functions in schema pg_temp to public;

reset role;
-- Số đếm trước khi nạp: ghi danh, sổ giờ, đơn, phiếu thu, khoản tiền vào.
create temp table dem as
  select (select count(*) from app.enrollment) as gd, (select count(*) from app.hour_ledger) as gio, (select count(*) from app.sales_order) as don,
         (select count(*) from app.receipt) as thu, (select count(*) from app.money_in) as tien;
create function pg_temp.dem_doi() returns boolean language sql stable security definer as $$
  select (select count(*) from app.enrollment) <> d.gd or (select count(*) from app.hour_ledger) <> d.gio
      or (select count(*) from app.sales_order) <> d.don or (select count(*) from app.receipt) <> d.thu
      or (select count(*) from app.money_in) <> d.tien from dem d $$;
create function pg_temp.n_lr() returns integer language sql stable security definer as $$
  select count(*)::int from app.legacy_revenue where legacy_ref like 'LT934-%' $$;
create function pg_temp.lr(p_ref text, p_col text) returns text language plpgsql stable security definer as $$
declare v text; begin execute format('select %I::text from app.legacy_revenue where legacy_ref = %L', p_col, p_ref) into v; return v; end $$;
grant execute on all functions in schema pg_temp to public;
-- Mig 952: khối mong đợi tính từ năm sinh em HS934-1 (2014) theo năm học hiện tại, không viết cứng.
create temp table khoi_tinh as
  select 'K' || lpad(app.student_grade(2014, (select id from app.branch where code = 'CS5'))::text, 2, '0') as v; -- allow-number: năm sinh dữ liệu giả, độ rộng mã khối
grant select on khoi_tinh to public;
set local role authenticated;

-- ================= Quyền =================
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is(pg_temp.err($$select pg_temp.imp(jsonb_build_array(pg_temp.r(2)), false)$$), 'HMT_KHONG_CO_QUYEN',
  'Chặn: không phải Quản trị thì không nạp được doanh số lịch sử');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Chạy thử =================
select is(pg_temp.imp(jsonb_build_array(pg_temp.r(2), pg_temp.r(3, '{"loai":"TAI_TUC","ngay":"2025-09-20","so_tien_dong":"4000000"}')), true) ->> 'tao', '2',
  'Chạy thử: báo 2 dòng sẽ tạo');
select is(pg_temp.n_lr(), 0, 'Chạy thử (p_dry mặc định true): không ghi dòng nào');
select is(app.import_legacy_revenue(jsonb_build_array(pg_temp.r(2))) ->> 'dry', 'true', 'Không truyền p_dry thì là chạy thử');

-- ================= Nạp thật =================
select is(pg_temp.imp(jsonb_build_array(
  pg_temp.r(2),
  pg_temp.r(3, '{"loai":"TAI_TUC","ngay":"2025-09-20","so_tien_dong":"4000000"}'),
  pg_temp.r(4, '{"hoc_sinh_ma_cu":"HS934-2","so_tien_dong":"3000000","khoi":"7","mon":null}'),
  pg_temp.r(7, '{"mon":"HINH","so_tien_dong":"2000000","ngay":"2025-09-11"}')), false) ->> 'tao', '4',
  'Nạp thật: 4 dòng hợp lệ được tạo (em 1 có hai dòng Mới: Lộ trình hai môn)');
select is(pg_temp.n_lr(), 4, 'Nạp thật: có 4 dòng doanh số lịch sử');
select is(pg_temp.lr('LT934-2', 'grade_code'), (select v from khoi_tinh), 'Khối chụp từ năm sinh của học sinh khi file không có cột khoi (mig 952)');
select is(pg_temp.lr('LT934-4', 'grade_code'), 'K07', 'Khối lấy cột khoi của file khi có (học sinh khối 8, file ghi 7)');
select is(pg_temp.lr('LT934-3', 'sale_kind'), 'TAI_TUC', 'Loại Tái tục ghi đúng');
select ok(not pg_temp.dem_doi(), 'Không sinh ghi danh, giờ, đơn, phiếu thu, khoản tiền vào');

-- ================= Chạy lại =================
select is(pg_temp.imp(jsonb_build_array(pg_temp.r(2), pg_temp.r(3, '{"loai":"TAI_TUC","ngay":"2025-09-20","so_tien_dong":"4000000"}')), false) ->> 'giu', '2',
  'Chạy lại cùng số: GIU, không nhân đôi');
select is(pg_temp.n_lr(), 4, 'Chạy lại: vẫn 4 dòng');
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(2, '{"so_tien_dong":"6500000"}')), false), 2, 'status'), 'DOI',
  'Chạy lại với số đã sửa ở file: DOI');
select is(pg_temp.lr('LT934-2', 'amount'), '6500000', 'Chạy lại với số đã sửa: số tiền mới được ghi, không thêm dòng');
select is(pg_temp.n_lr(), 4, 'Sửa số: vẫn 4 dòng');

-- ================= Lỗi từng dòng =================
create function pg_temp.loi(p_over jsonb) returns text language sql as $$
  select pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(9, p_over)), false), 9, 'error_code') $$;
grant execute on all functions in schema pg_temp to public;
select is(pg_temp.loi('{"hoc_sinh_ma_cu":"HS934-KHONG"}'), 'HMT_NAP_HOC_SINH_CHUA_CO', 'Chặn: học sinh chưa nạp');
-- Mig 942: học sinh thuộc cơ sở khác cột co_so nay được nhận kèm cảnh báo (bài đủ ở 942_doanh_so_lich_su_hs_khac_co_so); ở đây chỉ chạy thử.
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(9, '{"hoc_sinh_ma_cu":"HS934-4"}')), true), 9, 'status'), 'TAO',
  'Học sinh thuộc cơ sở khác cột co_so: nhận (mig 942), chạy thử không ghi');
select is(pg_temp.loi('{"co_so":"CS-KHONG"}'), 'HMT_NAP_CO_SO_SAI', 'Chặn: mã cơ sở không có');
select is(pg_temp.loi('{"so_tien_dong":"0"}'), 'HMT_NAP_TIEN_SAI', 'Chặn: số tiền 0 đồng');
select is(pg_temp.loi('{"so_tien_dong":"1500000.5"}'), 'HMT_NAP_TIEN_SAI', 'Chặn: số tiền lẻ đồng');
select is(pg_temp.loi('{"so_tien_dong":"-100"}'), 'HMT_NAP_TIEN_SAI', 'Chặn: số tiền âm');
select is(pg_temp.loi('{"so_tien_dong":null}'), 'HMT_NAP_THIEU_COT', 'Chặn: thiếu số tiền');
select is(pg_temp.loi('{"ngay":"10/09/2025"}'), 'HMT_NAP_NGAY_SAI', 'Chặn: ngày sai dạng');
select is(pg_temp.loi('{"loai":"CU"}'), 'HMT_NAP_LOAI_SAI', 'Chặn: loại không phải MOI/TAI_TUC');
select is(pg_temp.loi('{"mon":"MON-KHONG"}'), 'HMT_NAP_MON_SAI', 'Chặn: môn không có trong danh mục');
select is(pg_temp.loi('{"ma_dong_cu":null}'), 'HMT_NAP_THIEU_COT', 'Chặn: thiếu mã dòng cũ');
select is(pg_temp.n_lr(), 4, 'Dòng lỗi không ghi gì');

-- ================= Ngày cắt (tham số bc_legacy_cutoff, mặc định 2026-12-22) =================
select is(pg_temp.loi('{"ngay":"2026-12-22"}'), 'HMT_NAP_SAU_NGAY_CAT', 'Chặn: dòng có ngày bằng ngày cắt (chỉ nhận trước ngày cắt)');
select is(pg_temp.loi('{"ngay":"2027-01-05"}'), 'HMT_NAP_SAU_NGAY_CAT', 'Chặn: dòng có ngày sau ngày cắt');
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(9, '{"ngay":"2026-12-21"}')), true), 9, 'status'), 'TAO',
  'Ngày cắt − 1 ngày: nhận');
reset role;
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'bc_legacy_cutoff', id, '2025-09-15', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);
set local role authenticated;
select is(pg_temp.loi('{"ngay":"2025-09-15"}'), 'HMT_NAP_SAU_NGAY_CAT', 'Ngày cắt theo cơ sở: cơ sở ghi đè ngày cắt sớm hơn thì chặn từ ngày đó');
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(9, '{"ngay":"2025-09-14"}')), true), 9, 'status'), 'TAO',
  'Ngày cắt theo cơ sở: trước ngày ghi đè vẫn nhận');
reset role;
select pg_temp.sudo($$update app.setting_branch set is_active = false where setting_key = 'bc_legacy_cutoff'$$);
set local role authenticated;
select is(pg_temp.imp(jsonb_build_array(pg_temp.r(5, '{"ma_dong_cu":"LT934-5"}'), pg_temp.r(6, '{"hoc_sinh_ma_cu":"HS934-KHONG"}')), true)
          -> 'loi', '1'::jsonb, 'Dòng lỗi không làm hỏng dòng khác (đếm lỗi riêng)');

-- ================= RLS =================
-- Một dòng CS4 để thử phạm vi cơ sở.
select is(pg_temp.imp(jsonb_build_array(pg_temp.r(8, '{"co_so":"CS4","hoc_sinh_ma_cu":"HS934-4"}')), false) ->> 'tao', '1', 'Nạp dòng CS4');
select is((select count(*)::int from app.legacy_revenue where legacy_ref like 'LT934-%'), 5, 'RLS: Quản trị toàn hệ thống đọc được mọi cơ sở');
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(8)), false), 8, 'error_code'), 'HMT_NAP_TRUNG_MA_CO_SO_KHAC',
  'Chặn: chạy lại mã dòng cũ đang thuộc cơ sở khác (CS4) bằng dòng CS5');
select is(pg_temp.lr('LT934-8', 'amount'), '6000000', 'Dòng của cơ sở khác giữ nguyên sau khi bị chặn');
select is((select b.code from app.legacy_revenue lr join app.branch b on b.id = lr.branch_id where lr.legacy_ref = 'LT934-8'), 'CS4',
  'Dòng của cơ sở khác vẫn ở cơ sở cũ');
select throws_ok($$insert into app.legacy_revenue (legacy_ref, branch_id, student_id, revenue_on, amount, sale_kind)
  values ('LT934-X', (select id from app.branch where code = 'CS5'), (select id from app.student where legacy_ref = 'HS934-1'), '2025-09-01', 1, 'MOI')$$,
  '42501', null, 'Chặn: Quản trị cũng không ghi thẳng bảng (chỉ qua hàm nạp)');
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is((select count(*)::int from app.legacy_revenue), 0, 'RLS: vai khác không đọc được bảng');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
-- Phạm vi cơ sở: hiện phân hệ Quản trị chỉ cấp cho vai ADMIN và vai này luôn toàn hệ thống (trigger bảng quyền giữ), nên nhánh phạm vi
-- cơ sở chưa xảy ra thật; hàm vẫn chặn để ma trận quyền đổi sau này không mở rộng dữ liệu. Thử bằng vai CSKH (tài khoản thuộc CS5) được cấp
-- ADMIN · Xem, Tạo phạm vi CO_SO, tắt trigger bảng quyền trong giao dịch thử (bài rollback).
reset role;
select pg_temp.sudo($$alter table app.permission disable trigger user$$);
select pg_temp.sudo($$insert into app.permission (role_code, module_code, action_code, scope_code, is_active)
  values ('CSKH', 'ADMIN', 'XEM', 'CO_SO', true), ('CSKH', 'ADMIN', 'TAO', 'CO_SO', true)
  on conflict (role_code, module_code, action_code) do update set scope_code = 'CO_SO', is_active = true$$);
select pg_temp.sudo($$alter table app.permission enable trigger user$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh'), 'aal2');
select is((select count(*)::int from app.legacy_revenue where legacy_ref like 'LT934-%'), 4, 'RLS: Quản trị phạm vi cơ sở không đọc dòng cơ sở khác');
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(8, '{"co_so":"CS4","hoc_sinh_ma_cu":"HS934-4"}')), true), 8, 'error_code'),
  'HMT_NAP_NGOAI_CO_SO', 'Chặn: Quản trị phạm vi cơ sở nạp dòng của cơ sở khác');
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(2, '{"so_tien_dong":"6500000"}')), true), 2, 'status'), 'GIU', 'Quản trị phạm vi cơ sở nạp được dòng cơ sở mình');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Báo cáo KD =================
-- Tháng 09/2025 (CS5): chỉ có 4 dòng lịch sử. Mới: em 1 6.500.000 + 2.000.000, em 2 3.000.000 (2 HS mới khác nhau); Tái tục: 4.000.000.
create function pg_temp.kq(p_code text) returns jsonb language sql as $$
  select app.report_business('T2', 'KET_QUA', '2025-09-01', '2025-09-30', (select id from app.branch where code = 'CS5'), 'prev', false) -> 'metrics' -> p_code $$;
grant execute on all functions in schema pg_temp to public;
select is((pg_temp.kq('M01_DOANH_SO') ->> 'value')::bigint, 15500000::bigint, 'Báo cáo M01: doanh số cộng đủ dòng lịch sử (Mới + Tái tục)');
select ok(pg_temp.kq('M01_DOANH_SO') -> 'by_dim' -> 'kind' @> '[{"key":"MOI","value":11500000},{"key":"TAI_TUC","value":4000000}]'::jsonb,
  'Báo cáo M01: tách Mới / Tái tục theo cột loại của file');
-- Mig 952: khối của dòng không có cột khoi là khối tính từ năm sinh (đổi theo năm học), nên số mong đợi cộng từ khối đã chụp ở từng dòng.
select ok(pg_temp.kq('M01_DOANH_SO') -> 'by_dim' -> 'grade' @>
            (select jsonb_agg(jsonb_build_object('key', x.grade_code, 'value', x.s))
               from (select lr.grade_code, sum(lr.amount)::bigint s from app.legacy_revenue lr
                      where lr.legacy_ref like 'LT934-%' and lr.branch_id = (select id from app.branch where code = 'CS5')
                        and lr.revenue_on between '2025-09-01' and '2025-09-30' group by lr.grade_code) x),
          'Báo cáo M01: chiều khối theo khối chụp lúc nạp');
select ok(pg_temp.kq('M01_DOANH_SO') -> 'by_dim' -> 'grade' @> '[{"key":"K07"}]'::jsonb, 'Báo cáo M01: có khối K07 lấy từ cột khoi của file');
select is((pg_temp.kq('M02_HS_MOI') ->> 'value')::int, 2, 'Báo cáo M02: đếm học sinh khác nhau (em có hai dòng Mới tính một)');
select is((pg_temp.kq('M03_DS_TREN_HS_MOI') ->> 'value')::bigint, 5750000::bigint, 'Báo cáo M03: doanh số Mới ÷ HS mới');
select is((select (m ->> 'hs_new')::int from jsonb_array_elements(pg_temp.kq('M01_DOANH_SO') -> 'series' -> 'months12') m where m ->> 'month' = '2025-09-01'),
  2, 'Báo cáo 12 tháng: HS mới của tháng đếm học sinh khác nhau');
reset role;
create function pg_temp.hs_test() returns bigint language sql stable security definer as $$
  select hs from app.bckd_hs_new('2025-09-01', '2025-09-30', array[(select id from app.branch where code = 'CS5')]) $$;
create function pg_temp.n_gross() returns integer language sql stable security definer as $$
  select count(*)::int from app.bckd_lines('2025-09-01', '2025-09-30', array[(select id from app.branch where code = 'CS5')]) where gross_amount > 0 $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select is(pg_temp.hs_test(), 0::bigint, 'Tỉ lệ chốt sau test: HS mới không cộng doanh số lịch sử');
select is(pg_temp.n_gross(), 0,
  'Báo cáo M04: dòng lịch sử không có giá gốc nên không vào chiết khấu');
select is((pg_temp.kq('M01_DOANH_SO') ->> 'value')::bigint, 15500000::bigint, 'Báo cáo chạy lại sau khi nạp lại vẫn không nhân đôi');
select is((select (app.report_business('T2', 'KET_QUA', '2025-10-01', '2025-10-31', (select id from app.branch where code = 'CS5'), 'prev', false)
                   -> 'metrics' -> 'M01_DOANH_SO' ->> 'value')::bigint), 0::bigint, 'Báo cáo: tháng khác không có dòng lịch sử thì không cộng');

select * from finish();
rollback;
