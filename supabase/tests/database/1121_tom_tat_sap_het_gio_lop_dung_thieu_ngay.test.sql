-- Mig 1121 (Chat 19:16 26/12, Tester 18:57, 19:07): thẻ tóm tắt hồ sơ học sinh (nhãn «Sắp hết giờ» ghi giờ của ghi danh sắp hết,
-- cờ «Cần kiểm giờ») và danh sách học sinh của lớp hiện em Dừng nạp thiếu ngày dừng là «Đã rời lớp». Dữ liệu giả, mã lớp giả 9Z97.
-- Dựng như bài 1098.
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
create function pg_temp.n(p_sql text) returns numeric language plpgsql security definer as $$ declare v numeric; begin execute p_sql into v; return v; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
create temp table ucs (key text primary key, cs text not null);
insert into u (key) values ('admin'), ('c5'), ('c4');
insert into ucs values ('admin', 'CS5'), ('c5', 'CS5'), ('c4', 'CS4');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@gio1121.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@gio1121.hoamatoan.invalid', (select b.id from app.branch b join ucs on ucs.cs = b.code where ucs.key = u.key), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, unnest(array['VAN_HANH_LOP', 'SAP_HET_GIO']) m
  where code in ('CS4', 'CS5') on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code in ('CS4', 'CS5')
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1121-1","ho_ten":"Phụ huynh giả","sdt":"0901097001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1121-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0901097001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1121-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0901097001","khoi":"9","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1121-3","ho_ten":"Em Giả Ba","ngay_sinh":"2011-01-01","sdt_ph":"0901097001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '3', 'Học sinh nền nạp được');

create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.s(p_ref text) returns uuid language sql security definer as $$ select id from app.student where legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

