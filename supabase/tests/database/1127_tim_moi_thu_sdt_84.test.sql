-- Mig 1127 (Chat 21:45 27/12): ô «Tìm mọi thứ» (app.search_records) đọc chữ tìm bằng app.search_phone_digits: nhận «+84…», «84…» như 0…;
-- nhánh Học sinh khớp SĐT phụ huynh; giáo viên không dò theo SĐT (R-GV-13). Dữ liệu giả, mã lớp giả 9Z94.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@gio1127.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@gio1127.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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


select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1127-1","ho_ten":"Phụ huynh giả","sdt":"0901127001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1127-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0901127001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1127-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0901127001","khoi":"9","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1127-3","ho_ten":"Em Giả Ba","ngay_sinh":"2011-01-01","sdt_ph":"0901127001","khoi":"9","co_so":"CS5"},
 {"row":5,"ma_cu":"HS1127-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2011-01-01","sdt_ph":"0901127001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '4', 'Bốn học sinh nền nạp được');


-- Em Không Số: mã cũ không có SĐT, không ghi danh (Tiềm năng). Em Đuôi: phụ huynh số có đoạn «84123».
select is((select app.import_records('PHU_HUYNH', '[{"row":3,"ma_cu":"PH1127-2","ho_ten":"Phụ huynh giả hai","sdt":"0907784123","co_so":"CS5"}]'::jsonb, true, 'ph2.csv')
          ->> 'imported'), '1', 'Phụ huynh thứ hai nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":6,"ma_cu":"HSKHAC1127","ho_ten":"Em Không Số","ngay_sinh":"2012-02-02","sdt_ph":"0901127001","khoi":"8","co_so":"CS5"},
 {"row":7,"ma_cu":"HSDUOI1127","ho_ten":"Em Đuôi","ngay_sinh":"2012-02-02","sdt_ph":"0907784123","khoi":"8","co_so":"CS5"}]'::jsonb, true, 'hs2.csv')
          ->> 'imported'), '2', 'Hai em nạp được');
create function pg_temp.hit(p_q text, p_type text, p_ref text) returns boolean language sql stable as $$
  select exists (select from app.search_records(p_q) r where r.entity_type = p_type
                   and r.entity_id = case p_type when 'STUDENT' then (select id from app.student where legacy_ref = p_ref)
                                                 else (select id from app.parent where legacy_ref = p_ref) end) $$;
grant execute on all functions in schema pg_temp to public;

-- Lấy lại biểu thức đang chạy trong search_records để so: khớp từng chữ mẫu.
create function pg_temp.def_sr() returns text language sql security definer as $$ select pg_get_functiondef('app.search_records(text)'::regprocedure) $$;
grant execute on all functions in schema pg_temp to public;
select ok(pg_temp.def_sr() not like '%app.search_phone_digits(%', 'L1: ô tìm chung không gọi hàm không mở cho người dùng');

-- ================= L1: phụ huynh =================
select ok(pg_temp.hit('0901127001', 'PARENT', 'PH1127-1'), 'Đúng: gõ 0… ra phụ huynh');
select ok(pg_temp.hit('+84 90 112 7001', 'PARENT', 'PH1127-1'), 'Đúng: gõ «+84» có dấu cách ra phụ huynh');
select ok(pg_temp.hit('84901127001', 'PARENT', 'PH1127-1'), 'Đúng: gõ «84…» đủ 11 số ra phụ huynh (mig 1127)');
select ok(pg_temp.hit('0907784123', 'PARENT', 'PH1127-2'), 'Dựng: phụ huynh thứ hai ra theo số 0…');
select ok(not pg_temp.hit('84901127001', 'PARENT', 'PH1127-2'), 'Chặn: «84…» của người này không ra phụ huynh khác');
select ok(pg_temp.hit('Phụ huynh giả hai', 'PARENT', 'PH1127-2'), 'Chữ thường vẫn tìm như cũ');
select ok(pg_temp.hit('84123', 'PARENT', 'PH1127-2'), 'L1: đuôi số «84123» không bị đổi, vẫn ra phụ huynh có số chứa đoạn đó');
select ok(not pg_temp.hit('84123', 'PARENT', 'PH1127-1'), 'L1: đuôi «84123» không ra phụ huynh khác');

-- ================= L2: học sinh qua SĐT phụ huynh =================
select ok(pg_temp.hit('+84901127001', 'STUDENT', 'HSKHAC1127'), 'Đúng: gõ «+84…» ra em Tiềm năng không SĐT riêng (qua SĐT phụ huynh)');
select ok(pg_temp.hit('0901127001', 'STUDENT', 'HSKHAC1127'), 'Đúng: gõ 0… ra em qua SĐT phụ huynh');
select ok(not pg_temp.hit('0901127001', 'STUDENT', 'HSDUOI1127'), 'Chặn: SĐT phụ huynh này không ra em của phụ huynh khác');

-- ================= L3: giáo viên =================
select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z94-A', 'loai_lop', 'Lớp riêng',
          'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
          'so_buoi', '40', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp Toán nền nạp được');
select is((select app.import_training_records('GHI_DANH', jsonb_build_array(
  jsonb_build_object('row', 2, 'ma_ghi_danh_cu', 'GD1127-HOC', 'hoc_sinh_ma_cu', 'HS1127-1', 'ma_lop_cu', '9Z94-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '10', 'gio_con_lai', '20', 'hoc_phi_con_du_dong', '0')),
  true, 'gd.csv') ->> 'imported'), '1', 'Ghi danh nền nạp được');
select pg_temp.sudo(format($$update app.class_slot set teacher_id = %L where class_id = (select id from app.class where legacy_ref = '9Z94-A')$$, pg_temp.uid('gv')));
select ok(pg_temp.hit('+84901127001', 'STUDENT', 'HS1127-1'), 'Dựng: nhân viên gõ «+84…» ra em Giả Một');
select pg_temp.claims(pg_temp.uid('gv'), 'aal2');
-- Ô tìm chung đọc học sinh qua app.search_match_student_ids (định nghĩa người gọi, kiểm phạm vi bên trong): soát thẳng hàm này.
create function pg_temp.mid(p_q text, p_ref text) returns boolean language sql stable as $$
  select (select id from app.student where legacy_ref = p_ref) in (select app.search_match_student_ids(p_q)) $$;
grant execute on all functions in schema pg_temp to public;
select ok(pg_temp.mid(app.fold_text('Em Giả Một'), 'HS1127-1'), 'Dựng: giáo viên khớp theo tên em mình dạy');
select ok(not pg_temp.mid('0901127001', 'HS1127-1'), 'Chặn: giáo viên không khớp em theo SĐT phụ huynh (R-GV-13)');
select ok(not pg_temp.hit('+84901127001', 'STUDENT', 'HS1127-1'), 'Chặn: giáo viên gõ «+84…» ở ô tìm chung không ra em');
select ok(not pg_temp.hit('0901127001', 'PARENT', 'PH1127-1'), 'Chặn: giáo viên không thấy phụ huynh theo SĐT');

select * from finish();
rollback;
