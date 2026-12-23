-- Mig 959 (Q-130): nạp lớp Đại số / Hình học vào nhóm lớp theo ten_nhom (R-LOP-14); một dòng ghi danh hai lớp thành hai ghi danh (R-GD-14),
-- giờ và học phí chia theo thời lượng buổi, tổng đúng file, phần lẻ dồn Đại. Dữ liệu giả, mã lớp giả 9Z59.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap959.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap959.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH959-1","ho_ten":"Phụ huynh giả","sdt":"0900959001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS959-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0900959001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS959-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0900959001","khoi":"9","co_so":"CS5"},
 {"row":4,"ma_cu":"HS959-3","ho_ten":"Em Giả Ba","ngay_sinh":"2011-01-01","sdt_ph":"0900959001","khoi":"9","co_so":"CS5"},
 {"row":5,"ma_cu":"HS959-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2011-01-01","sdt_ph":"0900959001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '4', 'Học sinh nền nạp được');

create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp chung', 'mon', 'Đại số', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
    'ngay_khai_giang', '2026-07-18', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5', 'phan_loai', 'CB', 'trinh_do', 'A', 'so_buoi', '10', 'nam_hoc', '2627') || p_over $$;
create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Lớp và nhóm lớp =================
create temp table lr (j jsonb);
grant all on lr to public;
insert into lr select app.import_training_records('LOP', jsonb_build_array(
  pg_temp.lop(2, '9Z59-Đ', '{"ten_nhom":"9Z59"}'),
  pg_temp.lop(3, '9Z59-H', '{"ten_nhom":"9Z59","mon":"Hình học","lich_hoc":"Thứ 5 (18h00-20h00)"}'),
  pg_temp.lop(4, '9Z58-H', '{"ten_nhom":"9Z58","mon":"Hình học","lich_hoc":"Thứ 6 (18h00-19h30)"}'),
  pg_temp.lop(5, '9Z59-T', '{"ten_nhom":"9Z59","mon":"Toán"}'),
  pg_temp.lop(6, '9Z59-Đ2', '{"ten_nhom":"9Z59"}'),
  pg_temp.lop(7, '9Z57', '{"mon":"Toán"}')),
  true, 'lop.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from lr), '4/2', 'Lớp: 4 nạp, 2 lỗi (Toán có tên nhóm, nhóm trùng môn)');
select is((pg_temp.c('9Z59-Đ')).group_id, (pg_temp.c('9Z59-H')).group_id, 'Mig 959: lớp Đại và lớp Hình cùng tên nhóm vào một nhóm lớp');
select is(pg_temp.t(format('select display_name || ''|'' || grade_code from app.class_group where id = %L', (pg_temp.c('9Z59-Đ')).group_id)), '9Z59|K09',
          'Mig 959: nhóm tạo theo tên nhóm (mã Excel gốc) và khối của lớp');
select isnt((pg_temp.c('9Z58-H')).group_id, (pg_temp.c('9Z59-H')).group_id, 'Mig 959: tên nhóm khác thì nhóm khác');
select is((pg_temp.c('9Z59-Đ')).subject_code || '/' || (pg_temp.c('9Z59-H')).subject_code, 'DAI/HINH', 'Mig 959: môn Đại số, Hình học theo danh mục');
select is((pg_temp.c('9Z57')).group_id, null, 'Mig 959: lớp không ghi ten_nhom thì không nhóm (như cũ)');
select is(pg_temp.line((select j from lr), 5, 'error_code'), 'HMT_NAP_NHOM_SAI', 'Mig 959 chặn: ten_nhom với lớp không phải Đại, Hình');
select is(pg_temp.line((select j from lr), 6, 'error_code'), 'HMT_LOP_NHOM_TRUNG_MON', 'Mig 959 chặn: nhóm đã có lớp cùng môn (R-LOP-14)');
select is(pg_temp.n($$select count(*) from app.class where legacy_ref like '9Z59-%' and search_text like '%' || app.fold_text('9Z59') || '%'$$), 2::numeric,
          'Mig 959: tìm theo mã Excel gốc ra cả hai lớp');

-- ================= Ghi danh hai lớp =================
create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS959-1', 'ma_lop_cu', '9Z59-Đ', 'ma_lop_cu_2', '9Z59-H', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-08-01', 'thoi_luong_buoi', '1.75', 'gio_du_kien', '35', 'gio_da_hoc', '14', 'gio_con_lai', '21',
    'hoc_phi_con_du_dong', '2100001') || p_over $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.bal(p_ref text) returns numeric language sql security definer as $$
  select app.enrollment_hours_balance(id) from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.tien(p_ref text) returns bigint language sql security definer as $$
  select l.opening_amount from app.enrollment e join app.sales_order_line l on l.id = e.order_line_id where e.legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;
create function pg_temp.file() returns jsonb language sql as $$
  select app.import_training_records('GHI_DANH', jsonb_build_array(
    -- Em học trọn lớp: Đại 1,5 giờ/buổi, Hình 2 giờ/buổi → Hình 4/7.
    pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD959-1"}'),
    -- Em Mix: Đại 9Z59-Đ (1,5 giờ), Hình nhóm khác 9Z58-H (1,5 giờ) → chia đều; giờ, tiền lẻ.
    pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD959-2","hoc_sinh_ma_cu":"HS959-2","ma_lop_cu_2":"9Z58-H","gio_du_kien":"20.01","gio_da_hoc":"10","gio_con_lai":"10.01","hoc_phi_con_du_dong":"1000001"}'),
    -- Em chỉ học một nửa (Hình): một ghi danh, giữ trọn số.
    pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD959-3","hoc_sinh_ma_cu":"HS959-3","ma_lop_cu":"9Z59-H","ma_lop_cu_2":"","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}'),
    -- Bị chặn: đảo hai lớp (ma_lop_cu là Hình).
    pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD959-4","hoc_sinh_ma_cu":"HS959-4","ma_lop_cu":"9Z59-H","ma_lop_cu_2":"9Z59-Đ"}')),
    true, 'gd.csv') $$;
grant execute on function pg_temp.file() to public;
create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select pg_temp.file();

select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from gd), '3/1', 'Ghi danh: 3 dòng nạp, 1 lỗi');
select is((pg_temp.e('GD959-1#DAI')).subject_code || '/' || (pg_temp.e('GD959-1#HINH')).subject_code, 'DAI/HINH',
          'Mig 959 (R-GD-14): em học trọn lớp có hai ghi danh Đại, Hình');
