-- Mig 1002 (Soi UX Tuyển sinh 23/12): việc chờ duyệt không phụ huynh gom một thẻ (TS 48), dòng nhập trùng SĐT trả id hồ sơ
-- trùng khi xem được (TS 56), danh sách Phiếu Test có SĐT phụ huynh (TS 42). Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select plan(22);

create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.res(p_result jsonb, p_row integer) returns jsonb language sql immutable as
  'select r from jsonb_array_elements($1 -> ''rows'') r where (r ->> ''row'')::integer = $2';
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1'), ('bm1'), ('admin'), ('gv1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1002.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select id, 'Giả ' || key, key || '@t1002.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('sales1', 'SALES'), ('bm1', 'BRANCH_MANAGER'), ('admin', 'ADMIN'), ('gv1', 'TEACHER')) v (key, role) on v.key = u.key;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
grant execute on function pg_temp.uid(text), pg_temp.cs(text) to public;

create temp table id (key text primary key, id uuid not null default gen_random_uuid());
insert into id (key) values ('en'), ('h1'), ('h2'), ('l5'), ('o1'), ('p1'), ('s1'), ('t1');
grant select on id to authenticated;
create function pg_temp.i(p_key text) returns uuid language sql stable as $$ select id from id where key = p_key $$;
grant execute on function pg_temp.i(text) to public;

-- Dữ liệu dựng thẳng (tắt trigger, khoá ngoại trong giao dịch của bài): chỉ để thử hàm đọc.
set local session_replication_role = replica;
-- Hai yêu cầu buổi chờ duyệt (loại duyệt không gắn phụ huynh): hai việc chờ duyệt không phụ huynh.
-- (Bảo lưu, hoàn phí… luôn có phụ huynh qua ghi danh nên gom theo phụ huynh, không dùng ở đây.)
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions, status_code)
values (pg_temp.i('en'), 'LOP1002', pg_temp.cs('CS1'), '2627', 'TOAN', 'K09', 'CB', 'A', current_date, 10, 'DA_DUYET');
insert into app.session_request (id, code, branch_id, kind, class_id, session_date, start_time, end_time, status_code, created_by, submitted_at)
select pg_temp.i(k), 'YC1002' || k, pg_temp.cs('CS1'), 'CUNG_CO', pg_temp.i('en'), current_date + 3, '18:00', '19:30', 'CHO_DUYET',
       pg_temp.uid('sales1'), now() - interval '5 hours'
  from unnest(array['h1', 'h2']) k;
-- Lead ở CS5 (ngoài phạm vi của sale CS1) mang SĐT 0900010025.
insert into app.lead (id, code, parent_name, parent_phone, branch_id, owner_id, source_type_code, source_code)
values (pg_temp.i('l5'), 'LDT1002', 'Chị CS5 giả', '0900010025', pg_temp.cs('CS5'), gen_random_uuid(), 'MARKETING', 'WEBSITE');
-- Phiếu Test của phụ huynh có SĐT.
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.i('p1'), 'PHT1002', 'Phụ huynh giả 1002', '0900010021', pg_temp.cs('CS1'));
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id) values (pg_temp.i('s1'), 'HST1002', pg_temp.i('p1'), 'Em Toán 1002', 2013, pg_temp.cs('CS1'));
-- Danh sách Phiếu Test nối bắt buộc với cơ hội gốc: dựng một cơ hội giả.
insert into app.opportunity (id, code, parent_id, branch_id, owner_id, source_type_code, source_code)
values (pg_temp.i('o1'), 'COT1002', pg_temp.i('p1'), pg_temp.cs('CS1'), pg_temp.uid('bm1'), 'MARKETING', 'FACEBOOK_ADS');
-- Giáo viên gv1 chấm phiếu này (phạm vi DUOC_PHAN_CONG). search_text ghi tay như trigger (trigger tắt khi dựng).
insert into app.student_test (id, code, opportunity_id, prospect_student_id, student_id, branch_id, test_branch_id, created_branch_id, subject_code, grade_code, mode_code, level_code, scheduled_at, owner_id, grader_id, legacy_ref, search_text)
values (pg_temp.i('t1'), 'PKT1002', pg_temp.i('o1'), gen_random_uuid(), pg_temp.i('s1'), pg_temp.cs('CS1'), pg_temp.cs('CS1'), pg_temp.cs('CS1'),
        'TOAN', 'K08', 'OFFLINE', 'CB', now() + interval '1 day', pg_temp.uid('bm1'), pg_temp.uid('gv1'),
        -- Mã cũ dữ liệu nạp có dạng «SĐT|tên|ngày sinh» (Chat 03:53): giáo viên cũng không được dò qua đây.
        '0900010029|Em Toán 1002|2013', app.fold_text('PKT1002 Em Toán 1002 Phụ huynh giả 1002 0900010021 0900010029|Em Toán 1002|2013'));
