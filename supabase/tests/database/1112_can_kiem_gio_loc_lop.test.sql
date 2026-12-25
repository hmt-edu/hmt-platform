-- Mig 1112 (Chat 16:18 25/12, Q-192): «Cần kiểm giờ» lọc được ở danh sách Học sinh của lớp (LOP-09) và tab Học tập của hồ sơ học sinh. Dựng chép từ bài 1098; dữ liệu giả.
-- Dữ liệu giả, mã lớp giả 9Z98. Dựng như bài 1087.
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
insert into u (key) values ('admin'), ('gv');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@gio1098.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@gio1098.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'gv' then 'TEACHER' else 'ADMIN' end from u;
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


select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1098-1","ho_ten":"Phụ huynh giả","sdt":"0901098001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1098-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0901098001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1098-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0901098001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');

create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z98-A', 'loai_lop', 'Lớp riêng',
          'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
          'so_buoi', '40', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp Toán nền nạp được');

create temp table gr (j jsonb);
grant all on gr to public;
insert into gr select app.import_training_records('GHI_DANH', jsonb_build_array(
  -- Q-192: file ghi giờ còn lại âm 6 giờ: nạp với sổ giờ 0, bật dấu «Cần kiểm giờ».
  jsonb_build_object('row', 2, 'ma_ghi_danh_cu', 'GD1098-AM', 'hoc_sinh_ma_cu', 'HS1098-1', 'ma_lop_cu', '9Z98-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '36', 'gio_con_lai', '-6', 'hoc_phi_con_du_dong', '0'),
  -- Ghi danh thường, không dấu.
  jsonb_build_object('row', 3, 'ma_ghi_danh_cu', 'GD1098-OK', 'hoc_sinh_ma_cu', 'HS1098-2', 'ma_lop_cu', '9Z98-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '10', 'gio_con_lai', '20', 'hoc_phi_con_du_dong', '0')
), true, 'gd.csv');
select is((select (j ->> 'imported')::int from gr), 2, 'Hai ghi danh nền nạp được');

create function pg_temp.row1(p_ref text, p_filters jsonb default '{}'::jsonb) returns jsonb language sql stable as $$
  select r from jsonb_array_elements(app.enrollment_list(jsonb_build_object('branch_id', (pg_temp.e(p_ref)).branch_id) || p_filters, 'code_desc', 100) -> 'rows') r
   where r ->> 'id' = (pg_temp.e(p_ref)).id::text $$;
create function pg_temp.student_row(p_ref text) returns jsonb language sql stable as $$
  select r from jsonb_array_elements(app.list_class_students((pg_temp.c('9Z98-A')).id) -> 'rows') r
   where r ->> 'enrollment_id' = (pg_temp.e(p_ref)).id::text $$;
grant execute on all functions in schema pg_temp to public;

create function pg_temp.cls(p_filters jsonb) returns jsonb language sql stable as $$
  select app.list_class_students((pg_temp.c('9Z98-A')).id, p_filters) $$;
create function pg_temp.has_row(p_res jsonb, p_ref text) returns boolean language sql stable as $$
  select exists (select from jsonb_array_elements(p_res -> 'rows') r where r ->> 'enrollment_id' = (pg_temp.e(p_ref)).id::text) $$;
create function pg_temp.cnt(p_filters jsonb) returns integer language sql stable as $$
  select (app.class_student_group_counts((pg_temp.c('9Z98-A')).id, p_filters, array['state']) ->> 'total')::int $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Danh sách Học sinh của lớp: lọc «Cần kiểm giờ» =================
select ok(pg_temp.has_row(pg_temp.cls('{"hours_check": true}'), 'GD1098-AM'), 'Lớp, lọc «Cần kiểm giờ»: giữ em có dấu');
select ok(not pg_temp.has_row(pg_temp.cls('{"hours_check": true}'), 'GD1098-OK'), 'Chặn: lọc «Cần kiểm giờ» bỏ em không có dấu');
select ok(not pg_temp.has_row(pg_temp.cls('{"hours_check": false}'), 'GD1098-AM'), 'Lọc ngược: bỏ em có dấu');
select ok(pg_temp.has_row(pg_temp.cls('{}'), 'GD1098-AM') and pg_temp.has_row(pg_temp.cls('{}'), 'GD1098-OK'), 'Không lọc: đủ hai em');
select is(pg_temp.cnt('{"hours_check": true}'), 1, 'Group By cùng lọc «Cần kiểm giờ»: số khớp danh sách');
select is(pg_temp.cnt('{}'), 2, 'Group By không lọc: đếm đủ');

-- ================= Tab Học tập của hồ sơ học sinh (app.enrollment_list theo học sinh, mig 1098) =================
select is((app.enrollment_list(jsonb_build_object('student_id', (pg_temp.e('GD1098-AM')).student_id, 'hours_check', true)) ->> 'total')::int, 1,
          'Hồ sơ học sinh, tab Học tập: lọc «Cần kiểm giờ» ra ghi danh có dấu của em');

-- ================= Giáo viên dạy lớp: không lọc ra được em có dấu =================
select pg_temp.sudo(format($$update app.class_slot set teacher_id = %L where class_id = %L$$, pg_temp.uid('gv'), (pg_temp.c('9Z98-A')).id));
select pg_temp.claims(pg_temp.uid('gv'), 'aal2');
select ok(jsonb_array_length(pg_temp.cls('{}') -> 'rows') > 0, 'Dựng: giáo viên dạy lớp đọc được học sinh của lớp');
select is(jsonb_array_length(pg_temp.cls('{"hours_check": true}') -> 'rows'), 0, 'Chặn: giáo viên lọc «Cần kiểm giờ» không ra em nào');
select is(pg_temp.cnt('{"hours_check": true}'), 0, 'Chặn: giáo viên đếm nhóm «Cần kiểm giờ» bằng 0');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

select * from finish();
rollback;