select is(pg_temp.t(format('select string_agg(c.legacy_ref, '','' order by c.subject_code) from app.enrollment_class ec join app.class c on c.id = ec.class_id
                             join app.enrollment e on e.id = ec.enrollment_id where e.legacy_ref like %L', 'GD959-1#%')), '9Z59-Đ,9Z59-H',
          'Mig 959: mỗi ghi danh xếp đúng một lớp của nhóm');
select is(pg_temp.bal('GD959-1#DAI') || '/' || pg_temp.bal('GD959-1#HINH'), '9.00/12.00', 'Mig 959: giờ còn lại chia theo thời lượng buổi (1,5 : 2)');
select is(pg_temp.tien('GD959-1#DAI') + pg_temp.tien('GD959-1#HINH'), 2100001::bigint, 'Mig 959: tổng học phí còn dư hai đơn đầu kỳ đúng bằng file');
select is(pg_temp.tien('GD959-1#HINH'), 1200000::bigint, 'Mig 959: phần Hình cắt bớt, phần lẻ đồng dồn Đại');
select is(pg_temp.t(format('select sum(planned_hours)::numeric(8,2) || ''/'' || sum(studied_hours)::numeric(8,2) || ''/'' || sum(remaining_hours)::numeric(8,2)
                             from app.legacy_enrollment_check x join app.enrollment e on e.id = x.enrollment_id where e.legacy_ref like %L', 'GD959-1#%')),
          '35.00/14.00/21.00', 'Mig 959: dòng đối chiếu hai nửa cộng lại đúng giờ dự kiến, đã học, còn lại của file');
select ok(pg_temp.line((select j from gd), 2, 'warnings') like '%[DAI_HINH]%', 'Mig 959: dòng tách kèm cảnh báo [DAI_HINH]');
-- Em Mix, giờ và tiền lẻ.
select is((pg_temp.e('GD959-2#HINH')).id is not null and (pg_temp.e('GD959-2#DAI')).id is not null, true, 'Mig 959: em Mix có hai ghi danh ở hai nhóm');
select is(pg_temp.t(format('select c.legacy_ref from app.enrollment_class ec join app.class c on c.id = ec.class_id where ec.enrollment_id = %L',
                           (pg_temp.e('GD959-2#HINH')).id)), '9Z58-H', 'Mig 959: em Mix xếp lớp Hình của nhóm khác');
select is(pg_temp.bal('GD959-2#DAI') || '/' || pg_temp.bal('GD959-2#HINH'), '5.01/5.00', 'Mig 959: giờ lẻ dồn Đại, tổng đúng file');
select is(pg_temp.tien('GD959-2#DAI') || '/' || pg_temp.tien('GD959-2#HINH'), '500001/500000', 'Mig 959: tiền lẻ dồn Đại, tổng đúng file');
-- Một nửa.
select is(pg_temp.bal('GD959-3'), 18::numeric, 'Mig 959: em chỉ học một nửa giữ trọn giờ, một ghi danh như cũ');
select is(pg_temp.n($$select count(*) from app.enrollment where legacy_ref like 'GD959-3%'$$), 1::numeric, 'Mig 959: em một nửa chỉ một ghi danh');
-- Bị chặn.
select is(pg_temp.line((select j from gd), 5, 'error_code'), 'HMT_NAP_DAI_HINH_SAI', 'Mig 959 chặn: ma_lop_cu phải là lớp Đại, ma_lop_cu_2 lớp Hình');
select is(pg_temp.n($$select count(*) from app.enrollment where legacy_ref like 'GD959-4%'$$), 0::numeric, 'Mig 959 chặn: dòng lỗi không ghi nửa nào');

-- ================= Nạp lại hai lần không đổi thêm =================
create temp table lai (k integer, j jsonb);
grant all on lai to public;
insert into lai select 0, app.import_training_records('LOP', jsonb_build_array(pg_temp.lop(2, '9Z59-Đ', '{"ten_nhom":"9Z59"}')), true, 'lop2.csv');
insert into lai select 1, pg_temp.file();
insert into lai select 2, pg_temp.file();
select is((select string_agg((j ->> 'imported') || '/' || (j ->> 'duplicates'), ' ' order by k) from lai where k > 0), '0/3 0/3', 'Mig 959: nạp lại hai lần, ba dòng đều Trùng');
select is(pg_temp.n($$select count(*) from app.enrollment where legacy_ref like 'GD959-%'$$), 5::numeric, 'Mig 959: nạp lại không thêm ghi danh (5 ghi danh)');
select is(pg_temp.bal('GD959-1#DAI') + pg_temp.bal('GD959-1#HINH'), 21::numeric, 'Mig 959: nạp lại không đổi giờ');
select is(pg_temp.n($$select count(*) from app.class_group where display_name in ('9Z59', '9Z58')$$), 2::numeric, 'Mig 959: không tạo nhóm thứ hai');

select * from finish();
rollback;
