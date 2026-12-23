-- Mig 1029 (Chat 11:27 23/12/2026, chọn (a)): ghi danh Hoàn thành, Dừng không còn ở lớp nào hiện «Lớp đã học» (past_class); không tạo dòng
-- xếp lớp, không đổi lọc lớp, sĩ số. Dữ liệu giả, mã lớp giả 9Z29.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1029.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1029.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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

create function pg_temp.d(p_off integer) returns text language sql stable as
  $$ select to_char((now() at time zone 'Asia/Ho_Chi_Minh')::date + p_off, 'YYYY-MM-DD') $$;
grant execute on all functions in schema pg_temp to public;

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1029-1","ho_ten":"Phụ huynh giả","sdt":"0901029001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1029-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0901029001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1029-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0901029001","khoi":"9","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1029-3","ho_ten":"Em Giả Ba","ngay_sinh":"2011-01-01","sdt_ph":"0901029001","khoi":"9","co_so":"CS5"},
 {"row":5,"ma_cu":"HS1029-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2011-01-01","sdt_ph":"0901029001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '4', 'Học sinh nền nạp được');

create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Lớp còn chạy =================
select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z29-A', 'loai_lop', 'Lớp riêng',
          'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
          'so_buoi', '40', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp còn chạy nạp được');

-- ================= Ghi danh =================
create function pg_temp.gd(p_n integer, p_hs text, p_over jsonb default '{}'::jsonb) returns jsonb language sql stable as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', p_hs, 'ma_lop_cu', '9Z29-A', 'tinh_trang_moi', 'Hoàn thành',
    'ngay_vao_lop', pg_temp.d(-7), 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '30', 'gio_con_lai', '0',
    'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on all functions in schema pg_temp to public;
create temp table gr (j jsonb);
grant all on gr to public;
insert into gr select app.import_training_records('GHI_DANH', jsonb_build_array(
  -- Hoàn thành thiếu ngày vào lớp: không có dòng xếp lớp (mig 997).
  pg_temp.gd(2, 'HS1029-1', '{"ma_ghi_danh_cu":"GD1029-HTTHIEU","ngay_vao_lop":"","ngay_dung":"2026-05-15"}'::jsonb),
  -- Hoàn thành đủ ngày: có dòng xếp lớp đã đóng.
  pg_temp.gd(3, 'HS1029-2', jsonb_build_object('ma_ghi_danh_cu', 'GD1029-HT', 'ngay_dung', pg_temp.d(7))),
  -- Đang học: dòng xếp lớp đang mở.
  pg_temp.gd(4, 'HS1029-3', '{"ma_ghi_danh_cu":"GD1029-DH","tinh_trang_moi":"Đang học","gio_da_hoc":"0","gio_con_lai":"30"}'::jsonb)
), true, 'gd.csv');
select is((select (j ->> 'imported')::int from gr), 3, 'Ba ghi danh nền nạp được');

create function pg_temp.row1(p_ref text) returns jsonb language sql stable as $$
  select r from jsonb_array_elements(app.enrollment_list(jsonb_build_object('student_id', (pg_temp.e(p_ref)).student_id)) -> 'rows') r
   where r ->> 'id' = (pg_temp.e(p_ref)).id::text $$;
grant execute on all functions in schema pg_temp to public;

-- Luật: Hoàn thành thiếu ngày, không còn ở lớp nào → «Lớp đã học» là lớp ở dòng đối chiếu nạp; không tạo dòng xếp lớp, không ngày.
select is(pg_temp.row1('GD1029-HTTHIEU') -> 'past_class' ->> 'class_code', (pg_temp.c('9Z29-A')).code,
          'Hoàn thành thiếu ngày: danh sách Ghi danh trả «Lớp đã học» là lớp cũ');
select is(pg_temp.row1('GD1029-HTTHIEU') ->> 'class_id', null, 'Hoàn thành thiếu ngày: vẫn chưa có lớp đang xếp (class_id trống)');
select is(pg_temp.n($$select count(*) from app.enrollment_class where enrollment_id = (select id from app.enrollment where legacy_ref = 'GD1029-HTTHIEU')$$),
          0::numeric, 'Hoàn thành thiếu ngày: không tạo dòng xếp lớp nào (không đoán ngày)');
select is(app.enrollment_record((pg_temp.e('GD1029-HTTHIEU')).id) -> 'past_class' ->> 'class_code', (pg_temp.c('9Z29-A')).code,
          'Hồ sơ ghi danh cũng trả «Lớp đã học»');

-- Luật: có dòng xếp lớp đã đóng thì lấy lớp của dòng đó.
select is(pg_temp.row1('GD1029-HT') -> 'past_class' ->> 'class_code', (pg_temp.c('9Z29-A')).code,
          'Hoàn thành đủ ngày: «Lớp đã học» là lớp của dòng xếp lớp đã đóng');

-- Chặn: ghi danh còn ở lớp (dòng xếp lớp đang mở) thì không có «Lớp đã học».
select is(pg_temp.row1('GD1029-DH') -> 'past_class', 'null'::jsonb, 'Đang học: không có «Lớp đã học», cột Lớp là lớp đang xếp');
select is(pg_temp.row1('GD1029-DH') ->> 'class_code', (pg_temp.c('9Z29-A')).code, 'Đang học: lớp đang xếp như cũ');

-- Chặn (Chat câu 1): lọc theo lớp, nhóm «Chưa có lớp» vẫn theo lớp đang xếp; ghi danh thiếu ngày không lẫn vào lớp.
select is((select count(*)::int from jsonb_array_elements(app.enrollment_list(jsonb_build_object('class_id', (pg_temp.c('9Z29-A')).id)) -> 'rows') r
            where r ->> 'id' = (pg_temp.e('GD1029-HTTHIEU')).id::text), 0, 'Lọc theo lớp: ghi danh thiếu ngày không nằm trong lớp');
select is((select count(*)::int from jsonb_array_elements(app.enrollment_list(jsonb_build_object('no_class', true,
            'student_id', (pg_temp.e('GD1029-HTTHIEU')).student_id)) -> 'rows') r), 1, 'Nhóm «Chưa có lớp»: ghi danh thiếu ngày vẫn ở nhóm này');

-- Chặn (Chat câu 2): sĩ số, danh sách học sinh của lớp không đổi (chỉ ghi danh Đang học có dòng đang mở).
select is(pg_temp.n($$select count(*) from app.enrollment_class where class_id = (select id from app.class where legacy_ref = '9Z29-A') and end_date is null$$),
          1::numeric, 'Sĩ số lớp: chỉ ghi danh Đang học, không thêm ghi danh thiếu ngày');

-- Chặn: người dùng không gọi thẳng hàm phụ (không qua kiểm phạm vi).
select throws_ok($$select app.enrollment_past_class((select id from u limit 1))$$, '42501', null,
                 'Người dùng không gọi thẳng app.enrollment_past_class');

select * from finish();
rollback;
