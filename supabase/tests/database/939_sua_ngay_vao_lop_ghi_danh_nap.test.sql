-- Mig 939 (Chat 13:17 22/12): app.update_enrollment_start_dates sửa ngày vào lớp của ghi danh đã nạp. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap939.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap939.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, học sinh, một lớp mở (Thứ 2, buổi từ ngày chốt 04/01/2027).
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH939-1","ho_ten":"Phụ huynh giả","sdt":"0900939001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS939-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900939001","khoi":"6","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '1', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L939-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"},
 {"row":3,"ma_lop_cu":"L939-B","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 3 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '2', 'Lớp nền nạp được');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS939-1', 'ma_lop_cu', 'L939-A', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on function pg_temp.gd(integer, jsonb) to public;
-- 1 sửa, 2 xem trước, DD đã điểm danh, CHOT lớp B có buổi đã chốt, ROI đã rời lớp,
-- HCP lớp B vào 06/01/2027 (sau buổi chốt) có buổi Huỷ có tính phí 12/01, HAI có thêm dòng xếp lớp đã đóng ở lớp B cùng ngày vào,
-- XEP Đã xếp lớp trống ngày (dòng xếp lớp = ngày chốt 04/01/2027), DUNG Dừng trống ngày (không có dòng xếp lớp).
select is((select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD939-1"}'), pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD939-2"}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD939-DD"}'), pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD939-CHOT","ma_lop_cu":"L939-B"}'),
  pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD939-ROI"}'),
  pg_temp.gd(7, '{"ma_ghi_danh_cu":"GD939-HCP","ma_lop_cu":"L939-B","ngay_vao_lop":"2027-01-06"}'),
  pg_temp.gd(8, '{"ma_ghi_danh_cu":"GD939-HAI"}'),
  pg_temp.gd(9, '{"ma_ghi_danh_cu":"GD939-XEP","tinh_trang_moi":"Đã xếp lớp","ngay_vao_lop":""}'),
  pg_temp.gd(10, '{"ma_ghi_danh_cu":"GD939-DUNG","tinh_trang_moi":"Dừng","ngay_vao_lop":"","ngay_dung":"2026-11-20","ly_do_dung":"Khó khăn tài chính",
    "gio_da_hoc":"30","gio_con_lai":"0"}')), true, 'gd.csv') ->> 'imported'), '9', 'Nền: 9 ghi danh nạp');
reset role;
create function pg_temp.ed(p_ref text) returns date language sql stable security definer as $$
  select start_date from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.cd(p_ref text) returns date language sql stable security definer as $$
  select ec.start_date from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.legacy_ref = p_ref
   order by ec.created_at limit 1 $$;
create function pg_temp.upd(p_rows jsonb, p_dry boolean) returns jsonb language plpgsql as $$
begin return app.update_enrollment_start_dates(p_rows, p_dry); end $$;
create function pg_temp.r1(p_ref text, p_day text) returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('row', 2, 'ma_ghi_danh_cu', p_ref, 'ngay_vao_lop', p_day)) $$;
grant execute on all functions in schema pg_temp to public;
-- GD939-DD: một dòng điểm danh gắn ghi danh (buổi đầu lớp A). Lớp B: buổi đầu (04/01/2027 là thứ Hai, buổi thứ Ba 05/01) đã chốt.
-- GD939-ROI: dòng xếp lớp đã rời ngày 01/10/2026. Dựng bằng cách tắt trigger trong giao dịch thử.
select pg_temp.sudo($$set local session_replication_role = replica$$);
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id, enrollment_id)
  select s.id, s.class_id, s.branch_id, e.student_id, e.id from app.enrollment e
    join app.class c on c.legacy_ref = 'L939-A'
    join lateral (select * from app.class_session x where x.class_id = c.id order by x.session_date limit 1) s on true
   where e.legacy_ref = 'GD939-DD'$$);