select is((select app.import_training_records('LOP', jsonb_build_array(
          jsonb_build_object('row', 2, 'ma_lop_cu', '9Z97-A', 'loai_lop', 'Lớp riêng', 'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
            'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5', 'so_buoi', '40', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627'),
          jsonb_build_object('row', 3, 'ma_lop_cu', '9Z97-B', 'loai_lop', 'Lớp riêng', 'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 4 (18h00-19h30)',
            'ngay_khai_giang', '2026-03-04', 'tinh_trang', 'Đang chạy', 'co_so', 'CS4', 'so_buoi', '40', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627')),
          true, 'lop.csv') ->> 'imported'), '2', 'Hai lớp Toán nền nạp được');

create temp table gr (j jsonb);
grant all on gr to public;
insert into gr select app.import_training_records('GHI_DANH', jsonb_build_array(
  -- Em Một (hồ sơ CS5): lớp A ở CS5 file âm (sổ giờ 0, dấu «Cần kiểm giờ», Hết giờ); lớp B ở CS4 còn 40 giờ (không sắp hết).
  jsonb_build_object('row', 2, 'ma_ghi_danh_cu', 'GD1121-HET', 'hoc_sinh_ma_cu', 'HS1121-1', 'ma_lop_cu', '9Z97-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '36', 'gio_con_lai', '-6', 'hoc_phi_con_du_dong', '0'),
  jsonb_build_object('row', 3, 'ma_ghi_danh_cu', 'GD1121-CON', 'hoc_sinh_ma_cu', 'HS1121-1', 'ma_lop_cu', '9Z97-B', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-04', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '60', 'gio_da_hoc', '20', 'gio_con_lai', '40', 'hoc_phi_con_du_dong', '0'),
  -- Em Hai: ghi danh thường ở lớp A.
  jsonb_build_object('row', 4, 'ma_ghi_danh_cu', 'GD1121-OK', 'hoc_sinh_ma_cu', 'HS1121-2', 'ma_lop_cu', '9Z97-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '60', 'gio_da_hoc', '10', 'gio_con_lai', '50', 'hoc_phi_con_du_dong', '0'),
  -- Em Ba: Dừng ở lớp A, file để trống ngày dừng (mig 947: vẫn nạp, không có dòng xếp lớp).
  jsonb_build_object('row', 5, 'ma_ghi_danh_cu', 'GD1121-DUNG', 'hoc_sinh_ma_cu', 'HS1121-3', 'ma_lop_cu', '9Z97-A', 'tinh_trang_moi', 'Dừng',
    'ngay_dung', '', 'ly_do_dung', 'Khó khăn tài chính', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '30', 'gio_con_lai', '0',
    'hoc_phi_con_du_dong', '0')
), true, 'gd.csv');
select is((select (j ->> 'imported')::int from gr), 4, 'Bốn ghi danh nền nạp được');

-- ================= (1) Thẻ tóm tắt hồ sơ học sinh =================
select is(app.get_student_summary(pg_temp.s('HS1121-1')) ->> 'expiring', 'true', 'Dựng: em Một có ghi danh hết giờ');
select is((app.get_student_summary(pg_temp.s('HS1121-1')) ->> 'hours_left')::numeric, 40::numeric,
          'Ô «Giờ còn lại» vẫn là tổng giờ còn của mọi ghi danh (0 + 40)');
select is((app.get_student_summary(pg_temp.s('HS1121-1')) ->> 'expiring_hours')::numeric,
          -- record_expiring là hàm trong (không cấp cho người dùng): đọc bằng quyền chủ bài kiểm.
          pg_temp.n(format('select min(x.hours_left) from app.record_expiring(array[%L]::uuid[]) x', pg_temp.s('HS1121-1'))),
          'Đúng: nhãn «Sắp hết giờ» lấy giờ của ghi danh sắp hết (ít nhất), cùng phép với cờ');
select is((app.get_student_summary(pg_temp.s('HS1121-1')) ->> 'expiring_hours')::numeric, 0::numeric,
          'Đúng: nhãn không ghi tổng 40 giờ mà ghi 0 giờ của ghi danh hết giờ');
select is(app.get_student_summary(pg_temp.s('HS1121-2')) -> 'expiring_hours', 'null'::jsonb, 'Em không sắp hết giờ thì không có số của nhãn');
select is(app.get_student_summary(pg_temp.s('HS1121-1')) ->> 'hours_check', 'true', 'Đúng: em có ghi danh mang dấu «Cần kiểm giờ» thì thẻ có cờ');
select is(app.get_student_summary(pg_temp.s('HS1121-2')) ->> 'hours_check', 'false', 'Chặn: em không có dấu thì thẻ không có cờ');

-- Chặn theo phạm vi (Code B 19:47): CSKH phạm vi CO_SO (như bài 1109).
select pg_temp.sudo($$update app.permission set scope_code = 'CO_SO' where role_code = 'CSKH' and module_code = 'STUDENT' and action_code = 'XEM'$$);
select pg_temp.claims(pg_temp.uid('c5'), 'aal1');
select is((app.get_student_summary(pg_temp.s('HS1121-1')) ->> 'expiring_hours')::numeric, 0::numeric,
          'Đúng: CSKH cơ sở của học sinh thấy số giờ của ghi danh hết giờ');
select is(app.get_student_summary(pg_temp.s('HS1121-1')) ->> 'hours_check', 'true', 'Đúng: CSKH cơ sở của học sinh thấy cờ «Cần kiểm giờ»');
select pg_temp.claims(pg_temp.uid('c4'), 'aal1');
select is(app.get_student_summary(pg_temp.s('HS1121-1')) -> 'expiring_hours', 'null'::jsonb,
          'Chặn: CSKH cơ sở khác (chỉ thấy lớp B) không thấy số giờ của ghi danh hết giờ ở CS5');
select is(app.get_student_summary(pg_temp.s('HS1121-1')) ->> 'hours_check', 'false',
          'Chặn: CSKH cơ sở khác không thấy dấu «Cần kiểm giờ» của ghi danh ở CS5');
-- Phạm vi được phân công (như giáo viên dạy lớp, mig 1098): không thấy dấu.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select pg_temp.sudo($$update app.permission set scope_code = 'DUOC_PHAN_CONG' where role_code = 'CSKH' and module_code = 'STUDENT' and action_code = 'XEM'$$);
select pg_temp.sudo(format($$update app.class_slot set teacher_id = %L where class_id = %L$$, pg_temp.uid('c5'), (pg_temp.c('9Z97-A')).id));
select pg_temp.claims(pg_temp.uid('c5'), 'aal1');
select is(app.get_student_summary(pg_temp.s('HS1121-1')) ->> 'hours_check', 'false', 'Chặn: phạm vi được phân công không thấy cờ «Cần kiểm giờ»');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

select lives_ok($$select app.mark_enrollment_hours_checked((pg_temp.e('GD1121-HET')).id, 'Đối lại sổ điểm danh Toán')$$, 'Quản trị bấm «Đã kiểm»');
select is(app.get_student_summary(pg_temp.s('HS1121-1')) ->> 'hours_check', 'false', 'Đã kiểm: thẻ bỏ cờ «Cần kiểm giờ»');

-- ================= (3) Danh sách học sinh của lớp: em Dừng thiếu ngày =================
create function pg_temp.class_row(p_ref text, p_filters jsonb default '{}'::jsonb) returns jsonb language sql stable as $$
  select r from jsonb_array_elements(app.list_class_students((pg_temp.c('9Z97-A')).id, p_filters) -> 'rows') r
   where r ->> 'enrollment_id' = (pg_temp.e(p_ref)).id::text $$;
create function pg_temp.state_count(p_state text) returns int language sql stable as $$
  select (g ->> 'count')::int from jsonb_array_elements(app.class_student_group_counts((pg_temp.c('9Z97-A')).id, '{}'::jsonb, array['state']) -> 'groups') g
   where g ->> 'k1' = p_state $$;
grant execute on all functions in schema pg_temp to public;

select is(pg_temp.n(format('select count(*) from app.enrollment_class where enrollment_id = %L', (pg_temp.e('GD1121-DUNG')).id)), 0::numeric,
          'Dựng: ghi danh Dừng thiếu ngày không có dòng xếp lớp (mig 947)');
select ok(pg_temp.class_row('GD1121-DUNG') is not null, 'Đúng: em Dừng thiếu ngày dừng có trong danh sách học sinh của lớp');
select is(pg_temp.class_row('GD1121-DUNG') ->> 'left', 'true', 'Đúng: dòng mang cờ đã rời lớp');
select is(pg_temp.class_row('GD1121-DUNG') -> 'end_date', 'null'::jsonb, 'Đúng: ngày rời để trống, không đoán ngày');
select is(pg_temp.class_row('GD1121-DUNG') ->> 'enrollment_status', 'DUNG', 'Dòng giữ tình trạng ghi danh Dừng');
select ok(pg_temp.class_row('GD1121-DUNG', '{"state": ["DA_ROI"]}') is not null, 'Lọc «Đã rời lớp»: có em Dừng thiếu ngày');
select ok(pg_temp.class_row('GD1121-DUNG', '{"state": ["DANG_HOC"]}') is null, 'Chặn: lọc «Chưa rời lớp» không có em Dừng thiếu ngày');
select is(pg_temp.class_row('GD1121-OK') ->> 'left', 'false', 'Em đang học không mang cờ đã rời');
select is(pg_temp.state_count('DA_ROI'), 1, 'Group By Tình trạng: «Đã rời lớp» đếm em Dừng thiếu ngày, khớp danh sách');
select is(pg_temp.state_count('DANG_HOC'), 2, 'Group By Tình trạng: «Chưa rời lớp» không đổi');
select is((app.list_class_students((pg_temp.c('9Z97-A')).id) ->> 'total')::int, 3, 'Tổng số dòng của danh sách khớp Group By');
select is((app.list_class_students((pg_temp.c('9Z97-A')).id, '{}'::jsonb, 'start_desc') -> 'rows' -> 2 ->> 'enrollment_id'),
          (pg_temp.e('GD1121-DUNG')).id::text, 'Sắp ngày vào mới nhất: dòng không có ngày vào xuống cuối');

-- Hàm nội bộ không cho người dùng gọi thẳng.
select throws_ok($$select * from app.class_placement_rows((pg_temp.c('9Z97-A')).id)$$, '42501', null,
          'Chặn: người dùng không gọi thẳng được app.class_placement_rows');

select * from finish();
rollback;
