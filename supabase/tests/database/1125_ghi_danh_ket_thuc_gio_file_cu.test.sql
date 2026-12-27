-- Mig 1125 (Chat 16:03 27/12): hồ sơ ghi danh Dừng, Hoàn thành nạp mà file cũ còn giờ trả 'closed_file_hours_left' (chỉ đọc).
-- Dữ liệu giả, mã lớp giả 9Z96. Dựng như bài 1098.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@gio1125.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@gio1125.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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


select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1125-1","ho_ten":"Phụ huynh giả","sdt":"0901125001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1125-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0901125001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1125-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0901125001","khoi":"9","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1125-3","ho_ten":"Em Giả Ba","ngay_sinh":"2011-01-01","sdt_ph":"0901125001","khoi":"9","co_so":"CS5"},
 {"row":5,"ma_cu":"HS1125-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2011-01-01","sdt_ph":"0901125001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '4', 'Bốn học sinh nền nạp được');

create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z96-A', 'loai_lop', 'Lớp riêng',
          'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
          'so_buoi', '40', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp Toán nền nạp được');

create temp table gr (j jsonb);
grant all on gr to public;
insert into gr select app.import_training_records('GHI_DANH', jsonb_build_array(
  -- Dừng, file còn 92 giờ.
  jsonb_build_object('row', 2, 'ma_ghi_danh_cu', 'GD1125-DUNG', 'hoc_sinh_ma_cu', 'HS1125-1', 'ma_lop_cu', '9Z96-A', 'tinh_trang_moi', 'Dừng',
    'ngay_dung', '', 'ly_do_dung', 'Khó khăn tài chính', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '120', 'gio_da_hoc', '28', 'gio_con_lai', '92',
    'hoc_phi_con_du_dong', '0'),
  -- Hoàn thành, file còn 3 giờ.
  jsonb_build_object('row', 3, 'ma_ghi_danh_cu', 'GD1125-HT', 'hoc_sinh_ma_cu', 'HS1125-2', 'ma_lop_cu', '9Z96-A', 'tinh_trang_moi', 'Hoàn thành',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '27', 'gio_con_lai', '3', 'hoc_phi_con_du_dong', '0'),
  -- Dừng, file hết giờ.
  jsonb_build_object('row', 4, 'ma_ghi_danh_cu', 'GD1125-DUNG0', 'hoc_sinh_ma_cu', 'HS1125-3', 'ma_lop_cu', '9Z96-A', 'tinh_trang_moi', 'Dừng',
    'ngay_dung', '', 'ly_do_dung', 'Khó khăn tài chính', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '30', 'gio_con_lai', '0',
    'hoc_phi_con_du_dong', '0'),
  -- Đang học còn giờ: sổ giờ giữ số này, không cần dòng file.
  jsonb_build_object('row', 5, 'ma_ghi_danh_cu', 'GD1125-HOC', 'hoc_sinh_ma_cu', 'HS1125-4', 'ma_lop_cu', '9Z96-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '10', 'gio_con_lai', '20', 'hoc_phi_con_du_dong', '0')
), true, 'gd.csv');
select is((select (j ->> 'imported')::int from gr), 4, 'Bốn ghi danh nền nạp được');
select is((select (j ->> 'errors')::int from gr), 0, 'Không dòng nào lỗi');

create function pg_temp.rec(p_ref text) returns jsonb language sql stable as $$ select app.enrollment_record((pg_temp.e(p_ref)).id) $$;
grant execute on all functions in schema pg_temp to public;

select is((pg_temp.rec('GD1125-DUNG') ->> 'closed_file_hours_left')::numeric, 92::numeric,
          'Đúng: ghi danh Dừng nạp, file còn 92 giờ: hồ sơ trả 92 để hiện «File cũ: còn 92 giờ»');
select is((pg_temp.rec('GD1125-HT') ->> 'closed_file_hours_left')::numeric, 3::numeric,
          'Đúng: ghi danh Hoàn thành nạp, file còn 3 giờ: hồ sơ trả 3');
select is(pg_temp.rec('GD1125-DUNG0') -> 'closed_file_hours_left', 'null'::jsonb, 'Không hiện: Dừng mà file hết giờ');
select is(pg_temp.rec('GD1125-HOC') -> 'closed_file_hours_left', 'null'::jsonb, 'Không hiện: ghi danh Đang học (sổ giờ giữ số của file)');
select is(pg_temp.rec('GD1125-DUNG') -> 'hours_check', 'null'::jsonb, 'Chỉ đọc: không bật dấu «Cần kiểm giờ» cho ghi danh Dừng');

-- Giáo viên không đọc được hồ sơ ghi danh (quyền sẵn có của hàm), nên không thấy số giờ file.
select pg_temp.claims(pg_temp.uid('gv'), 'aal2');
select throws_ok($$select pg_temp.rec('GD1125-DUNG')$$, null, null, 'Chặn: giáo viên không đọc được hồ sơ ghi danh có số giờ file');

select * from finish();
rollback;
