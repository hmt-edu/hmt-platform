-- Mig 1115 (Chat 18:33 25/12): máy chủ che mã cũ với người không có ADMIN · Xem; Quản trị thấy đủ. Dữ liệu giả (mã cũ giả dạng SĐT|tên|ngày).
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
create function pg_temp.err(p_sql text) returns text language plpgsql security definer as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
/* Bản không security definer: chạy đúng quyền người gọi (bài thu quyền cột). */
create function pg_temp.err_inv(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return 'KHONG_LOI';
exception when others then
  return sqlstate;
end $$;
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale'), ('bm'), ('gv');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@che1115.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@che1115.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code)
select id, case key when 'admin' then 'ADMIN' when 'sale' then 'SALES' when 'bm' then 'BRANCH_MANAGER' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"0900111501","ho_ten":"Phụ huynh giả","sdt":"0900111501","co_so":"CS5"}]'::jsonb,
          true, 'ph.csv') ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[{"row":2,"ma_cu":"0900111501|Em Gia Mot|2014-01-01","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01",
          "sdt_ph":"0900111501","khoi":"6","co_so":"CS5"}]'::jsonb, true, 'hs.csv') ->> 'imported'), '1', 'Học sinh nền nạp được (mã cũ có SĐT, tên, ngày)');
select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', 'LR-0900111501|Em Gia Mot|2014-01-01-TOAN',
  'loai_lop', 'Lớp riêng', 'mon', 'Toán', 'khoi', '6', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy',
  'co_so', 'CS5', 'so_buoi', '20', 'so_buoi_da_hoc', '0', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp riêng nền nạp được');

reset role;
create temp table ids as
  select (select id from app.student where legacy_ref = '0900111501|Em Gia Mot|2014-01-01') as sid,
         (select id from app.class where legacy_ref = 'LR-0900111501|Em Gia Mot|2014-01-01-TOAN') as cid;
grant select on ids to authenticated;
create function pg_temp.sid() returns uuid language sql stable as $$ select sid from ids $$;
create function pg_temp.cid() returns uuid language sql stable as $$ select cid from ids $$;
create function pg_temp.class_ref() returns text language sql stable security definer as $$ select legacy_ref from app.class where id = pg_temp.cid() $$;
create function pg_temp.list_ref() returns text language sql as $$
  select r ->> 'legacy_ref' from jsonb_array_elements(app.list_students('{}'::jsonb, null, 100, 0) -> 'rows') r where (r ->> 'id')::uuid = pg_temp.sid() $$;
create function pg_temp.class_list_ref() returns text language sql as $$
  select r ->> 'legacy_ref' from jsonb_array_elements(app.list_classes('{}'::jsonb, null, 100, 0) -> 'rows') r where (r ->> 'id')::uuid = pg_temp.cid() $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;

-- ================= C1: hàm che dùng chung =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(app.legacy_ref_for_viewer('0900111501|Em Gia Mot|2014-01-01'), '0900111501|Em Gia Mot|2014-01-01', 'Quản trị: mã cũ đủ');
select is(app.legacy_ref_for_viewer('8H2'), '8H2', 'Quản trị: mã lớp chung giữ nguyên');
select pg_temp.claims(pg_temp.uid('sale'), 'aal1');
select is(app.legacy_ref_for_viewer('0900111501|Em Gia Mot|2014-01-01'), null, 'Sale: mã cũ có SĐT, tên, ngày bị che hết');
select is(app.legacy_ref_for_viewer('LR-0900111501|Em Gia Mot|2014-01-01-TOAN'), 'LR', 'Sale: mã lớp riêng chỉ còn tiền tố LR (như maCuHienThi)');
select is(app.legacy_ref_for_viewer('8H2'), '8H2', 'Sale: mã lớp chung là mã thật, giữ nguyên');

-- ================= C2: học sinh =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(app.get_student_record(pg_temp.sid()) ->> 'legacy_ref', '0900111501|Em Gia Mot|2014-01-01', 'Quản trị: hồ sơ học sinh có mã cũ đủ');
select is(pg_temp.list_ref(), '0900111501|Em Gia Mot|2014-01-01', 'Quản trị: danh sách học sinh có mã cũ đủ');
select pg_temp.claims(pg_temp.uid('sale'), 'aal1');
select is(app.get_student_record(pg_temp.sid()) ->> 'legacy_ref', null, 'Chặn: Sale không nhận mã cũ đủ ở hồ sơ học sinh (lỗi Tester 17:58)');
select is(pg_temp.list_ref(), null, 'Chặn: Sale không nhận mã cũ đủ ở danh sách học sinh');
select pg_temp.claims(pg_temp.uid('bm'), 'aal2');
select is(pg_temp.list_ref(), null, 'Chặn: Trưởng cơ sở không nhận mã cũ đủ ở danh sách học sinh');

