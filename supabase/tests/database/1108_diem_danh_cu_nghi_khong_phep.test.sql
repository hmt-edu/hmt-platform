-- Mig 1108 (Chat 13:40 25/12): tab «Điểm danh cũ» trả cờ unexcused (nghỉ không phép, tham số legacy_attendance_unexcused_symbols,
-- mặc định KP) để giao diện tô đỏ Nghỉ (KP), vàng Nghỉ (P) như khung SOI2_KH05_diem_danh_cu. Dữ liệu giả.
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
insert into u (key) values ('admin'), ('cskh'), ('gv'), ('ph');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@dd1108.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@dd1108.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('cskh', 'CSKH'), ('gv', 'TEACHER'), ('ph', 'PARENT')) v(key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, hai học sinh CS5, một học sinh CS4.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1108-1","ho_ten":"Phụ huynh giả","sdt":"0900110801","co_so":"CS5"},
 {"row":3,"ma_cu":"PH1108-2","ho_ten":"Phụ huynh giả hai","sdt":"0900110802","co_so":"CS4"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '2', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1108-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900110801","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1108-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900110801","khoi":"8","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1108-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2013-01-01","sdt_ph":"0900110802","khoi":"7","co_so":"CS4"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '3', 'Học sinh nền nạp được');

create function pg_temp.b(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS1108-1', 'ngay', '2025-09-10', 'gio_bat_dau', '17:30',
    'mon', 'DAI', 'loai_buoi', 'HR', 'giao_vien', 'Cô giả', 'ten_lop_cu', 'Lớp riêng giả', 'ky_hieu', 'x') || p_over $$;
create function pg_temp.t(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS1108-1', 'ten_lop_cu', 'Lớp chung giả', 'thang', '2025-10',
    'so_buoi_di', '7', 'so_buoi_nghi', '1') || p_over $$;
grant execute on all functions in schema pg_temp to public;

-- Nền: lớp riêng 6 buổi (tháng 9: 3 Đại có mặt, nghỉ P, nghỉ KP; tháng 10: 1 Hình có mặt, 1 Đại ký hiệu M, 1 Đại có mặt viết hoa X),
-- lớp chung 2 tháng (10: đi 7 nghỉ 1; 11: đi 8 nghỉ 0).
select is((select app.import_legacy_attendance('BUOI', 'b.xlsx', jsonb_build_array(
             pg_temp.b(2), pg_temp.b(3, '{"ngay":"2025-09-12","ky_hieu":"P"}'), pg_temp.b(4, '{"ngay":"2025-09-14","ky_hieu":"kp"}'),
             pg_temp.b(5, '{"ngay":"2025-10-02","mon":"HINH"}'), pg_temp.b(6, '{"ngay":"2025-10-03","ky_hieu":"M","gio_bat_dau":null}'),
             pg_temp.b(7, '{"ngay":"2025-10-05","ky_hieu":"X"}')), false) ->> 'tao'), '6', 'Nền: sáu buổi lớp riêng');
select is((select app.import_legacy_attendance('THANG', 't.xlsx', jsonb_build_array(
             pg_temp.t(2), pg_temp.t(3, '{"thang":"2025-11","so_buoi_di":"8","so_buoi_nghi":"0"}')), false) ->> 'tao'), '2', 'Nền: hai tháng lớp chung');
select is((select app.import_legacy_attendance('BUOI', 'cs4.xlsx', jsonb_build_array(pg_temp.b(2, '{"co_so":"CS4","hoc_sinh_ma_cu":"HS1108-4"}')), false) ->> 'tao'), '1',
          'Nền: một buổi của em CS4');

reset role;
create function pg_temp.sid(p_ref text) returns uuid language sql stable security definer as $$
  select id from app.student where legacy_ref = p_ref $$;
create function pg_temp.state(p_symbol text) returns text language sql stable security definer as $$ select app.legacy_attendance_state(p_symbol) $$;
grant execute on all functions in schema pg_temp to public;
create function pg_temp.unexcused(p_symbol text) returns boolean language sql stable security definer as $$ select app.legacy_attendance_unexcused(p_symbol) $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Ký hiệu nghỉ không phép theo tham số =================
select is((select value from app.setting_def where key = 'legacy_attendance_unexcused_symbols'), 'KP', 'Đúng: tham số nghỉ không phép mặc định KP');
select is(pg_temp.unexcused(' kp '), true, 'Đúng: KP (không phân biệt hoa thường, bỏ khoảng trắng) là nghỉ không phép');
select is(pg_temp.unexcused('P'), false, 'Đúng: P là nghỉ có phép, không phải nghỉ không phép');
select is(pg_temp.unexcused('X'), false, 'Đúng: Có mặt không phải nghỉ không phép');
update app.setting_def set value = 'KP,M' where key = 'legacy_attendance_unexcused_symbols';
select is(pg_temp.unexcused('M'), false, 'Bị chặn: ký hiệu chưa tính Nghỉ (mig 1104) thì không là nghỉ không phép dù có trong tham số');
update app.setting_def set value = 'P,KP' where key = 'legacy_attendance_unexcused_symbols';
select is(pg_temp.unexcused('P'), true, 'Đúng: đổi tham số thì đổi theo, không sửa code');
update app.setting_def set value = 'KP' where key = 'legacy_attendance_unexcused_symbols';
select is(has_function_privilege('authenticated', 'app.legacy_attendance_unexcused(text)', 'execute'), false,
          'Bị chặn: người dùng không gọi thẳng hàm nghỉ không phép');

-- ================= Đọc tab: khoá unexcused trên dòng Lớp riêng =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
create function pg_temp.rows() returns jsonb language sql as
  $$ select app.student_legacy_attendance_tab(pg_temp.sid('HS1108-1')) -> 'private' -> 'rows' $$;
create function pg_temp.flag(p_date text) returns text language sql as
  $$ select r ->> 'unexcused' from jsonb_array_elements(pg_temp.rows()) r where r ->> 'session_date' = p_date $$;
grant execute on all functions in schema pg_temp to public;

select is(pg_temp.flag('2025-09-14'), 'true', 'Đúng: buổi ký hiệu kp có unexcused = true (tô đỏ)');
select is(pg_temp.flag('2025-09-12'), 'false', 'Đúng: buổi nghỉ P có unexcused = false (tô vàng)');
select is(pg_temp.flag('2025-09-10'), 'false', 'Đúng: buổi có mặt có unexcused = false');
select is(pg_temp.flag('2025-10-03'), 'false', 'Đúng: ký hiệu khác (M) có unexcused = false');
select is((select count(*)::int from jsonb_array_elements(pg_temp.rows()) r where r ? 'unexcused'), 6, 'Đúng: mọi dòng Lớp riêng có khoá unexcused');
select is(app.student_legacy_attendance_tab(pg_temp.sid('HS1108-1')) -> 'totals_all',
          '{"private": {"present": 3, "absent": 2}, "shared": {"present": 15, "absent": 1}}'::jsonb,
          'Đúng: tổng không đổi (KP vẫn tính Nghỉ)');
select is(pg_temp.rows() -> 0 ->> 'state', 'CO_MAT', 'Đúng: khoá cũ state giữ nguyên');

-- Quyền giữ như mig 1104 sau khi vá.
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select is(pg_temp.err($$select app.student_legacy_attendance_tab(pg_temp.sid('HS1108-1'))$$), 'HMT_KHONG_CO_QUYEN', 'Bị chặn: giáo viên vẫn không đọc tab sau khi vá');
select pg_temp.claims(pg_temp.uid('ph'), 'aal1');
select is(pg_temp.err($$select app.student_legacy_attendance_tab(pg_temp.sid('HS1108-1'))$$), 'HMT_KHONG_CO_QUYEN', 'Bị chặn: phụ huynh vẫn không đọc tab sau khi vá');
reset role;
select is(has_function_privilege('anon', 'app.student_legacy_attendance_tab(uuid, date, text, integer, integer, integer, integer)', 'execute'), false,
          'Bị chặn: khách chưa đăng nhập vẫn không gọi hàm đọc tab sau khi vá');
select is(has_function_privilege('authenticated', 'app.student_legacy_attendance_tab(uuid, date, text, integer, integer, integer, integer)', 'execute'), true,
          'Đúng: nhân sự đăng nhập vẫn gọi được hàm đọc tab');

select * from finish();
rollback;