set local session_replication_role = origin;
-- Khối mong đợi tính bằng chính hàm mig 950 (vai chủ DB, vì hàm đã thu quyền gọi thẳng).
create temp table g as select 'K' || lpad(app.student_grade(2013, (select id from app.branch where code = 'CS1'))::text, 2, '0') as code;
grant select on g to authenticated;

set local role authenticated;

-- ===== TS 48: việc chờ duyệt không phụ huynh gom một thẻ =====
select pg_temp.claims(pg_temp.uid('bm1'));
create temp table w as select app.list_my_work('{}', 100) as r;
select is((select count(*)::int from w, jsonb_array_elements(r -> 'cards') c
            where c ->> 'group_key' like 'APPROVAL:%'), 0,
          'Việc chờ duyệt không phụ huynh: không còn thẻ riêng cho từng việc');
select is((select count(*)::int from w, jsonb_array_elements(r -> 'cards') c, jsonb_array_elements(c -> 'items') x
            where c ->> 'group_key' = 'APPROVAL' and (x ->> 'entity_id')::uuid in (pg_temp.i('h1'), pg_temp.i('h2'))), 2,
          'Việc chờ duyệt không phụ huynh: hai việc nằm chung một thẻ «Việc chờ duyệt»');
select is((select count(*)::int from w, jsonb_array_elements(r -> 'cards') c where c ->> 'group_key' = 'APPROVAL'), 1,
          'Việc chờ duyệt không phụ huynh: đúng một thẻ');

