-- Mig 1102 (Q-196, Chat 10:59 25/12): lịch sử điểm danh cũ gắn học sinh (app.legacy_attendance_history), hàm nạp
-- app.import_legacy_attendance, hàm đọc app.student_legacy_attendance. Không trừ giờ, không vào tiền. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@dd1102.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@dd1102.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('cskh', 'CSKH'), ('gv', 'TEACHER'), ('ph', 'PARENT')) v(key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, hai học sinh CS5, một học sinh CS4.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1102-1","ho_ten":"Phụ huynh giả","sdt":"0900110201","co_so":"CS5"},
 {"row":3,"ma_cu":"PH1102-2","ho_ten":"Phụ huynh giả hai","sdt":"0900110202","co_so":"CS4"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '2', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1102-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900110201","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1102-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900110201","khoi":"8","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1102-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2013-01-01","sdt_ph":"0900110202","khoi":"7","co_so":"CS4"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '3', 'Học sinh nền nạp được');

create function pg_temp.b(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS1102-1', 'ngay', '2025-09-10', 'gio_bat_dau', '17:30',
    'mon', 'DAI', 'loai_buoi', 'Học chính', 'giao_vien', 'Cô giả', 'ten_lop_cu', 'Lớp riêng giả', 'ky_hieu', 'x', 'ghi_chu', 'Ghi chú giả') || p_over $$;
create function pg_temp.t(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS1102-1', 'ten_lop_cu', 'Lớp chung giả', 'thang', '2025-10',
    'so_buoi_di', '7', 'so_buoi_nghi', '1') || p_over $$;
grant execute on all functions in schema pg_temp to public;

reset role;
-- Số đếm trước khi nạp: ghi danh, sổ giờ, điểm danh mới, buổi, đơn, phiếu thu.
create temp table dem as
  select (select count(*) from app.enrollment) as gd, (select count(*) from app.hour_ledger) as gio,
         (select count(*) from app.session_attendance) as dd, (select count(*) from app.class_session) as buoi,
         (select count(*) from app.sales_order) as don, (select count(*) from app.receipt) as thu;
create function pg_temp.dem_doi() returns boolean language sql stable security definer as $$
  select (select count(*) from app.enrollment) <> d.gd or (select count(*) from app.hour_ledger) <> d.gio
      or (select count(*) from app.session_attendance) <> d.dd or (select count(*) from app.class_session) <> d.buoi
      or (select count(*) from app.sales_order) <> d.don or (select count(*) from app.receipt) <> d.thu from dem d $$;
create function pg_temp.n_h(p_file text) returns integer language sql stable security definer as $$
  select count(id)::int from app.legacy_attendance_history where source_file = p_file $$;
create function pg_temp.h(p_file text, p_row integer, p_col text) returns text language plpgsql stable security definer as $$
declare v text;
begin
  execute format('select %I::text from app.legacy_attendance_history where source_file = %L and source_row = %s', p_col, p_file, p_row) into v;
  return v;
end $$;
create function pg_temp.sid(p_ref text) returns uuid language sql stable security definer as $$
  select id from app.student where legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;

-- ================= Quyền nạp =================
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is(pg_temp.err($$select app.import_legacy_attendance('BUOI', 'dd.xlsx', jsonb_build_array(pg_temp.b(2)), false)$$),
          'HMT_KHONG_CO_QUYEN', 'Bị chặn: CSKH không nạp được lịch sử điểm danh cũ');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err($$select app.import_legacy_attendance('NGAY', 'dd.xlsx', jsonb_build_array(pg_temp.b(2)), false)$$),
          'HMT_LOAI_NAP_SAI', 'Bị chặn: loại nạp chỉ BUOI hoặc THANG');
select is(pg_temp.err($$select app.import_legacy_attendance('BUOI', '  ', jsonb_build_array(pg_temp.b(2)), false)$$),
          'HMT_NAP_THIEU_TEN_TEP', 'Bị chặn: thiếu tên tệp nguồn (khoá nạp lại)');

-- ================= Nạp BUOI (lớp riêng) =================
select is((select app.import_legacy_attendance('BUOI', 'dd.xlsx', jsonb_build_array(pg_temp.b(2)), true) ->> 'tao'), '1',
          'Đúng: chạy thử báo 1 dòng tạo');
select is(pg_temp.n_h('dd.xlsx'), 0, 'Đúng: chạy thử không ghi dòng nào');

-- Hai buổi cùng ngày (khác giờ, khác dòng nguồn) đều vào: bảng cũ mig 105 chống trùng theo (lớp, ngày) nên mất buổi thứ hai.
select is((select app.import_legacy_attendance('BUOI', 'dd.xlsx',
             jsonb_build_array(pg_temp.b(2), pg_temp.b(3, '{"gio_bat_dau":"19:00","ky_hieu":"P"}'), pg_temp.b(4, '{"ngay":"2025-09-12","ky_hieu":"x"}')),
             false) ->> 'tao'), '3', 'Đúng: nạp ba buổi, có hai buổi cùng ngày');
select is(pg_temp.n_h('dd.xlsx'), 3, 'Đúng: ba dòng buổi đã ghi');
select is(pg_temp.h('dd.xlsx', 3, 'start_time'), '19:00:00', 'Đúng: giờ bắt đầu ghi đúng');
select is(pg_temp.h('dd.xlsx', 2, 'student_id'), pg_temp.sid('HS1102-1')::text, 'Đúng: gắn đúng học sinh theo mã cũ và cơ sở');
select is(pg_temp.h('dd.xlsx', 2, 'class_name_legacy'), 'Lớp riêng giả', 'Đúng: tên lớp cũ giữ nguyên chữ, không cần lớp đã nạp');

-- Nạp lại: không nhân đôi; tệp đã sửa thì cập nhật đúng dòng.
select is((select app.import_legacy_attendance('BUOI', 'dd.xlsx', jsonb_build_array(pg_temp.b(2)), false) ->> 'giu'), '1',
          'Đúng: nạp lại dòng không đổi thì giữ');
select is((select app.import_legacy_attendance('BUOI', 'dd.xlsx', jsonb_build_array(pg_temp.b(2, '{"ky_hieu":"KP"}')), false) ->> 'doi'), '1',
          'Đúng: nạp lại dòng đã sửa ký hiệu thì cập nhật');
select is(pg_temp.h('dd.xlsx', 2, 'symbol'), 'KP', 'Đúng: ký hiệu mới đã ghi');
select is(pg_temp.n_h('dd.xlsx'), 3, 'Đúng: nạp lại không thêm dòng');
select is((select app.import_legacy_attendance('BUOI', 'dd-2.xlsx', jsonb_build_array(pg_temp.b(2)), false) ->> 'tao'), '1',
          'Đúng: cùng số dòng ở tệp khác là dòng khác');

-- Dòng lỗi (mỗi luật một ca), dòng lỗi không làm hỏng dòng khác.
select is(pg_temp.line(app.import_legacy_attendance('BUOI', 'loi.xlsx', jsonb_build_array(pg_temp.b(2, '{"ky_hieu":null}')), true), 2, 'error_code'),
          'HMT_NAP_THIEU_COT', 'Bị chặn: dòng buổi thiếu ký hiệu');
select is(pg_temp.line(app.import_legacy_attendance('BUOI', 'loi.xlsx', jsonb_build_array(pg_temp.b(2, '{"ngay":null}')), true), 2, 'error_code'),
          'HMT_NAP_THIEU_COT', 'Bị chặn: dòng buổi thiếu ngày');
select is(pg_temp.line(app.import_legacy_attendance('BUOI', 'loi.xlsx', jsonb_build_array(pg_temp.b(2, '{"gio_bat_dau":"25:00"}')), true), 2, 'error_code'),
          'HMT_NAP_GIO_SAI', 'Bị chặn: giờ bắt đầu sai dạng');
select is(pg_temp.line(app.import_legacy_attendance('BUOI', 'loi.xlsx', jsonb_build_array(pg_temp.b(2, '{"mon":"KHONG_CO"}')), true), 2, 'error_code'),
          'HMT_NAP_MON_SAI', 'Bị chặn: môn không có trong danh mục');
select is(pg_temp.line(app.import_legacy_attendance('BUOI', 'loi.xlsx', jsonb_build_array(pg_temp.b(2, '{"hoc_sinh_ma_cu":"HS1102-9"}')), true), 2, 'error_code'),
          'HMT_NAP_HOC_SINH_CHUA_CO', 'Bị chặn: học sinh chưa nạp');
select is(pg_temp.line(app.import_legacy_attendance('BUOI', 'loi.xlsx', jsonb_build_array(pg_temp.b(2, '{"hoc_sinh_ma_cu":"HS1102-4"}')), true), 2, 'error_code'),
          'HMT_NAP_KHAC_CO_SO', 'Bị chặn: học sinh thuộc cơ sở khác cột co_so');
select is(pg_temp.line(app.import_legacy_attendance('BUOI', 'loi.xlsx', jsonb_build_array(pg_temp.b(2, '{"co_so":"CS99"}')), true), 2, 'error_code'),
          'HMT_NAP_CO_SO_SAI', 'Bị chặn: mã cơ sở không có');
select is(pg_temp.line(app.import_legacy_attendance('BUOI', 'loi.xlsx', jsonb_build_array(pg_temp.b(0)), true), 0, 'error_code'),
          'HMT_NAP_DONG_NGUON_SAI', 'Bị chặn: số dòng nguồn không phải số nguyên dương');
select is((select app.import_legacy_attendance('BUOI', 'loi.xlsx', jsonb_build_array(pg_temp.b(2, '{"ky_hieu":null}'), pg_temp.b(3)), false) ->> 'tao'), '1',
          'Đúng: dòng lỗi không làm hỏng dòng đúng cùng tệp');
select is(pg_temp.line(app.import_legacy_attendance('THANG', 'dd.xlsx', jsonb_build_array(pg_temp.t(2)), true), 2, 'error_code'),
          'HMT_NAP_TRUNG_DONG_KHAC_LOAI', 'Bị chặn: cùng tệp, cùng dòng nguồn đã nạp ở loại khác');

-- ================= Nạp THANG (lớp chung) =================
select is((select app.import_legacy_attendance('THANG', 'thang.xlsx', jsonb_build_array(pg_temp.t(2), pg_temp.t(3, '{"thang":"2025-11","so_buoi_di":"8","so_buoi_nghi":"0"}')),
             false) ->> 'tao'), '2', 'Đúng: nạp hai tháng lớp chung');
select is(pg_temp.h('thang.xlsx', 2, 'year_month'), '2025-10-01', 'Đúng: tháng ghi thành ngày 1 của tháng');
select is(pg_temp.h('thang.xlsx', 2, 'present_count'), '7', 'Đúng: số buổi đi ghi đúng');
select is(pg_temp.line(app.import_legacy_attendance('THANG', 'loi.xlsx', jsonb_build_array(pg_temp.t(5, '{"thang":"2025-13"}')), true), 5, 'error_code'),
          'HMT_NAP_THANG_SAI', 'Bị chặn: tháng sai dạng');
select is(pg_temp.line(app.import_legacy_attendance('THANG', 'loi.xlsx', jsonb_build_array(pg_temp.t(5, '{"so_buoi_nghi":"-1"}')), true), 5, 'error_code'),
          'HMT_NAP_SO_BUOI_SAI', 'Bị chặn: số buổi nghỉ âm');
select is(pg_temp.line(app.import_legacy_attendance('THANG', 'loi.xlsx', jsonb_build_array(pg_temp.t(5, '{"so_buoi_di":"2.5"}')), true), 5, 'error_code'),
          'HMT_NAP_SO_BUOI_SAI', 'Bị chặn: số buổi đi không nguyên');
select is(pg_temp.line(app.import_legacy_attendance('THANG', 'loi.xlsx', jsonb_build_array(pg_temp.t(5, '{"ten_lop_cu":null}')), true), 5, 'error_code'),
          'HMT_NAP_THIEU_COT', 'Bị chặn: dòng tháng thiếu tên lớp cũ');
select is(pg_temp.line(app.import_legacy_attendance('THANG', 'loi.xlsx', jsonb_build_array(pg_temp.t(5) - 'so_buoi_di'), true), 5, 'error_code'),
          'HMT_NAP_THIEU_COT', 'Bị chặn: dòng tháng thiếu số buổi đi (chạy thử cũng báo)');
select is(pg_temp.line(app.import_legacy_attendance('THANG', 'loi.xlsx', jsonb_build_array(pg_temp.t(5) - 'so_buoi_nghi'), true), 5, 'error_code'),
          'HMT_NAP_THIEU_COT', 'Bị chặn: dòng tháng thiếu số buổi nghỉ');
select is(pg_temp.line(app.import_legacy_attendance('THANG', 'lap.xlsx', jsonb_build_array(pg_temp.t(6), pg_temp.t(7, '{"nguon_dong":"6"}')), true), 7, 'error_code'),
          'HMT_NAP_TRUNG_DONG_TRONG_TEP', 'Bị chặn: hai dòng cùng dòng nguồn trong một lần nạp (chạy thử cũng báo)');

-- ================= Q-196: không trừ giờ, không vào tiền =================
select is(pg_temp.dem_doi(), false, 'Đúng (Q-196): nạp lịch sử điểm danh cũ không đổi sổ giờ, ghi danh, điểm danh, buổi, đơn, phiếu thu');
select throws_ok($$insert into app.legacy_attendance_history (record_kind, student_id, student_legacy_ref, branch_id, session_date, symbol, source_file, source_row)
                    values ('BUOI', pg_temp.sid('HS1102-1'), 'HS1102-1', (select id from app.branch where code = 'CS5'), '2025-09-01', 'x', 'tay.xlsx', 2)$$,
                 '42501', null, 'Bị chặn: người dùng không ghi thẳng bảng, chỉ qua hàm nạp');

-- ================= Đọc ở hồ sơ học sinh =================
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
create function pg_temp.doc() returns jsonb language sql as $$ select app.student_legacy_attendance(pg_temp.sid('HS1102-1')) $$;
select is((pg_temp.doc() ->> 'total')::int, 7, 'Đúng: CSKH đọc đủ 7 dòng lịch sử của em (5 buổi, 2 tháng)');
select is(pg_temp.doc() -> 'rows' -> 0 ->> 'occurred_on', '2025-11-01', 'Đúng: dòng mới nhất trước');
select is((pg_temp.doc() -> 'symbol_counts' ->> 'KP')::int, 1, 'Đúng: đếm theo ký hiệu trên dòng buổi');
select is(pg_temp.doc() -> 'month_totals', '{"present": 15, "absent": 1}'::jsonb, 'Đúng: tổng buổi đi, nghỉ của dòng tháng');
select is((select bool_or(r ? 'student_legacy_ref' or r ? 'source_file') from jsonb_array_elements(pg_temp.doc() -> 'rows') r), false,
          'Đúng: không trả mã học sinh cũ, tên tệp');
select is((select jsonb_array_length(app.student_legacy_attendance(pg_temp.sid('HS1102-1'), 2, 0) -> 'rows')), 2, 'Đúng: phân trang theo số dòng xin');
select is((select app.student_legacy_attendance(pg_temp.sid('HS1102-1'), 2, 6) -> 'rows' -> 0 ->> 'record_kind'), 'BUOI', 'Đúng: bỏ qua đúng số dòng');
select is((select count(id)::int from app.legacy_attendance_history where student_id = pg_temp.sid('HS1102-1')), 7, 'Đúng: CSKH đọc thẳng các cột được cấp');
select throws_ok($$select student_legacy_ref from app.legacy_attendance_history limit 1$$, '42501', null,
                 'Bị chặn: CSKH đọc thẳng cột mã học sinh cũ bị từ chối quyền');
select throws_ok($$select source_file from app.legacy_attendance_history limit 1$$, '42501', null,
                 'Bị chặn: CSKH đọc thẳng cột tên tệp nguồn bị từ chối quyền');

-- Phạm vi cơ sở: CSKH phạm vi Cơ sở (CS5) đọc em CS5, không đọc em CS4.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select app.import_legacy_attendance('BUOI', 'cs4.xlsx', jsonb_build_array(pg_temp.b(2, '{"co_so":"CS4","hoc_sinh_ma_cu":"HS1102-4"}')), false) ->> 'tao'), '1',
          'Nền: một buổi của em CS4');
