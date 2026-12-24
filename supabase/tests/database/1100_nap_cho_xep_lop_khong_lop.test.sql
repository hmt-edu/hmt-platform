-- Mig 1100 (Chat 17:45, 21:00 24/12): nạp ghi danh Chờ xếp lớp KHÔNG lớp: khoá mã ghi danh cũ, môn bắt buộc, cơ sở theo học sinh.
-- Dữ liệu giả, mã lớp giả 9Z97.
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
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1100.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1100.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1100-1","ho_ten":"Phụ huynh giả","sdt":"0900110001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1100-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0900110001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1100-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0900110001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');

-- Hàm phụ tạo dưới vai chủ (postgres).
reset role;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.k(p_ref text) returns app.legacy_enrollment_check language sql security definer as
  $$ select k.* from app.legacy_enrollment_check k join app.enrollment e on e.id = k.enrollment_id where e.legacy_ref = p_ref $$;
create function pg_temp.xep(p_ref text) returns integer language sql security definer as
  $$ select count(*)::integer from app.enrollment_class x join app.enrollment e on e.id = x.enrollment_id where e.legacy_ref = p_ref $$;
create function pg_temp.so(p_ref text) returns integer language sql security definer as
  $$ select count(*)::integer from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.ln(p_ref text) returns app.sales_order_line language sql security definer as
  $$ select l.* from app.sales_order_line l join app.enrollment e on e.order_line_id = l.id where e.legacy_ref = p_ref $$;
create function pg_temp.mon() returns text language sql security definer as
  $$ select name from app.catalog_item where catalog_code = 'SUBJECT' and is_active order by sort_order limit 1 $$;
create function pg_temp.mon_code() returns text language sql security definer as
  $$ select code from app.catalog_item where catalog_code = 'SUBJECT' and is_active order by sort_order limit 1 $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS1100-1', 'ma_lop_cu', '', 'tinh_trang_moi', 'Chờ xếp lớp', 'mon', pg_temp.mon(),
    'thoi_luong_buoi', '', 'gio_du_kien', '', 'gio_da_hoc', '', 'gio_con_lai', '', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on all functions in schema pg_temp to public;
create temp table gr (j jsonb);
grant all on gr to public;
create temp table gr2 (j jsonb);
grant all on gr2 to public;
create temp table rows1100 (j jsonb);
grant all on rows1100 to public;
insert into rows1100 values (jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD1100-KL"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD1100-KL-TIEN","hoc_sinh_ma_cu":"HS1100-2","hoc_phi_con_du_dong":"2400000"}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD1100-DH","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-03-02"}'),
  pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD1100-TRONG-TT","tinh_trang_moi":""}'),
  pg_temp.gd(6, '{}'),
  pg_temp.gd(7, '{"ma_ghi_danh_cu":"GD1100-KHONG-MON","mon":""}'),
  pg_temp.gd(8, '{"ma_ghi_danh_cu":"GD1100-MON-SAI","mon":"Môn không có 1100"}'),
  pg_temp.gd(9, '{"ma_ghi_danh_cu":"GD1100-CO-GIO","hoc_sinh_ma_cu":"HS1100-2","gio_du_kien":"20","gio_da_hoc":"0","gio_con_lai":"20","hoc_phi_con_du_dong":"4000000"}')
));
insert into gr select app.import_training_records('GHI_DANH', (select j from rows1100), true, 'gd.csv');

-- K1, K4: Chờ xếp lớp không lớp nạp được, theo cơ sở của học sinh, không xếp lớp.
select is(pg_temp.line((select j from gr), 2, 'status'), 'HOP_LE', 'K1: Chờ xếp lớp để trống ma_lop_cu nạp được');
select ok(pg_temp.line((select j from gr), 2, 'warnings') like '%[CHO_XEP_LOP_KHONG_LOP]%', 'K1: cảnh báo cần xếp lớp sau');
select is((pg_temp.e('GD1100-KL')).status_code, 'CHO_XEP_LOP', 'K1: tình trạng Chờ xếp lớp');
select is((pg_temp.e('GD1100-KL')).branch_id, (select id from app.branch where code = 'CS5'), 'K4: cơ sở theo học sinh');
select is((pg_temp.e('GD1100-KL')).subject_code, pg_temp.mon_code(), 'K3: môn lấy từ cột mon');
select is(pg_temp.xep('GD1100-KL'), 0, 'K5: không có dòng xếp lớp');
select is((pg_temp.k('GD1100-KL')).class_id, null::uuid, 'K5: dòng đối chiếu không có lớp');
select is((pg_temp.k('GD1100-KL')).class_legacy_ref, null::text, 'K5: dòng đối chiếu không có mã lớp cũ');
select is((pg_temp.k('GD1100-KL')).hours_unknown, true, 'Trống giờ: «Cần kiểm giờ» như mig 1097');
-- Có tiền chưa có giờ: đơn đầu kỳ 0 giờ (mig 1097).
select is(pg_temp.line((select j from gr), 3, 'status'), 'HOP_LE', 'Không lớp có tiền: nạp được');
select is((pg_temp.ln('GD1100-KL-TIEN')).quantity, 0::numeric, 'Không lớp có tiền: đơn đầu kỳ 0 giờ');
select is((pg_temp.ln('GD1100-KL-TIEN')).opening_amount, 2400000::bigint, 'Không lớp có tiền: giữ đúng tiền');
select is(pg_temp.line((select j from gr), 9, 'status'), 'HOP_LE', 'Không lớp có giờ: nạp được');
select is((pg_temp.ln('GD1100-CO-GIO')).quantity, 20::numeric, 'Không lớp có giờ: đơn đầu kỳ đúng giờ của file');
select is((pg_temp.k('GD1100-CO-GIO')).hours_unknown, false, 'Không lớp có giờ: không bật cờ');

-- Chặn như cũ.
select is(pg_temp.line((select j from gr), 4, 'error_code'), 'HMT_NAP_THIEU_COT', 'Chặn K1: Đang học mà trống lớp');
select is(pg_temp.line((select j from gr), 5, 'error_code'), 'HMT_NAP_THIEU_COT', 'Chặn K1: tình trạng trống mà trống lớp');
select is(pg_temp.line((select j from gr), 6, 'error_code'), 'HMT_NAP_THIEU_COT', 'Chặn K2: không lớp mà không có mã ghi danh cũ');
select is(pg_temp.line((select j from gr), 7, 'error_code'), 'HMT_NAP_THIEU_COT', 'Chặn K3: không lớp mà trống môn');
select is(pg_temp.line((select j from gr), 8, 'error_code'), 'HMT_NAP_MON_SAI', 'Chặn K3: môn không có trong danh mục');
select is(pg_temp.so('GD1100-DH') + pg_temp.so('GD1100-TRONG-TT') + pg_temp.so('GD1100-KHONG-MON') + pg_temp.so('GD1100-MON-SAI'), 0, 'Dòng bị chặn không ghi');

-- K2: nạp lại không trùng.
insert into gr2 select app.import_training_records('GHI_DANH', (select j from rows1100), true, 'gd-lai.csv');
select is(pg_temp.line((select j from gr2), 2, 'status'), 'TRUNG', 'K2: nạp lại báo Trùng theo mã ghi danh cũ');
select is(pg_temp.so('GD1100-KL') + pg_temp.so('GD1100-KL-TIEN'), 2, 'K2: nạp lại không sinh ghi danh thứ hai');

select * from finish();
rollback;
