-- Mig 1030 (Chat 11:41 23/12/2026): hồ sơ ghi danh chỉ trả phần mã của mã cũ, không trả SĐT, họ tên, ngày sinh trong mã cũ.
-- Dữ liệu giả (SĐT giả 090103000x), mã lớp giả 9Z30.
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
insert into u (key) values ('admin'), ('kt');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1030.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1030.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'kt' then 'ACCOUNTANT' else 'ADMIN' end from u; /* Mig 1115: kt là vai không phải Quản trị */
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

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1030-1","ho_ten":"Phụ huynh giả","sdt":"0901030001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1030-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0901030001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1030-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0901030001","khoi":"9","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1030-3","ho_ten":"Em Giả Ba","ngay_sinh":"2011-01-01","sdt_ph":"0901030001","khoi":"9","co_so":"CS5"},
 {"row":5,"ma_cu":"HS1030-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2011-01-01","sdt_ph":"0901030001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '4', 'Học sinh nền nạp được');

create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

-- Mã cũ học sinh dạng «SĐT|họ tên|ngày sinh» (giả) như Sheet cũ.
select is((select app.import_records('HOC_SINH', '[{"row":2,"ma_cu":"0901030009|Em Giả Năm|2011-01-01","ho_ten":"Em Giả Năm","ngay_sinh":"2011-01-01","sdt_ph":"0901030001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs2.csv')
          ->> 'imported'), '1', 'Học sinh mã cũ có SĐT nạp được');

select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z30-A', 'loai_lop', 'Lớp riêng',
          'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
          'so_buoi', '40', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp nạp được');

create function pg_temp.gd(p_n integer, p_hs text, p_over jsonb default '{}'::jsonb) returns jsonb language sql stable as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', p_hs, 'ma_lop_cu', '9Z30-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', pg_temp.d(-7), 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '0', 'gio_con_lai', '30',
    'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on all functions in schema pg_temp to public;
select is((app.import_training_records('GHI_DANH', jsonb_build_array(
  -- Không có mã ghi danh cũ: mã cũ của ghi danh = mã cũ học sinh | mã lớp (có SĐT).
  pg_temp.gd(2, '0901030009|Em Giả Năm|2011-01-01'),
  -- Có mã ghi danh cũ là mã thật.
  pg_temp.gd(3, 'HS1030-1', '{"ma_ghi_danh_cu":"GD1030-OK"}'::jsonb)
), true, 'gd.csv') ->> 'imported')::int, 2, 'Hai ghi danh nạp được');

create function pg_temp.rec_ref(p_student_ref text) returns text language sql stable as $$
  select app.enrollment_record((select e.id from app.enrollment e join app.student s on s.id = e.student_id
                                 where s.legacy_ref = p_student_ref limit 1)) -> 'enrollment' ->> 'legacy_ref' $$;
create function pg_temp.raw_ref(p_student_ref text) returns text language sql security definer as $$
  select e.legacy_ref from app.enrollment e join app.student s on s.id = e.student_id where s.legacy_ref = p_student_ref limit 1 $$;
grant execute on all functions in schema pg_temp to public;

-- Mig 1115 (C1): Quản trị thấy đủ mã cũ ở hồ sơ ghi danh; vai khác (Kế toán) bị che như mig 1030.
select is(pg_temp.rec_ref('0901030009|Em Giả Năm|2011-01-01'), pg_temp.raw_ref('0901030009|Em Giả Năm|2011-01-01'),
          'Mig 1115: Quản trị thấy đủ mã cũ ở hồ sơ ghi danh');
select pg_temp.claims(pg_temp.uid('kt'), 'aal2');
-- Chặn: mã cũ có SĐT, họ tên, ngày sinh không ra hồ sơ ghi danh (người không phải Quản trị).
select ok(pg_temp.raw_ref('0901030009|Em Giả Năm|2011-01-01') like '%0901030009%', 'Trong DB mã cũ ghi danh vẫn giữ nguyên (khoá nạp lại)');
select ok(coalesce(pg_temp.rec_ref('0901030009|Em Giả Năm|2011-01-01'), '') not like '%0901030009%',
          'Hồ sơ ghi danh không trả SĐT trong mã cũ');
select ok(coalesce(pg_temp.rec_ref('0901030009|Em Giả Năm|2011-01-01'), '') not like '%Năm%',
          'Hồ sơ ghi danh không trả họ tên trong mã cũ');
select ok(coalesce(pg_temp.rec_ref('0901030009|Em Giả Năm|2011-01-01'), '') not like '%2011%',
          'Hồ sơ ghi danh không trả ngày sinh trong mã cũ');

-- Đúng: mã cũ là mã thật thì hồ sơ vẫn trả nguyên.
select is(pg_temp.rec_ref('HS1030-1'), 'GD1030-OK', 'Mã ghi danh cũ là mã thật: hồ sơ trả nguyên');

-- Lỗi bản đầu #1784 (bài 113 đỏ): chú thích trong chỗ thay nuốt phần còn lại của dòng; các trường cùng dòng vẫn phải có.
select is(app.enrollment_record((select e.id from app.enrollment e join app.student s on s.id = e.student_id
                                  where s.legacy_ref = 'HS1030-1' limit 1)) -> 'enrollment' ->> 'status_code', 'DANG_HOC',
          'Hồ sơ ghi danh vẫn trả tình trạng (trường cùng dòng với mã cũ)');

select * from finish();
rollback;