select pg_temp.sudo($$update app.class_session set status_code = 'DA_CHOT'
  where id = (select s.id from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L939-B' order by s.session_date limit 1)$$);
select pg_temp.sudo($$update app.enrollment_class set end_date = '2026-10-01', end_reason = 'KET_THUC'
  where enrollment_id = (select id from app.enrollment where legacy_ref = 'GD939-ROI')$$);
select pg_temp.sudo($$update app.class_session set status_code = 'HUY_CO_PHI'
  where id = (select s.id from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L939-B' order by s.session_date offset 1 limit 1)$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason, created_at)
  select ec.enrollment_id, c.id, ec.branch_id, ec.start_date, '2026-12-31', 'CHUYEN_LOP', ec.created_at + interval '1 second'
    from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id join app.class c on c.legacy_ref = 'L939-B'
   where e.legacy_ref = 'GD939-HAI'$$);
select pg_temp.sudo($$set local session_replication_role = origin$$);

-- ================= Quyền =================
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select pg_temp.upd(pg_temp.r1('GD939-1', '2026-09-01'), false)$$), 'HMT_KHONG_CO_QUYEN',
  'Chặn: người không phải Quản trị không sửa được ngày vào lớp');
reset role;
select is(pg_temp.ed('GD939-1'), '2026-08-01'::date, 'Bị chặn thì không đổi');

-- ================= Chạy thử, ghi thật, chạy lại =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
create temp table r (k text, j jsonb);
grant all on r to public;
insert into r select 'XEM', pg_temp.upd(pg_temp.r1('GD939-2', '2026-09-01'), true);
insert into r select 'MAC', app.update_enrollment_start_dates(pg_temp.r1('GD939-2', '2026-09-01'));
insert into r select 'GHI', pg_temp.upd(pg_temp.r1('GD939-1', '2026-09-01'), false);
insert into r select 'LAI', pg_temp.upd(pg_temp.r1('GD939-1', '2026-09-01'), false);
reset role;
select is((select pg_temp.line(j, 2, 'status') from r where k = 'XEM'), 'DOI', 'Chạy thử: báo sẽ đổi');
select is((select j ->> 'dry' from r where k = 'MAC'), 'true', 'Không truyền p_dry thì là chạy thử');
select is(pg_temp.ed('GD939-2'), '2026-08-01'::date, 'Chạy thử không ghi gì');
select is((select pg_temp.line(j, 2, 'status') from r where k = 'GHI'), 'DOI', 'Ghi thật: DOI');
select is(pg_temp.ed('GD939-1'), '2026-09-01'::date, 'Ghi thật: ngày vào lớp của ghi danh đổi');
select is(pg_temp.cd('GD939-1'), '2026-09-01'::date, 'Ghi thật: dòng xếp lớp đang chép ngày vào lớp đổi theo');
select is((select pg_temp.line(j, 2, 'class_date_changed') from r where k = 'GHI'), 'true', 'Kết quả báo dòng xếp lớp đổi theo');
select is((select pg_temp.line(j, 2, 'status') from r where k = 'LAI'), 'GIU', 'Chạy lại cùng ngày: GIU');
select ok(exists (select from app.audit_log a where a.action = 'U' and a.record_id = (select id from app.enrollment where legacy_ref = 'GD939-1')),
  'Nhật ký chung ghi lần đổi ngày vào lớp');

-- ================= Bị chặn =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(pg_temp.line(pg_temp.upd(pg_temp.r1('GD939-DD', '2026-09-01'), false), 2, 'error_code'), 'HMT_NGAY_VAO_LOP_DA_DIEM_DANH',
  'Chặn: ghi danh đã có điểm danh sau khi nạp');
select is(pg_temp.line(pg_temp.upd(pg_temp.r1('GD939-CHOT', '2027-01-20'), false), 2, 'error_code'), 'HMT_NGAY_VAO_LOP_QUA_BUOI_CHOT',
  'Chặn: ngày mới vượt qua buổi đã chốt của lớp');
select is(pg_temp.line(pg_temp.upd(pg_temp.r1('GD939-CHOT', '2026-12-01'), false), 2, 'status'), 'DOI',
  'Không có buổi chốt giữa ngày cũ và ngày mới: đổi được');
select is((select pg_temp.line(pg_temp.upd(pg_temp.r1('GD939-HCP', '2027-01-20'), false), 2, 'error_code')), 'HMT_NGAY_VAO_LOP_QUA_BUOI_CHOT',
  'Chặn: ngày mới vượt qua buổi Huỷ có tính phí (đã trừ giờ theo ngày cũ)');
select is(pg_temp.line(pg_temp.upd(pg_temp.r1('GD939-HAI', '2027-01-20'), false), 2, 'error_code'), 'HMT_NGAY_VAO_LOP_QUA_BUOI_CHOT',
  'Chặn: một dòng xếp lớp (lớp B) qua buổi chốt thì cả ghi danh không đổi');
select is(pg_temp.line(pg_temp.upd(pg_temp.r1('GD939-ROI', '2026-11-01'), false), 2, 'error_code'), 'HMT_NGAY_VAO_SAU_NGAY_ROI',
  'Chặn: ngày vào lớp mới sau ngày rời lớp');
select is(pg_temp.line(pg_temp.upd(pg_temp.r1('GD939-KHONG', '2026-09-01'), false), 2, 'error_code'), 'HMT_NAP_GHI_DANH_CHUA_CO',
  'Chặn: mã ghi danh cũ không có');
select is(pg_temp.line(pg_temp.upd(pg_temp.r1('GD939-2', '01/09/2026'), false), 2, 'error_code'), 'HMT_NAP_NGAY_SAI', 'Chặn: ngày sai dạng');
select is(pg_temp.line(pg_temp.upd('[{"row":2,"ngay_vao_lop":"2026-09-01"}]'::jsonb, false), 2, 'error_code'), 'HMT_NAP_THIEU_COT',
  'Chặn: thiếu mã ghi danh cũ');
select is(pg_temp.upd(jsonb_build_array(jsonb_build_object('row', 2, 'ma_ghi_danh_cu', 'GD939-2', 'ngay_vao_lop', '2026-08-15'),
                                         jsonb_build_object('row', 3, 'ma_ghi_danh_cu', 'GD939-DD', 'ngay_vao_lop', '2026-08-15')), false) ->> 'doi',
  '1', 'Dòng lỗi không làm hỏng dòng khác');
reset role;
select is(pg_temp.ed('GD939-DD'), '2026-08-01'::date, 'Dòng bị chặn giữ ngày cũ');
select is(pg_temp.cd('GD939-ROI'), '2026-08-01'::date, 'Dòng đã rời lớp bị chặn giữ ngày cũ');
select is(pg_temp.ed('GD939-2'), '2026-08-15'::date, 'Dòng hợp lệ cùng lượt vẫn được ghi');
select is(pg_temp.cd('GD939-HCP'), '2027-01-06'::date, 'Bị chặn vì buổi Huỷ có tính phí: dòng xếp lớp giữ ngày cũ');
select is((select count(*)::integer from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
            where e.legacy_ref = 'GD939-HAI' and ec.start_date = '2026-08-01'), 2, 'Bị chặn: cả hai dòng xếp lớp giữ ngày cũ');

-- ================= Nhiều dòng xếp lớp cùng chép ngày vào lớp =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
insert into r select 'HAI', pg_temp.upd(pg_temp.r1('GD939-HAI', '2026-09-01'), false);
reset role;
select is((select pg_temp.line(j, 2, 'class_rows_changed') from r where k = 'HAI'), '2', 'Kết quả báo hai dòng xếp lớp đổi theo');
select is((select count(*)::integer from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
            where e.legacy_ref = 'GD939-HAI' and ec.start_date = '2026-09-01'), 2, 'Mọi dòng xếp lớp đang chép ngày vào lớp đổi theo');

-- ================= Ghi danh trống ngày vào lớp =================
reset role;
select is(pg_temp.ed('GD939-XEP'), null::date, 'Nền: Đã xếp lớp trống ngày vào lớp');
select is(pg_temp.cd('GD939-XEP'), '2027-01-04'::date, 'Nền: dòng xếp lớp mang ngày chốt số dư của cơ sở');
select ok(not exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.legacy_ref = 'GD939-DUNG'),
  'Nền: Dừng không có dòng xếp lớp');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
