-- Mig 961 (Q-127): «Đóng» trên Sheet là ngừng tuyển, lớp vẫn chạy. Nạp lại ghi danh đã về Chờ xếp lớp vì lớp từng báo HMT_NAP_LOP_DONG:
-- lớp nay đã nạp thì gắn vào lớp với ngày vào lớp, tình trạng như file. Dữ liệu giả.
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
insert into u (key) values ('admin'), ('admin2');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap961.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap961.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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


select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH961-1","ho_ten":"Phụ huynh giả","sdt":"0900961001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS961-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900961001","khoi":"6","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '1', 'Học sinh nền nạp được');

create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp chung', 'mon', 'Toán', 'khoi', '6', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
    'ngay_khai_giang', '2026-07-18', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5', 'phan_loai', 'CB', 'trinh_do', 'A', 'so_buoi', '10', 'nam_hoc', '2627') || p_over $$;
create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS961-1', 'ma_lop_cu', 'L961-SAU', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '1800000') || p_over $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.ec(p_ref text) returns bigint language sql security definer as $$
  select count(*) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.legacy_ref = p_ref $$;
create function pg_temp.hold(p_ref text) returns bigint language sql security definer as $$
  select count(*) from app.enrollment_hold h join app.enrollment e on e.id = h.enrollment_id where e.legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

-- Trạng thái cũ (nạp staging trước Q-127): lớp L961-SAU file ghi «Đã đóng» → không nạp, ghi danh về Chờ xếp lớp.
-- Lớp L961-MO mở bình thường: ghi danh file ghi Chờ xếp lớp (không phải vì lớp đóng).
create temp table cu (j jsonb);
grant all on cu to public;
insert into cu select app.import_training_records('LOP', jsonb_build_array(pg_temp.lop(2, 'L961-SAU', '{"tinh_trang":"Đã đóng"}'), pg_temp.lop(3, 'L961-MO')),
  true, 'lop-cu.csv');
select is(pg_temp.line((select j from cu), 2, 'error_code'), 'HMT_NAP_LOP_DONG', 'Nền: lớp ghi Đã đóng không nạp');
create function pg_temp.lai(p_file text, p_mo_status text default 'Đang học') returns jsonb language sql as $$
  select app.import_training_records('GHI_DANH', jsonb_build_array(
    pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD961-HOC"}'),
    pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD961-BL","tinh_trang_moi":"Bảo lưu","bao_luu_den":"2027-03-01"}'),
    pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD961-XL","tinh_trang_moi":"Đã xếp lớp","ngay_vao_lop":""}'),
    pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD961-SUA"}'),
    pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD961-GIO"}'),
    pg_temp.gd(7, jsonb_build_object('ma_ghi_danh_cu', 'GD961-MO', 'ma_lop_cu', 'L961-MO', 'tinh_trang_moi', p_mo_status))),
    true, p_file) $$;
grant execute on function pg_temp.lai(text, text) to public;
insert into cu select pg_temp.lai('gd-cu.csv', 'Chờ xếp lớp');
select is(pg_temp.n($$select count(*) from app.enrollment where legacy_ref like 'GD961-%' and status_code = 'CHO_XEP_LOP'$$), 6::numeric,
          'Nền: 6 ghi danh Chờ xếp lớp');
-- Q-127: file mới ghi lớp «Đang chạy» (bộ gom quy đổi «Đóng» → «Đang chạy»): lớp nạp được, Đã duyệt, có buổi.
insert into cu select app.import_training_records('LOP', jsonb_build_array(pg_temp.lop(2, 'L961-SAU')), true, 'lop-moi.csv');
select is((pg_temp.c('L961-SAU')).status_code, 'DA_DUYET', 'Nền: nạp lại lớp ở Đang chạy, lớp Đã duyệt');
-- GD961-SUA có người khác sửa tay; GD961-GIO có giờ phát sinh.
select pg_temp.claims(pg_temp.uid('admin2'), 'aal2');
select pg_temp.sudo($$update app.enrollment set start_date = '2026-08-02' where legacy_ref = 'GD961-SUA'$$);
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, reason_code, note)
  select id, branch_id, 'DIEU_CHINH', 1, 'KHAC', 'Giả' from app.enrollment where legacy_ref = 'GD961-GIO'$$);

-- Chặn: ngoài staging chỉ Cần xem.
create temp table lai1 (j jsonb);
grant all on lai1 to public;
insert into lai1 select pg_temp.lai('lai1.csv');
select ok(pg_temp.line((select j from lai1), 2, 'warnings') like '%Cần xem: lớp nay đã nạp%không phải staging%', 'Mig 961 chặn: ngoài staging chỉ cảnh báo Cần xem');
select is((pg_temp.e('GD961-HOC')).status_code, 'CHO_XEP_LOP', 'Mig 961 chặn: ngoài staging ghi danh giữ Chờ xếp lớp');

