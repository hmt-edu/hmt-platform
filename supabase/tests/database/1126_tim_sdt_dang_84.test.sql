-- Mig 1126 (Chat 21:00 27/12): ô tìm nhận SĐT dạng «+84…», «84…» (đủ 11 số) như 0…; đuôi số bắt đầu bằng 84 không bị đổi;
-- giáo viên vẫn không dò theo SĐT (R-GV-13). Dữ liệu giả, mã lớp giả 9Z95.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@gio1126.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@gio1126.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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

-- ================= L1, L2: hàm đọc chữ tìm (chạy bằng quyền chủ, hàm không mở cho người dùng) =================
select is(app.search_phone_digits('+84901126001'), '0901126001', 'L1: «+84…» đủ 11 số đọc thành 0…');
select is(app.search_phone_digits('84901126001'), '0901126001', 'L1: «84…» đủ 11 số đọc thành 0…');
select is(app.search_phone_digits('+84 90 112 6001'), '0901126001', 'L1: «+84» có dấu cách');
select is(app.search_phone_digits('0901126001'), '0901126001', 'L2: số 0… giữ nguyên');
select is(app.search_phone_digits('84123'), '84123', 'L2: đuôi số bắt đầu bằng 84 không bị đổi');
select is(app.search_phone_digits('8490112600'), '8490112600', 'L2: 10 chữ số bắt đầu bằng 84 không bị đổi');
select is(app.search_phone_digits('+Toán'), null, 'Chữ không phải số: không đọc là SĐT');
select is(app.search_phone_digits('Em +84'), null, 'Dấu «+» giữa chữ: không đọc là SĐT');

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');


select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1126-1","ho_ten":"Phụ huynh giả","sdt":"0901126001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1126-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0901126001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1126-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0901126001","khoi":"9","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1126-3","ho_ten":"Em Giả Ba","ngay_sinh":"2011-01-01","sdt_ph":"0901126001","khoi":"9","co_so":"CS5"},
 {"row":5,"ma_cu":"HS1126-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2011-01-01","sdt_ph":"0901126001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '4', 'Bốn học sinh nền nạp được');


-- Em Không Số: mã cũ không có SĐT, không ghi danh (Tiềm năng). Em Đuôi: phụ huynh số có đoạn «84123».
select is((select app.import_records('PHU_HUYNH', '[{"row":3,"ma_cu":"PH1126-2","ho_ten":"Phụ huynh giả hai","sdt":"0907784123","co_so":"CS5"}]'::jsonb, true, 'ph2.csv')
          ->> 'imported'), '1', 'Phụ huynh thứ hai nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":6,"ma_cu":"HSKHAC1126","ho_ten":"Em Không Số","ngay_sinh":"2012-02-02","sdt_ph":"0901126001","khoi":"8","co_so":"CS5"},
 {"row":7,"ma_cu":"HSDUOI1126","ho_ten":"Em Đuôi","ngay_sinh":"2012-02-02","sdt_ph":"0907784123","khoi":"8","co_so":"CS5"}]'::jsonb, true, 'hs2.csv')
          ->> 'imported'), '2', 'Hai em nạp được');
create function pg_temp.found(p_q text, p_ref text) returns boolean language sql stable as $$
  select exists (select from jsonb_array_elements(app.list_students(jsonb_build_object('search', p_q), 'code_desc', 100, 0) -> 'rows') r
                  where r ->> 'id' = (select id::text from app.student where legacy_ref = p_ref)) $$;
create function pg_temp.counted(p_q text) returns int language sql stable as $$
  select (app.student_group_counts(jsonb_build_object('search', p_q), array['branch']) ->> 'total')::int $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Màn Học sinh: tìm bằng SĐT phụ huynh =================
select is((select r ->> 'status' from jsonb_array_elements(app.list_students('{"search": "Em Không Số"}'::jsonb, 'code_desc', 100, 0) -> 'rows') r limit 1),
          'TIEM_NANG', 'Dựng: em không SĐT riêng ở tình trạng Tiềm năng');
select ok(pg_temp.found('0901126001', 'HSKHAC1126'), 'Đúng: gõ SĐT phụ huynh 0… ra em Tiềm năng không SĐT riêng');
select ok(pg_temp.found('+84901126001', 'HSKHAC1126'), 'Đúng: gõ «+84…» ra em (mig 1126)');
select ok(pg_temp.found('84901126001', 'HSKHAC1126'), 'Đúng: gõ «84…» đủ 11 số ra em (mig 1126)');
select ok(pg_temp.found('+84 90 112 6001', 'HSKHAC1126'), 'Đúng: gõ «+84» có dấu cách ra em');
select ok(pg_temp.found('84123', 'HSDUOI1126'), 'Đúng: đuôi số «84123» vẫn ra em có phụ huynh số chứa đoạn đó');
select ok(not pg_temp.found('84123', 'HSKHAC1126'), 'Chặn: đuôi «84123» không ra em khác');
select is(pg_temp.counted('+84901126001'), pg_temp.counted('0901126001'), 'Group By đếm «+84…» bằng «0…»');

-- ================= Giáo viên: không dò theo SĐT (R-GV-13) =================
-- Dựng: em Giả Một học lớp giáo viên dạy, để giáo viên thấy em theo tên.
select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z95-A', 'loai_lop', 'Lớp riêng',
          'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
          'so_buoi', '40', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp Toán nền nạp được');
select is((select app.import_training_records('GHI_DANH', jsonb_build_array(
  jsonb_build_object('row', 2, 'ma_ghi_danh_cu', 'GD1126-HOC', 'hoc_sinh_ma_cu', 'HS1126-1', 'ma_lop_cu', '9Z95-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '10', 'gio_con_lai', '20', 'hoc_phi_con_du_dong', '0')),
  true, 'gd.csv') ->> 'imported'), '1', 'Ghi danh nền nạp được');
select pg_temp.sudo(format($$update app.class_slot set teacher_id = %L where class_id = (select id from app.class where legacy_ref = '9Z95-A')$$, pg_temp.uid('gv')));
select ok(pg_temp.found('0901126001', 'HS1126-1'), 'Dựng: nhân viên tìm SĐT phụ huynh ra em Giả Một');
select pg_temp.claims(pg_temp.uid('gv'), 'aal2');
select ok(pg_temp.found('Em Giả Một', 'HS1126-1'), 'Dựng: giáo viên thấy em mình dạy khi tìm theo tên');
select ok(not pg_temp.found('+84901126001', 'HS1126-1'), 'Chặn: giáo viên gõ «+84…» không dò được em theo SĐT phụ huynh');
select ok(not pg_temp.found('0901126001', 'HS1126-1'), 'Chặn: giáo viên gõ «0…» không dò được em theo SĐT phụ huynh');

select * from finish();
rollback;
