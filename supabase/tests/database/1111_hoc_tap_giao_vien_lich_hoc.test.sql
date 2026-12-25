-- Mig 1111 (Tester 15:39, Chat 15:41 25/12): tab Học tập hồ sơ học sinh hiện Giáo viên, Lịch học của lớp đang xếp (app.enrollment_list trả
-- class_teacher_names, class_schedule). Em đã rời lớp thì trống. Tuyển sinh (không đọc được bảng tài khoản) vẫn thấy tên giáo viên.
-- Dữ liệu giả, mã lớp giả 9Z99. Dựng như bài 1087.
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
insert into u (key) values ('admin'), ('gv'), ('sale');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1111.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1111.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' when 'gv' then 'TEACHER' else 'SALES' end from u;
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

create function pg_temp.d(p_off integer) returns text language sql stable as
  $$ select to_char((now() at time zone 'Asia/Ho_Chi_Minh')::date + p_off, 'YYYY-MM-DD') $$;
grant execute on all functions in schema pg_temp to public;

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1111-1","ho_ten":"Phụ huynh giả","sdt":"0901111101","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1111-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0901111101","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1111-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0901111101","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');

create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Lớp còn chạy =================
select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z11-A', 'loai_lop', 'Lớp riêng',
          'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
          'so_buoi', '40', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp còn chạy nạp được');

-- ================= Ghi danh =================
create function pg_temp.gd(p_n integer, p_hs text, p_over jsonb default '{}'::jsonb) returns jsonb language sql stable as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', p_hs, 'ma_lop_cu', '9Z11-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', pg_temp.d(-7), 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '0', 'gio_con_lai', '30',
    'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on all functions in schema pg_temp to public;
create temp table gr (j jsonb);
grant all on gr to public;
insert into gr select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, 'HS1111-1', '{"ma_ghi_danh_cu":"GD1111-DH"}'::jsonb),
  -- Hoàn thành: dòng xếp lớp đã đóng, không còn lớp đang xếp.
  pg_temp.gd(3, 'HS1111-2', jsonb_build_object('ma_ghi_danh_cu', 'GD1111-HT', 'tinh_trang_moi', 'Hoàn thành', 'gio_da_hoc', '30',
                                               'gio_con_lai', '0', 'ngay_dung', pg_temp.d(-1)))
), true, 'gd.csv');
select is((select (j ->> 'imported')::int from gr), 2, 'Hai ghi danh nền nạp được');

-- Khung giờ của lớp có giáo viên giả (bộ nạp không ghép được giáo viên khi file không có mã giáo viên).
select is(pg_temp.n($$select count(*) from app.class_slot where class_id = (select id from app.class where legacy_ref = '9Z11-A') and is_active$$),
          1::numeric, 'Dựng: lớp có một khung giờ đang dùng');
select pg_temp.sudo(format($$update app.class_slot set teacher_id = %L where class_id = (select id from app.class where legacy_ref = '9Z11-A')$$,
                           pg_temp.uid('gv')));

create function pg_temp.row1(p_ref text) returns jsonb language sql stable as $$
  select r from jsonb_array_elements(app.enrollment_list(jsonb_build_object('student_id', (pg_temp.e(p_ref)).student_id)) -> 'rows') r
   where r ->> 'id' = (pg_temp.e(p_ref)).id::text $$;
grant execute on all functions in schema pg_temp to public;

select is(pg_temp.row1('GD1111-DH') ->> 'class_teacher_names', 'Giả gv', 'Đúng: em đang học thấy tên giáo viên của lớp đang xếp');
select is(jsonb_array_length(pg_temp.row1('GD1111-DH') -> 'class_schedule'), 1, 'Đúng: em đang học thấy lịch học của lớp đang xếp');
select is(pg_temp.row1('GD1111-DH') -> 'class_schedule' -> 0 ->> 'start_time', '18:00:00', 'Lịch học mang giờ bắt đầu của khung giờ');
select is(pg_temp.row1('GD1111-HT') ->> 'class_teacher_names', null, 'Chặn: em đã rời lớp không mang giáo viên của lớp cũ');
select is(jsonb_array_length(pg_temp.row1('GD1111-HT') -> 'class_schedule'), 0, 'Chặn: em đã rời lớp không mang lịch của lớp cũ');

-- Tuyển sinh không đọc được bảng tài khoản (RLS ACCOUNT · XEM) nhưng vẫn thấy tên giáo viên: đọc qua app.staff_display_name.
select pg_temp.claims(pg_temp.uid('sale'), 'aal2');
select is((select count(*)::int from app.user_account where id = pg_temp.uid('gv')), 0,
          'Dựng: Tuyển sinh không đọc thẳng được tài khoản giáo viên');
select is(pg_temp.row1('GD1111-DH') ->> 'class_teacher_names', 'Giả gv', 'Đúng: Tuyển sinh vẫn thấy tên giáo viên ở tab Học tập');

select * from finish();
rollback;