-- ================= C2: lớp =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(app.get_class_record(pg_temp.cid()) ->> 'legacy_ref', 'LR-0900111501|Em Gia Mot|2014-01-01-TOAN', 'Quản trị: hồ sơ lớp có mã cũ đủ');
select is(pg_temp.class_list_ref(), 'LR-0900111501|Em Gia Mot|2014-01-01-TOAN', 'Quản trị: danh sách lớp có mã cũ đủ');
select pg_temp.claims(pg_temp.uid('bm'), 'aal2');
select is(app.get_class_record(pg_temp.cid()) ->> 'legacy_ref', 'LR', 'Chặn: Trưởng cơ sở chỉ thấy LR ở hồ sơ lớp');
select is(pg_temp.class_list_ref(), 'LR', 'Chặn: Trưởng cơ sở chỉ thấy LR ở danh sách lớp');

-- ================= C4 (Chat 19:25): chỉ Quản trị ghi mã cũ của lớp =================
select is(pg_temp.err(format($$select app.save_class_info(%L, '{"legacy_ref":"LR"}'::jsonb)$$, pg_temp.cid())), 'KHONG_LOI', 'Trưởng cơ sở lưu lớp gửi lại mã đã che: lưu được');
select is(pg_temp.class_ref(), 'LR-0900111501|Em Gia Mot|2014-01-01-TOAN', 'Chặn: lưu lớp gửi lại mã đã che, mã cũ thật giữ nguyên (khoá nạp lại)');
select is(pg_temp.err(format($$select app.save_class_info(%L, '{"legacy_ref":"LR-MOI-9Z15"}'::jsonb)$$, pg_temp.cid())), 'KHONG_LOI', 'Trưởng cơ sở gõ mã cũ khác: lưu được phần còn lại');
select is(pg_temp.class_ref(), 'LR-0900111501|Em Gia Mot|2014-01-01-TOAN', 'Chặn: người không phải Quản trị không đổi được mã cũ của lớp');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err(format($$select app.save_class_info(%L, '{"legacy_ref":"LR-MOI-9Z15"}'::jsonb)$$, pg_temp.cid())), 'KHONG_LOI', 'Quản trị đổi mã cũ của lớp: lưu được');
select is(pg_temp.class_ref(), 'LR-MOI-9Z15', 'Quản trị đổi mã cũ: ghi mã mới');
reset role;
select ok(pg_get_functiondef('app.create_class(jsonb)'::regprocedure) like '%then nullif(p_data ->> ''legacy_ref'', '''') end /* 1115 C4 */%',
          'Tạo lớp: chỉ Quản trị ghi mã cũ, người khác để trống');
set local role authenticated;

-- ================= C2: hàm trả cả dòng dùng hàm che =================
reset role;
select ok(pg_get_functiondef('app.get_lead(uuid)'::regprocedure) like '%legacy_ref_for_viewer(v.legacy_ref)%', 'get_lead che mã cũ');
select ok(pg_get_functiondef('app.get_opportunity(uuid)'::regprocedure) like '%legacy_ref_for_viewer(v.legacy_ref)%', 'get_opportunity che mã cũ');
select ok(pg_get_functiondef('app.get_order(uuid)'::regprocedure) like '%legacy_ref_for_viewer(o.legacy_ref)%', 'get_order che mã cũ');
select ok(pg_get_functiondef('app.get_quotation(uuid)'::regprocedure) like '%legacy_ref_for_viewer(q.legacy_ref)%', 'get_quotation che mã cũ');
select ok(pg_get_functiondef('app.get_student_test(uuid)'::regprocedure) like '%legacy_ref_for_viewer(v.legacy_ref)%', 'get_student_test che mã cũ');
select ok(pg_get_functiondef('app.enrollment_record(uuid)'::regprocedure) like '%legacy_ref_for_viewer(e.legacy_ref)%', 'enrollment_record: Quản trị thấy đủ, vai khác che');

-- ================= C5: hồ sơ ghi danh có cờ nạp từ dữ liệu cũ =================
select ok(pg_get_functiondef('app.enrollment_record(uuid)'::regprocedure) like '%''is_imported'', e.legacy_ref is not null%',
          'Hồ sơ ghi danh trả cờ is_imported (nút Sửa tiền đầu kỳ không phụ thuộc mã cũ đã che)');

-- ================= C3: phiếu kiểm tra không đọc thẳng được mã cũ =================
select ok(not has_column_privilege('authenticated', 'app.student_test', 'legacy_ref', 'select'), 'Chặn: người dùng không đọc thẳng student_test.legacy_ref');
select ok(not has_column_privilege('authenticated', 'app.student_test', 'search_text', 'select'), 'Chặn: người dùng không đọc thẳng student_test.search_text');
select ok(has_column_privilege('authenticated', 'app.student_test', 'code', 'select'), 'Cột khác của phiếu kiểm tra vẫn đọc được');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select is(pg_temp.err_inv($$select legacy_ref from app.student_test limit 1$$), '42501', 'Chặn: giáo viên đọc thẳng mã cũ phiếu kiểm tra bị từ chối');
select is(pg_temp.err_inv($$select id, code from app.student_test limit 1$$), 'KHONG_LOI', 'Giáo viên vẫn đọc cột khác của phiếu kiểm tra');

select * from finish();
rollback;