select pg_temp.sudo($$update app.permission set scope_code = 'CO_SO' where role_code = 'CSKH' and module_code = 'STUDENT' and action_code = 'XEM'$$);
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is((select (app.student_legacy_attendance(pg_temp.sid('HS1102-1')) ->> 'total')::int), 7, 'Đúng: phạm vi Cơ sở đọc em cùng cơ sở');
select is(pg_temp.err($$select app.student_legacy_attendance(pg_temp.sid('HS1102-4'))$$), 'HMT_KHONG_CO_QUYEN',
          'Bị chặn: phạm vi Cơ sở không đọc em cơ sở khác');
select is((select count(id)::int from app.legacy_attendance_history where student_id = pg_temp.sid('HS1102-4')), 0,
          'Bị chặn: RLS không cho đọc thẳng dòng của em cơ sở khác');

-- Giáo viên (Được phân công), phụ huynh: không đọc.
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select is(pg_temp.err($$select app.student_legacy_attendance(pg_temp.sid('HS1102-1'))$$), 'HMT_KHONG_CO_QUYEN', 'Bị chặn: giáo viên không đọc lịch sử điểm danh cũ');
select is((select count(id)::int from app.legacy_attendance_history), 0, 'Bị chặn: giáo viên đọc thẳng bảng không thấy dòng nào');
select pg_temp.claims(pg_temp.uid('ph'), 'aal1');
select is(pg_temp.err($$select app.student_legacy_attendance(pg_temp.sid('HS1102-1'))$$), 'HMT_KHONG_CO_QUYEN', 'Bị chặn: phụ huynh không đọc lịch sử điểm danh cũ');
select is((select count(id)::int from app.legacy_attendance_history), 0, 'Bị chặn: phụ huynh đọc thẳng bảng không thấy dòng nào');
-- Nhân sự không có quyền xem học sinh (phạm vi rỗng) cũng bị chặn (bài tái hiện lỗi NULL lọt qua câu if, pgTAP 56 sha 652a4a5f).
select pg_temp.sudo($$update app.permission set is_active = false where role_code = 'CSKH' and module_code = 'STUDENT' and action_code = 'XEM'$$);
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is(pg_temp.err($$select app.student_legacy_attendance(pg_temp.sid('HS1102-1'))$$), 'HMT_KHONG_CO_QUYEN',
          'Bị chặn: nhân sự không có quyền xem học sinh không đọc lịch sử điểm danh cũ');
select is((select count(id)::int from app.legacy_attendance_history), 0, 'Bị chặn: nhân sự không có quyền xem học sinh đọc thẳng bảng không thấy dòng nào');

reset role;
select is(has_function_privilege('anon', 'app.student_legacy_attendance(uuid, integer, integer)', 'execute'), false, 'Bị chặn: khách chưa đăng nhập không gọi hàm đọc');
select is(has_function_privilege('anon', 'app.import_legacy_attendance(text, text, jsonb, boolean)', 'execute'), false, 'Bị chặn: khách chưa đăng nhập không gọi hàm nạp');
select is(has_function_privilege('authenticated', 'app.import_legacy_attendance_one(text, text, jsonb, boolean)', 'execute'), false,
          'Bị chặn: người dùng không gọi thẳng hàm nạp một dòng');
select is((select action from app.purge_scope where table_name = 'app.legacy_attendance_history'::regclass), 'XOA',
          'Đúng: công cụ dọn một cơ sở ở staging xoá bảng này');
select is((select provolatile::text from pg_proc where oid = 'app.student_legacy_attendance(uuid, integer, integer)'::regprocedure), 's',
          'Đúng: hàm đọc chỉ đọc (stable)');

select * from finish();
rollback;
