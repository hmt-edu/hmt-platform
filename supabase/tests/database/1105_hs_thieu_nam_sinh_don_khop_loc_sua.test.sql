-- Mig 1105: học sinh nạp thiếu năm sinh (mig 1103) ở trình đơn, khớp hồ sơ, lọc khối, sửa hồ sơ. Dữ liệu giả, môn Toán.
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
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.msg(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
end $$;
create function pg_temp.st(p_code text) returns app.student language sql stable security definer as $$ select * from app.student where code = p_code $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1105.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1105.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Dữ liệu giả: hai phụ huynh. PH1: một em thiếu năm sinh (khối tệp 7), một em có năm sinh. PH2: hai hồ sơ cùng tên thiếu năm sinh.
select set_config('hmt.migration', 'on', true);
insert into app.parent (code, full_name, phone, branch_id)
select c, 'Phụ huynh giả ' || c, ph, (select id from app.branch where code = 'CS5')
  from (values ('PH-T1105-1', '0900110591'), ('PH-T1105-2', '0900110592')) v(c, ph);
insert into app.student (code, parent_id, full_name, birth_year, birth_year_missing, grade, school, branch_id, legacy_ref)
select v.c, (select id from app.parent where code = v.ph), v.nm, v.yr, v.yr is null, v.g, null, (select id from app.branch where code = 'CS5'), v.lr
  from (values ('HS-T1105-A', 'PH-T1105-1', 'Em Giả Toán Một', null::int, 7::smallint, null::text),
               ('HS-T1105-B', 'PH-T1105-1', 'Em Giả Toán Hai', 2013, null, null),
               ('HS-T1105-C', 'PH-T1105-2', 'Em Giả Toán Ba', null, 6, 'HST1105-C'),
               ('HS-T1105-D', 'PH-T1105-2', 'em giả toán ba', null, 6, 'HST1105-D'),
               ('HS-T1105-E', 'PH-T1105-2', 'Em Giả Toán Năm', null, 8, 'HST1105-E')) v(c, ph, nm, yr, g, lr);
-- Đơn đầu kỳ giả (không cần gốc cơ hội hay phiếu tái tục): dòng 1 gắn hồ sơ thiếu năm sinh.
insert into app.sales_order (code, branch_id, parent_id, priced_on, is_opening)
select 'DH-T1105', branch_id, id, current_date, true from app.parent where code = 'PH-T1105-1';
insert into app.sales_order_line (order_id, branch_id, line_no, student_id, package_code, package_name, package_type_code, unit_code,
                                  quantity, unit_price, gross_amount, line_total, opening_amount)
select o.id, o.branch_id, 1, (pg_temp.st('HS-T1105-A')).id, 'TOAN-GIA', 'Toán giả', 'LOP', 'GIO', 1, 0, 0, 0, 1
  from app.sales_order o where o.code = 'DH-T1105';
select set_config('hmt.migration', '', true);

-- (1) Trình đơn: vẫn chặn, câu báo chỉ về hồ sơ học sinh có mã.
select is(pg_temp.err($$select app.assert_order_students_complete((select id from app.sales_order where code = 'DH-T1105'))$$),
          'HMT_EM_THIEU_THONG_TIN', 'Chặn (R-TIEN-35): dòng gắn hồ sơ thiếu năm sinh vẫn không trình được');
select ok(pg_temp.msg($$select app.assert_order_students_complete((select id from app.sales_order where code = 'DH-T1105'))$$)
          like '%Dòng 1: học sinh Em Giả Toán Một thiếu năm sinh, bổ sung ở hồ sơ học sinh HS-T1105-A%',
          'Mig 1105: câu báo nói bổ sung ở hồ sơ học sinh kèm mã');
select ok(pg_temp.msg($$select app.assert_order_students_complete((select id from app.sales_order where code = 'DH-T1105'))$$)
          not like '%danh sách em của cơ hội%', 'Mig 1105: dòng có hồ sơ không bảo sửa ở cơ hội');

-- (2) Khớp hồ sơ: đúng một hồ sơ thiếu năm sinh thì khớp và ghi năm sinh.
select is(app.find_student_match((pg_temp.st('HS-T1105-A')).parent_id, 'em gia toan mot', 2014), (pg_temp.st('HS-T1105-A')).id,
          'Đúng: cùng phụ huynh, tên chuẩn hoá, hồ sơ thiếu năm sinh thì khớp');
select is(app.find_student_match((pg_temp.st('HS-T1105-B')).parent_id, 'Em Giả Toán Hai', 2014), null,
          'Chặn: hồ sơ có năm sinh khác thì không khớp (luật cũ)');
select is(app.find_or_create_student((pg_temp.st('HS-T1105-A')).parent_id, 'Em Giả Toán Một', 2014, null, null, null, null,
                                     (pg_temp.st('HS-T1105-A')).branch_id), (pg_temp.st('HS-T1105-A')).id,
          'Đúng: tạo từ cơ hội, Phiếu Test dùng lại hồ sơ thiếu năm sinh, không tạo hồ sơ mới');
select ok((select birth_year = 2014 and not birth_year_missing and grade is null from app.student where code = 'HS-T1105-A'),
          'Đúng: hồ sơ khớp được ghi năm sinh, tắt cờ, bỏ khối tệp');
select is((select count(*)::int from app.student where parent_id = (pg_temp.st('HS-T1105-A')).parent_id), 2,
          'Đúng: không có hồ sơ thứ ba');
select is(pg_temp.err($$select app.find_or_create_student((pg_temp.st('HS-T1105-C')).parent_id, 'Em Giả Toán Ba', 2015, null, null, null, null,
                                                           (pg_temp.st('HS-T1105-C')).branch_id)$$),
          'HMT_HOC_SINH_NHIEU_HO_SO', 'Chặn: hai hồ sơ cùng tên thiếu năm sinh thì báo lỗi, không đoán');
select is((select count(*)::int from app.student where parent_id = (pg_temp.st('HS-T1105-C')).parent_id), 3,
          'Chặn: không tạo hồ sơ mới khi không biết chọn hồ sơ nào');
select is(app.find_student_match((pg_temp.st('HS-T1105-C')).parent_id, 'Em Giả Toán Ba', 2015), null,
          'Hộp xem trước đơn: hai hồ sơ thiếu năm sinh thì không chọn hồ sơ nào');

-- (3) Lọc, đếm nhóm Khối theo khối đang hiện (khối tệp khi trống năm sinh). Gọi bằng quyền Admin.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select ok((select bool_or(r ->> 'code' = 'HS-T1105-E') from jsonb_array_elements(
             app.list_students(jsonb_build_object('grade', '8', 'search', 'Em Giả Toán Năm'), null, 50, 0) -> 'rows') r),
          'Đúng: lọc Khối 8 ra em thiếu năm sinh có khối tệp 8');
select ok(not coalesce((select bool_or(r ->> 'code' = 'HS-T1105-E') from jsonb_array_elements(
             app.list_students(jsonb_build_object('grade', '7', 'search', 'Em Giả Toán Năm'), null, 50, 0) -> 'rows') r), false),
          'Chặn: lọc Khối 7 không ra em có khối tệp 8');
select ok(app.student_group_counts(jsonb_build_object('search', 'Em Giả Toán Năm'), array['grade'])::text like '%"8"%',
          'Đúng: đếm nhóm Khối xếp em thiếu năm sinh vào khối tệp');

-- (4) Sửa hồ sơ: em có cờ lưu được trường khác khi năm sinh vẫn trống; em có năm sinh thì vẫn bắt buộc.
select is(pg_temp.err($$select app.update_student((pg_temp.st('HS-T1105-E')).id, jsonb_build_object('school', 'THCS Giả Toán'))$$), null,
          'Đúng: em thiếu năm sinh sửa trường học khi năm sinh vẫn trống');
reset role;
select ok((select school = 'THCS Giả Toán' and birth_year is null and birth_year_missing and grade = 8 from app.student where code = 'HS-T1105-E'),
          'Đúng: lưu xong cờ thiếu năm sinh và khối tệp giữ nguyên');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err($$select app.update_student((pg_temp.st('HS-T1105-B')).id, jsonb_build_object('birth_year', null))$$),
          'HMT_THIEU_HOC_SINH', 'Chặn: em đã có năm sinh không xoá trống được năm sinh');
