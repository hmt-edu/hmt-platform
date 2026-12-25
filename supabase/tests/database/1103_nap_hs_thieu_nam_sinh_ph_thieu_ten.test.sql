-- Mig 1103: nạp học sinh thiếu năm sinh, phụ huynh thiếu tên CHỈ khi dòng có cờ co_nap; luật cũ giữ cho dòng không cờ. Dữ liệu giả.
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
create function pg_temp.imp(p_kind text, p_rows jsonb) returns jsonb language sql as
  $$ select app.import_records(p_kind, p_rows, true, 'nap1103.csv') $$;
create function pg_temp.hs(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.warn(p_res jsonb, p_row integer) returns text language sql as
  $$ select coalesce(string_agg(w, ' | '), '') from jsonb_array_elements(p_res -> 'rows') r, jsonb_array_elements_text(r -> 'warnings') w
      where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1103.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1103.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
create temp table kq (k text primary key, j jsonb);
grant all on kq to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into kq select 'PH', pg_temp.imp('PHU_HUYNH', jsonb_build_array(
  jsonb_build_object('row', 2, 'ma_cu', 'PH1103-1', 'ho_ten', 'Phụ huynh giả 1103', 'sdt', '0900110301', 'co_so', 'CS5'),
  jsonb_build_object('row', 3, 'ma_cu', 'PH1103-2', 'ho_ten', '', 'sdt', '0900110302', 'co_so', 'CS5', 'co_nap', 'thieu_ten_ph'),
  jsonb_build_object('row', 4, 'ma_cu', 'PH1103-3', 'ho_ten', '', 'sdt', '0900110303', 'co_so', 'CS5'),
  jsonb_build_object('row', 5, 'ma_cu', 'PH1103-4', 'ho_ten', '', 'sdt', '0900110304', 'co_so', 'CS5', 'co_nap', 'thieu_nam_sinh')));
insert into kq select 'HS', pg_temp.imp('HOC_SINH', jsonb_build_array(
  jsonb_build_object('row', 2, 'ma_cu', 'HS1103-1', 'ho_ten', 'Em Giả Thiếu Năm', 'ngay_sinh', '', 'sdt_ph', '0900110301', 'co_so', 'CS5',
                     'khoi', '7', 'co_nap', 'THIEU_NAM_SINH'),
  jsonb_build_object('row', 3, 'ma_cu', 'HS1103-2', 'ho_ten', 'Em Giả Không Cờ', 'ngay_sinh', '', 'sdt_ph', '0900110301', 'co_so', 'CS5'),
  jsonb_build_object('row', 4, 'ma_cu', 'HS1103-3', 'ho_ten', 'Em Giả Cờ Khác', 'ngay_sinh', '', 'sdt_ph', '0900110301', 'co_so', 'CS5',
                     'co_nap', 'thieu_ten_ph'),
  jsonb_build_object('row', 5, 'ma_cu', 'HS1103-4', 'ho_ten', 'Em Giả Có Năm', 'ngay_sinh', '2013', 'sdt_ph', '0900110302', 'co_so', 'CS5',
                     'khoi', '3', 'co_nap', 'thieu_nam_sinh, thieu_ten_ph'),
  jsonb_build_object('row', 6, 'ma_cu', 'HS1103-5', 'ho_ten', 'em giả thiếu năm', 'ngay_sinh', '', 'sdt_ph', '0900110301', 'co_so', 'CS5',
                     'co_nap', 'thieu_nam_sinh')));
reset role;

-- T5 phụ huynh
select is((select pg_temp.hs(j, 2, 'status') from kq where k = 'PH'), 'HOP_LE', 'Đúng: phụ huynh có tên nạp như cũ');
select is((select pg_temp.hs(j, 3, 'status') from kq where k = 'PH'), 'HOP_LE', 'Đúng: phụ huynh trống tên có cờ thieu_ten_ph vẫn nạp');
select is((select full_name from app.parent where legacy_ref = 'PH1103-2'), 'Chưa có tên phụ huynh', 'Phụ huynh thiếu tên ghi «Chưa có tên phụ huynh»');
select ok((select pg_temp.warn(j, 3) like '%[THIEU_TEN_PH]%' from kq where k = 'PH'), 'Phụ huynh thiếu tên: có cảnh báo dòng');
select is((select pg_temp.hs(j, 4, 'status') from kq where k = 'PH'), 'LOI', 'Chặn: phụ huynh trống tên không cờ vẫn lỗi');
select is((select pg_temp.hs(j, 5, 'status') from kq where k = 'PH'), 'LOI', 'Chặn: cờ thieu_nam_sinh không nới tên phụ huynh');

-- T1, T2, T3 học sinh
select is((select pg_temp.hs(j, 2, 'status') from kq where k = 'HS'), 'HOP_LE', 'Đúng: học sinh trống năm sinh có cờ (không phân biệt hoa thường) vẫn nạp');
select ok((select birth_year is null and birth_year_missing and birth_date is null from app.student where legacy_ref = 'HS1103-1'),
          'Học sinh thiếu năm sinh: năm sinh trống thật, có đánh dấu');
select is((select grade::int from app.student where legacy_ref = 'HS1103-1'), 7, 'Thiếu năm sinh: khối lấy từ tệp');
select ok((select pg_temp.warn(j, 2) like '%[THIEU_NAM_SINH]%' and pg_temp.warn(j, 2) not like '%khác khối tính%' from kq where k = 'HS'),
          'Thiếu năm sinh: cảnh báo [THIEU_NAM_SINH], không cảnh báo lệch khối');
select is((select pg_temp.hs(j, 3, 'status') from kq where k = 'HS'), 'LOI', 'Chặn: học sinh trống năm sinh không cờ vẫn lỗi (R-V2-29)');
select is((select pg_temp.hs(j, 4, 'status') from kq where k = 'HS'), 'LOI', 'Chặn: cờ thieu_ten_ph không nới năm sinh học sinh');
select is((select pg_temp.hs(j, 5, 'status') from kq where k = 'HS'), 'HOP_LE', 'Có năm sinh mà có cờ: nạp như thường');
select ok((select birth_year = 2013 and not birth_year_missing and grade is null from app.student where legacy_ref = 'HS1103-4'),
          'Có năm sinh: không đánh dấu, không lưu khối tệp');
-- T4
-- Hồ sơ khớp đã mang mã cũ khác nên luật mig 946 trả lỗi «mã cũ khác»: chứng tỏ hai em trống năm sinh được coi là một.
select is((select pg_temp.hs(j, 6, 'status') from kq where k = 'HS'), 'LOI', 'Trùng R-CRM-27: cùng phụ huynh, tên, cả hai trống năm sinh là một em');
select ok((select pg_temp.hs(j, 6, 'message') like '%mã cũ khác%' from kq where k = 'HS'), 'Trùng R-CRM-27 khi trống năm sinh: báo trùng hồ sơ mang mã cũ khác');

-- T2: đường khác vẫn bị chặn ở tầng bảng
select throws_ok($$ insert into app.student (code, parent_id, full_name, branch_id)
                    values ('HS1103X', (select id from app.parent where legacy_ref = 'PH1103-1'), 'Em Giả Tạo Tay', (select id from app.branch where code = 'CS5')) $$,
                 '23514', null, 'Chặn: tạo học sinh không năm sinh, không đánh dấu (tạo tay, Phiếu Test) bị ràng buộc bảng chặn');

-- T3, T6: hồ sơ, danh sách, lọc (mig 1012: vai authenticated không đọc cột legacy_ref, nên lấy id trước khi đổi vai)
insert into kq select 'ID_HS1', to_jsonb(id) from app.student where legacy_ref = 'HS1103-1';
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select (app.get_student_record((select (j #>> '{}')::uuid from kq where k = 'ID_HS1')) ->> 'grade')::int), 7,
          'Hồ sơ học sinh thiếu năm sinh hiện khối tệp');
select ok((select bool_and((r ->> 'birth_year_missing')::boolean)
             from jsonb_array_elements(app.list_students('{"missing_birth_year": true}'::jsonb, 'code_asc', 100, 0) -> 'rows') r),
          'Lọc «Thiếu năm sinh»: chỉ ra em thiếu năm sinh');
select ok((select count(*) >= 1 from jsonb_array_elements(app.list_students('{"missing_birth_year": true, "search": "thieu nam"}'::jsonb, 'code_asc', 100, 0) -> 'rows')),
          'Lọc «Thiếu năm sinh»: có em vừa nạp');
select ok((select count(*) = 1 and bool_and(r ->> 'full_name' = 'Chưa có tên phụ huynh')
             from jsonb_array_elements(app.list_parents('{"missing_name": true, "search": "0900110302"}'::jsonb, 'code_asc', 100, 0) -> 'rows') r),
          'Lọc «Thiếu tên phụ huynh»: ra phụ huynh nạp thiếu tên');
select is((select count(*)::int from jsonb_array_elements(app.list_parents('{"missing_name": true, "search": "0900110301"}'::jsonb, 'code_asc', 100, 0) -> 'rows')),
          0, 'Lọc «Thiếu tên phụ huynh»: phụ huynh có tên không ra');
reset role;

-- T7: nhập năm sinh thì tắt cờ, bỏ khối file
update app.student set birth_year = 2014 where legacy_ref = 'HS1103-1';
select ok((select not birth_year_missing and grade is null from app.student where legacy_ref = 'HS1103-1'),
          'Nhập năm sinh: tắt cờ thiếu năm sinh, bỏ khối file');
select throws_ok($$ update app.student set birth_year = null where legacy_ref = 'HS1103-1' $$,
                 '23514', null, 'Chặn: xoá năm sinh của em đã có năm sinh');

select * from finish();
rollback;