insert into r select 'XEP', pg_temp.upd(pg_temp.r1('GD939-XEP', '2026-09-01'), false);
insert into r select 'DUNG', pg_temp.upd(pg_temp.r1('GD939-DUNG', '2026-09-01'), false);
reset role;
select is((select pg_temp.line(j, 2, 'class_rows_changed') from r where k = 'XEP'), '1', 'Trống ngày: báo dòng xếp lớp mang ngày chốt đổi theo');
select is(pg_temp.ed('GD939-XEP'), '2026-09-01'::date, 'Trống ngày: ghi danh có ngày vào lớp');
select is(pg_temp.cd('GD939-XEP'), '2026-09-01'::date, 'Trống ngày: dòng xếp lớp đang mang ngày chốt số dư đổi theo');
select is((select pg_temp.line(j, 2, 'status') from r where k = 'DUNG'), 'DOI', 'Dừng không có dòng xếp lớp: vẫn đổi được');
select is((select pg_temp.line(j, 2, 'class_rows_changed') from r where k = 'DUNG'), '0', 'Dừng không có dòng xếp lớp: không đổi dòng xếp lớp nào');
select is(pg_temp.ed('GD939-DUNG'), '2026-09-01'::date, 'Dừng: ngày vào lớp của ghi danh đổi');

select * from finish();
rollback;