select pg_temp.sudo($$insert into app.deployment_env (env_code) values ('STAGING')$$);
create temp table lai2 (j jsonb);
grant all on lai2 to public;
insert into lai2 select pg_temp.lai('lai2.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'duplicates') from lai2), '0/6', 'Mig 961: nạp lại, sáu dòng vẫn đếm Trùng');
select ok(pg_temp.line((select j from lai2), 2, 'warnings') like '%Đã sửa: Chờ xếp lớp → gắn vào lớp đã nạp%', 'Mig 961: đủ điều kiện thì cảnh báo Đã sửa');
select is((pg_temp.e('GD961-HOC')).status_code, 'DANG_HOC', 'Mig 961: gắn lại, Đang học như file');
select is((pg_temp.e('GD961-BL')).status_code, 'BAO_LUU', 'Mig 961: gắn lại, Bảo lưu như file');
select is((pg_temp.e('GD961-XL')).status_code, 'DA_XEP_LOP', 'Mig 961: gắn lại, Đã xếp lớp như file');
select is(pg_temp.t(format('select c.legacy_ref || ''|'' || ec.start_date from app.enrollment_class ec join app.class c on c.id = ec.class_id where ec.enrollment_id = %L',
                           (pg_temp.e('GD961-HOC')).id)), 'L961-SAU|2026-08-01', 'Mig 961: dòng xếp lớp đúng lớp, ngày vào lớp như file');
select is((pg_temp.e('GD961-HOC')).start_date::text, '2026-08-01', 'Mig 961: ngày vào lớp của ghi danh như file');
select is(pg_temp.hold('GD961-BL'), 1::bigint, 'Mig 961: gắn lại Bảo lưu có phiếu bảo lưu');
select is(app.enrollment_hours_balance((pg_temp.e('GD961-HOC')).id), 18::numeric, 'Mig 961: gắn lại giữ giờ còn lại');
select is((select status_code from app.sales_order where id = (pg_temp.e('GD961-HOC')).order_id), 'DA_DUYET', 'Mig 961: gắn lại giữ đơn đầu kỳ');
select is(pg_temp.t(format('select c.legacy_ref from app.legacy_enrollment_check x join app.class c on c.id = x.class_id where x.enrollment_id = %L',
                           (pg_temp.e('GD961-HOC')).id)), 'L961-SAU', 'Mig 961: dòng đối chiếu trỏ lớp');
-- Chặn.
select ok(pg_temp.line((select j from lai2), 5, 'warnings') like '%chưa gắn lại (ghi danh đã có người sửa)%', 'Mig 961 chặn: ghi danh có người sửa tay thì Cần xem');
select is((pg_temp.e('GD961-SUA')).status_code, 'CHO_XEP_LOP', 'Mig 961 chặn: ghi danh có người sửa tay không bị gắn lại');
select ok(pg_temp.line((select j from lai2), 6, 'warnings') like '%chưa gắn lại%giờ phát sinh%', 'Mig 961 chặn: ghi danh có giờ phát sinh thì Cần xem');
select is((pg_temp.e('GD961-GIO')).status_code, 'CHO_XEP_LOP', 'Mig 961 chặn: ghi danh có giờ phát sinh không bị gắn lại');
select is(pg_temp.line((select j from lai2), 7, 'warnings'), '[]', 'Mig 961 chặn: lớp chưa từng báo lớp đóng thì không đụng ghi danh Chờ xếp lớp');
select is((pg_temp.e('GD961-MO')).status_code, 'CHO_XEP_LOP', 'Mig 961 chặn: ghi danh Chờ xếp lớp của lớp mở giữ nguyên');

-- Nạp lại lần nữa: không đổi thêm.
create temp table lai3 (j jsonb);
grant all on lai3 to public;
insert into lai3 select pg_temp.lai('lai3.csv');
select is(pg_temp.line((select j from lai3), 2, 'warnings'), '[]', 'Mig 961: nạp lại lần nữa không sửa lại ghi danh đã gắn');
select is(pg_temp.ec('GD961-HOC') + pg_temp.ec('GD961-BL') + pg_temp.ec('GD961-XL'), 3::bigint, 'Mig 961: không thêm dòng xếp lớp thứ hai');
select is(pg_temp.hold('GD961-BL'), 1::bigint, 'Mig 961: không thêm phiếu bảo lưu thứ hai');

select * from finish();
rollback;
