-- Mig 1104 (Chat 12:16 25/12): tab «Điểm danh cũ» của hồ sơ học sinh: app.student_legacy_attendance_tab (lọc Tháng, Môn,
-- hai bảng phân trang riêng, tổng tách Lớp riêng / Lớp chung), tham số ký hiệu Có mặt / Nghỉ, app.legacy_attendance_state. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@dd1104.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@dd1104.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('cskh', 'CSKH'), ('gv', 'TEACHER'), ('ph', 'PARENT')) v(key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, hai học sinh CS5, một học sinh CS4.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1104-1","ho_ten":"Phụ huynh giả","sdt":"0900110401","co_so":"CS5"},
 {"row":3,"ma_cu":"PH1104-2","ho_ten":"Phụ huynh giả hai","sdt":"0900110402","co_so":"CS4"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '2', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1104-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900110401","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1104-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900110401","khoi":"8","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1104-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2013-01-01","sdt_ph":"0900110402","khoi":"7","co_so":"CS4"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '3', 'Học sinh nền nạp được');

create function pg_temp.b(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS1104-1', 'ngay', '2025-09-10', 'gio_bat_dau', '17:30',
    'mon', 'DAI', 'loai_buoi', 'HR', 'giao_vien', 'Cô giả', 'ten_lop_cu', 'Lớp riêng giả', 'ky_hieu', 'x') || p_over $$;
create function pg_temp.t(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS1104-1', 'ten_lop_cu', 'Lớp chung giả', 'thang', '2025-10',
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
select is((select app.import_legacy_attendance('BUOI', 'cs4.xlsx', jsonb_build_array(pg_temp.b(2, '{"co_so":"CS4","hoc_sinh_ma_cu":"HS1104-4"}')), false) ->> 'tao'), '1',
          'Nền: một buổi của em CS4');

reset role;
create function pg_temp.sid(p_ref text) returns uuid language sql stable security definer as $$
  select id from app.student where legacy_ref = p_ref $$;
create function pg_temp.state(p_symbol text) returns text language sql stable security definer as $$ select app.legacy_attendance_state(p_symbol) $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Ký hiệu theo tham số =================
select is(pg_temp.state('x'), 'CO_MAT', 'Đúng: x (không phân biệt hoa thường) là Có mặt theo tham số mặc định');
select is(pg_temp.state(' KP '), 'NGHI', 'Đúng: KP là Nghỉ, bỏ khoảng trắng');
select is(pg_temp.state('M'), null, 'Đúng: ký hiệu ngoài hai tham số không tính, giữ nguyên chữ');
update app.setting_def set value = 'P,KP,M' where key = 'legacy_attendance_absent_symbols';
select is(pg_temp.state('M'), 'NGHI', 'Đúng: thêm ký hiệu vào tham số thì tính Nghỉ, không sửa code');
update app.setting_def set value = 'P,KP' where key = 'legacy_attendance_absent_symbols';
select is(has_function_privilege('authenticated', 'app.legacy_attendance_state(text)', 'execute'), false, 'Bị chặn: người dùng không gọi thẳng hàm ký hiệu');

-- ================= Đọc tab (CSKH Toàn hệ thống) =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
create function pg_temp.tab(p_month date default null, p_subject text default null, p_pl integer default null, p_po integer default 0)
  returns jsonb language sql as $$ select app.student_legacy_attendance_tab(pg_temp.sid('HS1104-1'), p_month, p_subject, p_pl, p_po, null, 0) $$;

select is(pg_temp.tab() ->> 'first_month', '2025-09-01', 'Đúng: tháng đầu tiên có dữ liệu (dòng «Tổng từ tháng»)');
select is(pg_temp.tab() -> 'kinds', '{"private": 6, "shared": 2}'::jsonb, 'Đúng: số dòng mỗi loại (biết em có bảng nào), không theo bộ lọc');
select is(pg_temp.tab('2025-11-01', 'HINH') -> 'kinds', '{"private": 6, "shared": 2}'::jsonb, 'Đúng: số dòng mỗi loại không đổi khi lọc');
select is(pg_temp.tab() -> 'months', '["2025-11-01", "2025-10-01", "2025-09-01"]'::jsonb, 'Đúng: danh sách tháng cho ô lọc, mới trước, gồm cả lớp chung');
select is((select jsonb_agg(s ->> 'code' order by s ->> 'code') from jsonb_array_elements(pg_temp.tab() -> 'subjects') s), '["DAI", "HINH"]'::jsonb,
          'Đúng: ô lọc Môn chỉ có môn của lớp riêng');
select is(pg_temp.tab() -> 'totals_all', '{"private": {"present": 3, "absent": 2}, "shared": {"present": 15, "absent": 1}}'::jsonb,
          'Đúng: tổng tách Lớp riêng (đếm buổi theo ký hiệu) và Lớp chung (cộng số buổi tháng), không cộng lẫn');
select is((pg_temp.tab() -> 'private' ->> 'total')::int, 6, 'Đúng: bảng Lớp riêng 6 buổi');
select is((pg_temp.tab() -> 'shared' ->> 'total')::int, 2, 'Đúng: bảng Lớp chung 2 tháng');
select is(pg_temp.tab() -> 'private' -> 'rows' -> 0 ->> 'session_date', '2025-10-05', 'Đúng: Lớp riêng mới nhất trước');
select is(pg_temp.tab() -> 'private' -> 'rows' -> 0 ->> 'state', 'CO_MAT', 'Đúng: dòng có trạng thái theo ký hiệu');
select is(pg_temp.tab() -> 'private' -> 'rows' -> 0 ->> 'session_kind', 'HR', 'Đúng: loại buổi HR giữ nguyên như tệp');
select ok(pg_temp.tab() -> 'private' -> 'rows' -> 0 ->> 'subject_name' is not null, 'Đúng: dòng có tên môn để hiện');
select is(pg_temp.tab() -> 'shared' -> 'rows' -> 0 ->> 'year_month', '2025-11-01', 'Đúng: Lớp chung tháng mới nhất trước');
select ok(not (pg_temp.tab() -> 'private' -> 'rows' -> 0 ? 'student_legacy_ref') and not (pg_temp.tab() -> 'private' -> 'rows' -> 0 ? 'source_file'),
          'Đúng: không trả mã học sinh cũ, tên tệp');

-- Phân trang riêng từng bảng.
select is(jsonb_array_length(pg_temp.tab(null, null, 2, 0) -> 'private' -> 'rows'), 2, 'Đúng: Lớp riêng phân trang theo số dòng xin');
select is(pg_temp.tab(null, null, 2, 4) -> 'private' -> 'rows' -> 0 ->> 'session_date', '2025-09-12', 'Đúng: Lớp riêng bỏ qua đúng số dòng');
select is(jsonb_array_length(pg_temp.tab(null, null, 2, 0) -> 'shared' -> 'rows'), 2, 'Đúng: phân trang Lớp riêng không cắt bảng Lớp chung');

-- Lọc: Tháng áp cả hai bảng; Môn chỉ áp Lớp riêng.
select is(pg_temp.tab('2025-10-17') -> 'totals_filtered', '{"private": {"present": 2, "absent": 0}, "shared": {"present": 7, "absent": 1}}'::jsonb,
          'Đúng: lọc tháng 10 (ngày bất kỳ trong tháng) áp cho cả hai bảng');
select is((pg_temp.tab('2025-10-01') -> 'private' ->> 'total')::int, 3, 'Đúng: lọc tháng 10 còn 3 buổi lớp riêng');
select is((pg_temp.tab('2025-10-01', 'DAI') -> 'private' ->> 'total')::int, 2, 'Đúng: lọc tháng 10, môn Đại còn 2 buổi');
select is(pg_temp.tab('2025-10-01', 'DAI') -> 'totals_filtered' -> 'shared', '{"present": 7, "absent": 1}'::jsonb,
          'Đúng: lọc Môn không áp cho Lớp chung');
select is(pg_temp.tab('2025-10-01', 'DAI') -> 'totals_all', pg_temp.tab() -> 'totals_all', 'Đúng: tổng toàn bộ không đổi khi lọc');
select is((pg_temp.tab(null, 'HINH') -> 'shared' ->> 'total')::int, 2, 'Đúng: lọc Môn giữ nguyên bảng Lớp chung');

-- ================= Quyền =================
select pg_temp.sudo($$update app.permission set scope_code = 'CO_SO' where role_code = 'CSKH' and module_code = 'STUDENT' and action_code = 'XEM'$$);
select is((app.student_legacy_attendance_tab(pg_temp.sid('HS1104-1')) -> 'private' ->> 'total')::int, 6, 'Đúng: phạm vi Cơ sở đọc em cùng cơ sở');
select is(pg_temp.err($$select app.student_legacy_attendance_tab(pg_temp.sid('HS1104-4'))$$), 'HMT_KHONG_CO_QUYEN',
          'Bị chặn: phạm vi Cơ sở không đọc em cơ sở khác');
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select is(pg_temp.err($$select app.student_legacy_attendance_tab(pg_temp.sid('HS1104-1'))$$), 'HMT_KHONG_CO_QUYEN', 'Bị chặn: giáo viên không đọc tab điểm danh cũ');
select pg_temp.claims(pg_temp.uid('ph'), 'aal1');
select is(pg_temp.err($$select app.student_legacy_attendance_tab(pg_temp.sid('HS1104-1'))$$), 'HMT_KHONG_CO_QUYEN', 'Bị chặn: phụ huynh không đọc tab điểm danh cũ');
select pg_temp.sudo($$update app.permission set is_active = false where role_code = 'CSKH' and module_code = 'STUDENT' and action_code = 'XEM'$$);
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is(pg_temp.err($$select app.student_legacy_attendance_tab(pg_temp.sid('HS1104-1'))$$), 'HMT_KHONG_CO_QUYEN',
          'Bị chặn: nhân sự không có quyền xem học sinh (phạm vi NULL) không đọc tab');
select is(pg_temp.err($$select app.student_legacy_attendance_tab(gen_random_uuid())$$), 'HMT_KHONG_TIM_THAY', 'Bị chặn: học sinh không có');

reset role;
select is(has_function_privilege('anon', 'app.student_legacy_attendance_tab(uuid, date, text, integer, integer, integer, integer)', 'execute'), false,
          'Bị chặn: khách chưa đăng nhập không gọi hàm đọc tab');
select is((select provolatile::text from pg_proc where oid = 'app.student_legacy_attendance_tab(uuid, date, text, integer, integer, integer, integer)'::regprocedure), 's',
          'Đúng: hàm đọc tab chỉ đọc (stable)');

select * from finish();
rollback;