select is(pg_temp.err($$select app.update_student((pg_temp.st('HS-T1105-E')).id, jsonb_build_object('birth_year_missing', false, 'school', 'X'))$$),
          null, 'Gửi khoá birth_year_missing lên không đổi được cờ');
reset role;
select ok((select birth_year_missing from app.student where code = 'HS-T1105-E'), 'Cờ đọc từ hồ sơ cũ, không lấy từ dữ liệu gửi lên');

-- (2) Đường nạp: dòng có năm sinh, hồ sơ thiếu năm sinh cùng phụ huynh, tên mang mã cũ KHÁC thì báo lỗi (luật mig 946), không tạo hồ sơ thứ hai.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select r ->> 'status' from jsonb_array_elements(app.import_records('HOC_SINH', jsonb_build_array(
             jsonb_build_object('row', 2, 'ma_cu', 'HST1105-MOI', 'ho_ten', 'Em Giả Toán Năm', 'ngay_sinh', '2012', 'sdt_ph', '0900110592', 'co_so', 'CS5')),
             true, 'nap1105.csv') -> 'rows') r), 'LOI', 'Chặn: nạp dòng có năm sinh khớp hồ sơ thiếu năm sinh mang mã cũ khác thì lỗi');
select is((select r ->> 'status' from jsonb_array_elements(app.import_records('HOC_SINH', jsonb_build_array(
             jsonb_build_object('row', 2, 'ma_cu', 'HST1105-MOI2', 'ho_ten', 'Em Giả Toán Ba', 'ngay_sinh', '2012', 'sdt_ph', '0900110592', 'co_so', 'CS5')),
             true, 'nap1105.csv') -> 'rows') r), 'LOI', 'Chặn: nạp khớp hai hồ sơ thiếu năm sinh thì lỗi');
reset role;
select is((select count(*)::int from app.student where parent_id = (pg_temp.st('HS-T1105-C')).parent_id), 3,
          'Chặn: nạp không tạo thêm hồ sơ cho em đã có');
-- Hồ sơ thiếu năm sinh chưa có mã cũ: dòng nạp gắn mã cũ và ghi năm sinh vào.
select set_config('hmt.migration', 'on', true);
update app.student set legacy_ref = null where code = 'HS-T1105-E';
select set_config('hmt.migration', '', true);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select r ->> 'status' from jsonb_array_elements(app.import_records('HOC_SINH', jsonb_build_array(
             jsonb_build_object('row', 2, 'ma_cu', 'HST1105-E2', 'ho_ten', 'Em Giả Toán Năm', 'ngay_sinh', '2012', 'sdt_ph', '0900110592', 'co_so', 'CS5')),
             true, 'nap1105.csv') -> 'rows') r), 'TRUNG', 'Đúng: nạp khớp hồ sơ thiếu năm sinh chưa có mã cũ');
reset role;
select ok((select legacy_ref = 'HST1105-E2' and birth_year = 2012 and not birth_year_missing from app.student where code = 'HS-T1105-E'),
          'Đúng: hồ sơ được gắn mã cũ và ghi năm sinh của dòng nạp');

select * from finish();
rollback;