-- ===== TS 56: dòng nhập trùng SĐT trả id hồ sơ trùng khi xem được =====
select pg_temp.claims(pg_temp.uid('sales1'));
select app.create_lead(jsonb_build_object('parent_name', 'Chị Có Sẵn 1002', 'parent_phone', '0900010020', 'student_name', 'Em Toán',
                       'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));
create temp table prev as select app.import_leads(jsonb_build_array(
  jsonb_build_object('row', 2, 'parent_name', 'Chị Hai', 'parent_phone', '0900010020', 'source_type_code', 'MARKETING',
                     'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'),
  jsonb_build_object('row', 3, 'parent_name', 'Chị Ba', 'parent_phone', '0900010025', 'source_type_code', 'MARKETING',
                     'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'),
  -- Dòng 4 tạo lead mới, dòng 5 trùng chính dòng 4 trong cùng file.
  jsonb_build_object('row', 4, 'parent_name', 'Chị Bốn', 'parent_phone', '0900010024', 'source_type_code', 'MARKETING',
                     'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'),
  jsonb_build_object('row', 5, 'parent_name', 'Chị Năm', 'parent_phone', '0900010024', 'source_type_code', 'MARKETING',
                     'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM')
), false, '{}'::jsonb) as p;
select is((select pg_temp.res(p, 2) ->> 'dup_id' from prev),
          (select id::text from app.lead where parent_phone = '0900010020' and parent_name = 'Chị Có Sẵn 1002'),
          'Trùng hồ sơ xem được: trả id lead trùng để mở');
select is((select pg_temp.res(p, 2) ->> 'dup_kind' from prev), 'LEAD', 'Trùng hồ sơ xem được: trả loại hồ sơ LEAD');
select is((select pg_temp.res(p, 3) ->> 'dup_id' from prev), null, 'Chặn: trùng hồ sơ ngoài phạm vi không lộ id (E67)');
select is((select pg_temp.res(p, 3) ->> 'dup_kind' from prev), null, 'Chặn: trùng hồ sơ ngoài phạm vi không lộ loại hồ sơ');
select is((select pg_temp.res(p, 5) ->> 'status' || ' ' || coalesce(pg_temp.res(p, 5) ->> 'dup_id', 'không id') from prev), 'TRUNG không id',
          'Trùng lead vừa tạo từ dòng trước trong file: báo Trùng, không trả id (xem trước lead đó bị hoàn tác)');

-- ===== TS 42: danh sách Phiếu Test có SĐT phụ huynh =====
select pg_temp.claims(pg_temp.uid('admin'));
create temp table t as select r from jsonb_array_elements(
  app.list_student_tests(jsonb_build_object('owner_id', pg_temp.uid('bm1')), 'time_asc', 100, 0) -> 'rows') r;
select is((select r ->> 'parent_phone' from t where r ->> 'code' = 'PKT1002'), '0900010021', 'Danh sách Phiếu Test trả SĐT phụ huynh');
select is((select r ->> 'parent_name' from t where r ->> 'code' = 'PKT1002'), 'Phụ huynh giả 1002', 'Danh sách Phiếu Test vẫn trả tên phụ huynh như cũ');
select is((select count(*)::int from jsonb_array_elements(
             app.list_student_tests(jsonb_build_object('q', '0900010021'), 'time_asc', 100, 0) -> 'rows') r
            where r ->> 'code' = 'PKT1002'), 1, 'Phạm vi cơ sở trở lên vẫn tìm phiếu bằng SĐT phụ huynh');

-- ===== R-GV-13 (thư Chat 03:40): giáo viên chấm không thấy, không dò được SĐT phụ huynh =====
select pg_temp.claims(pg_temp.uid('gv1'));
create temp table tg as select r from jsonb_array_elements(app.list_student_tests('{}'::jsonb, 'time_asc', 100, 0) -> 'rows') r;
select is((select count(*)::int from tg where r ->> 'code' = 'PKT1002'), 1, 'Giáo viên chấm thấy phiếu mình được phân công');
select is((select r ->> 'parent_phone' from tg where r ->> 'code' = 'PKT1002'), null, 'Chặn: giáo viên chấm không thấy SĐT phụ huynh');
select is((select r ->> 'parent_name' from tg where r ->> 'code' = 'PKT1002'), null, 'Chặn: giáo viên chấm không thấy tên phụ huynh');
select is((app.list_student_tests(jsonb_build_object('q', '0900010021'), 'time_asc', 100, 0) ->> 'total')::int, 0,
          'Chặn: giáo viên chấm gõ SĐT phụ huynh không dò ra phiếu');
select is((app.list_student_tests(jsonb_build_object('q', '0900010029'), 'time_asc', 100, 0) ->> 'total')::int, 0,
          'Chặn: giáo viên chấm gõ SĐT nằm trong mã cũ không dò ra phiếu');
select is((select count(*)::int from jsonb_array_elements(
             app.list_student_tests(jsonb_build_object('q', 'em toan 1002'), 'time_asc', 100, 0) -> 'rows') r
            where r ->> 'code' = 'PKT1002'), 1, 'Giáo viên chấm vẫn tìm phiếu theo tên học sinh');

-- Xuất (góp ý Code B): ma trận mặc định giáo viên không có Xuất; bật tạm trong giao dịch bài kiểm để thử nhánh che.
reset role;
insert into app.permission (role_code, module_code, action_code, scope_code) values ('TEACHER', 'STUDENT_TEST', 'XUAT', 'DUOC_PHAN_CONG');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv1'));
create temp table xg as select r from jsonb_array_elements(app.export_student_tests('{}'::jsonb) -> 'rows') r;
select is((select count(*)::int from xg where r ->> 'code' = 'PKT1002'), 1, 'Giáo viên được bật Xuất: file có phiếu mình chấm');
select is((select coalesce(r ->> 'parent_phone', '') || coalesce(r ->> 'parent_name', '') from xg where r ->> 'code' = 'PKT1002'), '',
          'Chặn: file xuất của giáo viên chấm không có tên, SĐT phụ huynh');

-- ===== TS 34: gợi ý Khối từ năm sinh, dùng luật mig 950 =====
select pg_temp.claims(pg_temp.uid('sales1'));
select is(app.test_grade_suggestion(2013, pg_temp.cs('CS1')), (select code from g),
          'Gợi ý Khối khớp luật khối mig 950 (app.student_grade)');
select is(app.test_grade_suggestion(null, pg_temp.cs('CS1')), null, 'Không có năm sinh thì không gợi ý');
select is(app.test_grade_suggestion(1900, pg_temp.cs('CS1')), null, 'Năm sinh ra khối ngoài 1..12 thì không gợi ý');

select * from finish();
rollback;
