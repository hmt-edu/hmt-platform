-- Mig 773 (B-30-90 PR2): Phiếu Test (TS-16) lọc và nhóm đủ trường; điều kiện lọc gom vào app.student_test_filtered.
-- Khoá lọc cũ: bài 031 vẫn chạy nguyên (kết quả cũ y hệt). Bài này: mỗi khoá lọc mới có ca khớp và ca loại, mỗi trường nhóm
-- mới, phạm vi quyền không đổi (Sales CS5 không thấy phiếu CS1), file xuất, hàm lọc dùng chung không gọi thẳng được.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
create function pg_temp.lead_data(p_phone text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('parent_name', 'Chị Lọc Thử', 'parent_phone', p_phone, 'student_name', 'Em Lọc',
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra;
$$;
-- Mã phiếu, cơ hội, cơ sở, danh mục tra theo dữ liệu thử (không phụ thuộc số thứ tự mã).
create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as
  $$ select id from app.lead where parent_phone = p_phone $$;
create function pg_temp.oid(p_phone text) returns uuid language sql stable security definer as
  $$ select o.id from app.opportunity o join app.parent p on p.id = o.parent_id where p.phone = p_phone $$;
create function pg_temp.tid(p_phone text) returns uuid language sql stable security definer as
  $$ select t.id from app.student_test t join app.opportunity o on o.id = t.opportunity_id join app.parent p on p.id = o.parent_id
      where p.phone = p_phone $$;
create function pg_temp.bid(p_code text) returns uuid language sql stable security definer as
  $$ select id from app.branch where code = p_code $$;
create function pg_temp.cat(p_catalog text, p_n integer) returns text language sql stable security definer as
  $$ select code from app.catalog_item where catalog_code = p_catalog order by sort_order, code offset p_n - 1 limit 1 $$;
-- Lý do huỷ của phiếu C (đọc bằng quyền chủ DB, không qua phạm vi của người đang đóng vai).
create function pg_temp.cancel_code() returns text language sql stable security definer as
  $$ select t.cancel_reason_code from app.student_test t join app.opportunity o on o.id = t.opportunity_id
       join app.parent p on p.id = o.parent_id where p.phone = '0907730003' $$;
create function pg_temp.test_data(p_extra jsonb default '{}'::jsonb) returns jsonb language sql stable as $$
  select jsonb_build_object('subject_code', 'TOAN', 'grade_code', pg_temp.cat('GRADE', 1), 'mode_code', 'OFFLINE',
                            'level_code', 'CO_BAN', 'exam_name', 'Toán cơ bản', 'scheduled_at', now() + interval '3 days') || p_extra;
$$;
create function pg_temp.n(p_filters jsonb) returns integer language sql stable as $$
  select (app.list_student_tests(p_filters) ->> 'total')::int $$;
create function pg_temp.col(p_filters jsonb, p_status text) returns integer language sql stable as $$
  select (c ->> 'total')::int from jsonb_array_elements(app.student_test_board(p_filters)) c where c ->> 'status_code' = p_status $$;
-- Số phiếu của nhóm k1 khi nhóm theo một trường.
create function pg_temp.g(p_field text, p_key text, p_filters jsonb default '{}'::jsonb) returns integer language sql stable as $$
  select coalesce((select (g ->> 'count')::int
                     from jsonb_array_elements(app.student_test_group_counts(p_filters, array[p_field]) -> 'groups') g
                    where g ->> 'k1' = p_key), 0) $$;
create function pg_temp.gl(p_field text, p_key text) returns text language sql stable as $$
  select g ->> 'l1' from jsonb_array_elements(app.student_test_group_counts('{}', array[p_field]) -> 'groups') g
   where g ->> 'k1' = p_key $$;
create function pg_temp.gt(p_field text) returns integer language sql stable as $$
  select (app.student_test_group_counts('{}', array[p_field]) ->> 'total')::int $$;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('sales1'), ('sales1b'), ('sales5'), ('hs');
grant select on u to authenticated;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@loc773.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, student_code, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@loc773.hoamatoan.invalid', (select id from app.branch where code = v.cs),
       case when u.key = 'hs' then 'HS999773' end, false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('sales1', 'CS1'), ('sales1b', 'CS1'), ('sales5', 'CS5'), ('hs', 'CS5'))
       as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('sales1', 'SALES'), ('sales1b', 'SALES'),
  ('sales5', 'SALES'), ('hs', 'STUDENT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ================= Dựng dữ liệu =================
-- A (CS1): Nháp, có phòng TK773. B (CS1): Đang test, khối thứ hai, cơ sở tạo CS5, đề «Đề nâng cao Hè», có trình độ và phân loại
-- đề xuất. C (CS1): Huỷ. D (CS5): Nháp, của sales5.
insert into app.room (branch_id, code, name, capacity) select id, 'TK773', 'Phòng 773', 10 from app.branch where code = 'CS1';
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0907730001', '{"student_name": "Em Lọc A", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0907730002', '{"student_name": "Em Lọc B", "student_birth_year": 2013}'));
select app.create_lead(pg_temp.lead_data('0907730003', '{"student_name": "Em Lọc C", "student_birth_year": 2011}'));
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select app.create_lead(pg_temp.lead_data('0907730004', '{"student_name": "Em Lọc D", "student_birth_year": 2012}'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0907730001'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0907730002'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0907730003'));
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0907730004'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.change_opportunity_stage(pg_temp.oid('0907730001'), 'L5');
select app.change_opportunity_stage(pg_temp.oid('0907730002'), 'L5');
select app.change_opportunity_stage(pg_temp.oid('0907730003'), 'L5');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select app.change_opportunity_stage(pg_temp.oid('0907730004'), 'L5');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_student_test(pg_temp.oid('0907730001'), pg_temp.test_data(jsonb_build_object(
  'room_id', (select id from app.room where code = 'TK773'))));
select app.create_student_test(pg_temp.oid('0907730002'), pg_temp.test_data());
select app.create_student_test(pg_temp.oid('0907730003'), pg_temp.test_data());
select app.start_student_test(pg_temp.tid('0907730002'));
select app.cancel_student_test(pg_temp.tid('0907730003'), (select code from app.catalog_item where catalog_code = 'TEST_CANCEL_REASON' and not requires_note order by sort_order limit 1));
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select app.create_student_test(pg_temp.oid('0907730004'), pg_temp.test_data());
select pg_temp.sudo(format($$update app.student_test
   set grade_code = %L, created_branch_id = %L, exam_name = 'Đề nâng cao Hè', suggested_level_code = %L,
       suggested_framework_code = %L
 where id = %L$$, pg_temp.cat('GRADE', 2), pg_temp.bid('CS5'), pg_temp.cat('LEVEL', 1), pg_temp.cat('FRAMEWORK_LEVEL', 1),
  pg_temp.tid('0907730002')));

-- ================= Lọc mới (Sales CS1: thấy A, B, C) =================
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.n('{}'), 3, 'Sales CS1 thấy 3 phiếu của cơ sở mình (như trước)');
select is(pg_temp.n(jsonb_build_object('grade', array[pg_temp.cat('GRADE', 2)])), 1, 'Lọc khối: khớp B');
select is(pg_temp.n(jsonb_build_object('grade', array[pg_temp.cat('GRADE', 1)])), 2, 'Lọc khối: A và C');
select is(pg_temp.n(jsonb_build_object('grade', array[pg_temp.cat('GRADE', 1), pg_temp.cat('GRADE', 2)])), 3, 'Lọc khối nhiều giá trị là HOẶC (R-CRM-07)');
select is(pg_temp.n(jsonb_build_object('created_branch_id', pg_temp.bid('CS5'))), 1, 'Lọc cơ sở tạo phiếu CS5: chỉ B');
select is(pg_temp.n(jsonb_build_object('created_branch_id', pg_temp.bid('CS1'))), 2, 'Lọc cơ sở tạo phiếu CS1: A và C');
select is(pg_temp.n(jsonb_build_object('created_by_id', pg_temp.uid('sales1'))), 3, 'Lọc người tạo: sales1 tạo cả 3');
select is(pg_temp.n(jsonb_build_object('created_by_id', pg_temp.uid('sales1b'))), 0, 'Lọc người tạo khác: rỗng');
select is(pg_temp.n('{"exam_name": "Đề nâng cao Hè"}'), 1, 'Lọc đúng tên đề');
select is(pg_temp.n('{"exam_name": "Đề nâng cao"}'), 0, 'Lọc đúng tên đề: không khớp một phần');
select is(pg_temp.n('{"exam_q": "nang cao"}'), 1, 'Tìm trong tên đề không dấu');
select is(pg_temp.n('{"exam_q": "TOÁN"}'), 2, 'Tìm trong tên đề không phân biệt hoa thường');
select is(pg_temp.n(jsonb_build_object('suggested_level', array[pg_temp.cat('LEVEL', 1)])), 1, 'Lọc trình độ đề xuất');
select is(pg_temp.n(jsonb_build_object('suggested_framework', array[pg_temp.cat('FRAMEWORK_LEVEL', 1)])), 1, 'Lọc phân loại đề xuất');
select is(pg_temp.n(jsonb_build_object('cancel_reason', array[pg_temp.cancel_code()])), 1, 'Lọc lý do huỷ: chỉ C');
select is(pg_temp.n('{"cancel_reason": ["KHONG_CO"]}'), 0, 'Lọc lý do huỷ không khớp: rỗng');
select is(pg_temp.n('{"opp_stage": ["L5"]}'), 3, 'Lọc Stage cơ hội L5');
select is(pg_temp.n('{"opp_stage": ["L1"]}'), 0, 'Lọc Stage cơ hội khác: rỗng');
select is(pg_temp.n('{"opp_substage": ["KHONG_CO"]}'), 0, 'Lọc Sub-stage cơ hội không khớp: rỗng');
-- Ngày tạo do hệ thống giữ (không sửa được bằng UPDATE), nên thử mốc quanh lúc tạo trong giao dịch này.
select is(pg_temp.n(jsonb_build_object('created_from', now() - interval '1 day')), 3, 'Ngày tạo từ hôm qua: đủ 3');
select is(pg_temp.n(jsonb_build_object('created_from', now() + interval '1 day')), 0, 'Ngày tạo từ ngày mai: rỗng');
select is(pg_temp.n(jsonb_build_object('created_to', now() + interval '1 day')), 3, 'Ngày tạo đến ngày mai: đủ 3');
select is(pg_temp.n(jsonb_build_object('created_to', now() - interval '1 day')), 0, 'Ngày tạo đến hôm qua (mốc loại trừ): rỗng');
select is(pg_temp.n(jsonb_build_object('status', array['CANCELLED'], 'grade', array[pg_temp.cat('GRADE', 1)])), 1, 'Khoá cũ và khoá mới khác nhóm: VÀ');
select is(pg_temp.n(jsonb_build_object('status', array['CANCELLED'], 'grade', array[pg_temp.cat('GRADE', 2)])), 0, 'Khoá cũ và khoá mới không giao nhau: rỗng');
select is(pg_temp.n('{"subject": ["TOAN"], "mine_roles": ["OWNER"]}'), 3, 'Khoá cũ vẫn chạy qua hàm dùng chung');

-- Dòng danh sách có thêm trường
select is((select r ->> 'created_branch_code' from jsonb_array_elements(app.list_student_tests('{"exam_q": "nang cao"}') -> 'rows') r), 'CS5', 'Dòng có mã cơ sở tạo phiếu');
select is((select r ->> 'branch_code' from jsonb_array_elements(app.list_student_tests('{"exam_q": "nang cao"}') -> 'rows') r), 'CS1', 'Dòng vẫn có cơ sở của cơ hội');
select is((select r ->> 'opportunity_stage_code' from jsonb_array_elements(app.list_student_tests('{"exam_q": "nang cao"}') -> 'rows') r), 'L5', 'Dòng có Stage cơ hội');
select is((select r ->> 'suggested_level_code' from jsonb_array_elements(app.list_student_tests('{"exam_q": "nang cao"}') -> 'rows') r), pg_temp.cat('LEVEL', 1), 'Dòng có mã trình độ đề xuất');
select ok((select bool_and(r ? 'opportunity_substage_code' and r ? 'suggested_framework_code') from jsonb_array_elements(app.list_student_tests('{}') -> 'rows') r), 'Dòng có Sub-stage cơ hội và phân loại đề xuất');

-- Kanban dùng khoá mới, vẫn bỏ khoá status
select is(pg_temp.col(jsonb_build_object('grade', array[pg_temp.cat('GRADE', 2)]), 'TESTING'), 1, 'Kanban lọc khối: cột Đang test có B');
select is(pg_temp.col(jsonb_build_object('grade', array[pg_temp.cat('GRADE', 2)]), 'DRAFT'), 0, 'Kanban lọc khối: cột Nháp không có');
select is(pg_temp.col('{"status": ["DRAFT"]}', 'TESTING'), 1, 'Kanban vẫn bỏ khoá status (tự chia cột)');

-- ================= Nhóm mới =================
select is(pg_temp.g('grade', pg_temp.cat('GRADE', 2)), 1, 'Nhóm khối');
select is(pg_temp.gl('grade', pg_temp.cat('GRADE', 2)), (select name from app.catalog_item where catalog_code = 'GRADE' and code = pg_temp.cat('GRADE', 2)), 'Nhãn nhóm khối là tên khối');
select is(pg_temp.g('branch', pg_temp.bid('CS1')::text), 3, 'Nhóm cơ sở cơ hội');
select is(pg_temp.g('created_branch', pg_temp.bid('CS5')::text), 1, 'Nhóm cơ sở tạo phiếu');
select ok(pg_temp.gl('created_branch', pg_temp.bid('CS5')::text) like 'CS5 %', 'Nhãn nhóm cơ sở: mã và tên cơ sở');
select is(pg_temp.g('room', (select id from app.room where code = 'TK773')::text), 1, 'Nhóm phòng');
select is(pg_temp.gl('room', (select id from app.room where code = 'TK773')::text), 'Phòng 773', 'Nhãn nhóm phòng là tên phòng');
select is(pg_temp.g('room', ''), 2, 'Nhóm phòng: phiếu chưa có phòng vào nhóm rỗng');
select is(pg_temp.gl('room', ''), 'Chưa có', 'Nhóm rỗng có nhãn «Chưa có»');
select is(pg_temp.g('creator', pg_temp.uid('sales1')::text), 3, 'Nhóm người tạo');
select is(pg_temp.gl('creator', pg_temp.uid('sales1')::text), 'Giả sales1', 'Nhãn nhóm người tạo là tên người');
select is(pg_temp.g('exam', 'Đề nâng cao Hè'), 1, 'Nhóm đề test');
select is(pg_temp.g('exam', 'Toán cơ bản'), 2, 'Nhóm đề test: cùng tên đề vào một nhóm');
select is(pg_temp.g('suggested_level', pg_temp.cat('LEVEL', 1)), 1, 'Nhóm trình độ đề xuất');
select is(pg_temp.g('suggested_framework', pg_temp.cat('FRAMEWORK_LEVEL', 1)), 1, 'Nhóm phân loại đề xuất');
select is(pg_temp.g('cancel_reason', pg_temp.cancel_code()), 1, 'Nhóm lý do huỷ');
select is(pg_temp.g('opp_stage', 'L5'), 3, 'Nhóm Stage cơ hội');
select ok(pg_temp.gl('opp_stage', 'L5') like 'L5 %', 'Nhãn nhóm Stage: mã và tên');
select is(pg_temp.gt('opp_substage'), 3, 'Nhóm Sub-stage cơ hội: đủ 3 phiếu');
select is(pg_temp.g('test_day', to_char(((now() + interval '3 days') at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD')), 3, 'Nhóm ngày test (giờ Việt Nam)');
select is(pg_temp.gl('test_day', to_char(((now() + interval '3 days') at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD')),
          to_char(((now() + interval '3 days') at time zone 'Asia/Ho_Chi_Minh')::date, 'DD/MM/YYYY'), 'Nhãn nhóm ngày test dạng ngày/tháng/năm');
select is(pg_temp.g('test_week', to_char(date_trunc('week', (now() + interval '3 days') at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD')), 3, 'Nhóm tuần test (khoá là thứ Hai)');
select ok(pg_temp.gl('test_week', to_char(date_trunc('week', (now() + interval '3 days') at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD')) like 'Tuần %', 'Nhãn nhóm tuần');
select is(pg_temp.g('created_day', to_char((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD')), 3, 'Nhóm ngày tạo (giờ Việt Nam)');
select is((select (g ->> 'count')::int from jsonb_array_elements(app.student_test_group_counts('{}', array['grade', 'status']) -> 'groups') g
            where g ->> 'k1' = pg_temp.cat('GRADE', 2) and g ->> 'k2' = 'TESTING'), 1, 'Nhóm hai cấp với trường mới');
select is(pg_temp.g('grade', pg_temp.cat('GRADE', 1), '{"status": ["CANCELLED"]}'), 1, 'Nhóm theo bộ lọc của danh sách');
select is(pg_temp.err($$select app.student_test_group_counts('{}', array['khong_co'])$$), 'HMT_NHOM_SAI', 'Trường nhóm lạ vẫn bị chặn');
select is(pg_temp.err($$select app.student_test_group_counts('{}', array['grade', 'grade'])$$), 'HMT_NHOM_SAI', 'Hai cấp giống nhau vẫn bị chặn');

-- ================= Phạm vi quyền không đổi =================
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(pg_temp.n(jsonb_build_object('grade', array[pg_temp.cat('GRADE', 1), pg_temp.cat('GRADE', 2)])), 1, 'Sales CS5 lọc khối: chỉ phiếu CS5');
select is(pg_temp.n(jsonb_build_object('created_branch_id', pg_temp.bid('CS5'))), 1, 'Sales CS5 lọc cơ sở tạo CS5: đúng 1 dòng');
-- So ID, không chỉ số đếm (Chat 17:32): dòng trả về là D (CS5 của sales5), không phải B (cơ hội CS1, tạo ở CS5).
select is((select array_agg((r ->> 'id')::uuid) from jsonb_array_elements(app.list_student_tests(jsonb_build_object('created_branch_id', pg_temp.bid('CS5'))) -> 'rows') r),
          array[pg_temp.tid('0907730004')], 'Sales CS5 lọc cơ sở tạo CS5: dòng trả về là phiếu D');
select is((select count(*)::int from jsonb_array_elements(app.list_student_tests(jsonb_build_object('created_branch_id', pg_temp.bid('CS5'))) -> 'rows') r
            where (r ->> 'id')::uuid = pg_temp.tid('0907730002')), 0, 'Sales CS5 không thấy phiếu B của CS1');
select is((select count(*)::int from jsonb_array_elements(app.list_student_tests('{"opp_stage": ["L5"]}') -> 'rows') r where r ->> 'branch_code' <> 'CS5'),
          0, 'Sales CS5: mọi dòng đều thuộc cơ sở CS5 (khoá mới không mở rộng phạm vi)');
select is((select count(*)::int from jsonb_array_elements(app.student_test_board(jsonb_build_object('created_branch_id', pg_temp.bid('CS5')))) c,
                  jsonb_array_elements(c -> 'rows') r where (r ->> 'id')::uuid = pg_temp.tid('0907730002')), 0, 'Kanban Sales CS5 không có phiếu B');
select is(pg_temp.gt('creator'), 1, 'Nhóm trong phạm vi cơ sở');
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select app.list_student_tests('{"grade": ["X"]}')$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh không xem được danh sách');
select is(pg_temp.err($$select app.student_test_group_counts('{}', array['grade'])$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh không đếm nhóm được');

-- Hàm lọc dùng chung là hàm nội bộ: giao diện không gọi thẳng (bỏ qua kiểm quyền) được.
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select count(*) from app.student_test_filtered('{}', 'TOAN_HE_THONG')$$), '42501', 'Không gọi thẳng được hàm lọc dùng chung');

-- ================= Xuất =================
select pg_temp.claims(pg_temp.uid('bm1'), 'aal2');
select is((app.export_student_tests(jsonb_build_object('created_branch_id', pg_temp.bid('CS5'))) ->> 'exported')::int, 1, 'Xuất theo khoá lọc mới');
select is(app.export_student_tests(jsonb_build_object('created_branch_id', pg_temp.bid('CS5'))) -> 'rows' -> 0 ->> 'created_branch', 'CS5', 'Dòng xuất có cơ sở tạo phiếu');
select is(app.export_student_tests('{}') - 'rows', '{"total": 3, "exported": 3, "truncated": false}'::jsonb, 'Xuất: tổng và số dòng như cũ');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((app.export_student_tests('{"opp_stage": ["L5"]}') ->> 'total')::int >= 4, true, 'Admin xuất toàn hệ thống theo khoá mới');

-- ================= Hiệu năng (Ra soát 17:23): dữ liệu giả lớn, đo thời gian, in vào log CI =================
-- Nhân phiếu A thành 20.000 phiếu giả của CS1 (ba trạng thái, giờ test rải 90 ngày, 50 tên đề) rồi đo các hàm với vai Trưởng cơ sở CS1.
reset role;
insert into app.student_test (code, opportunity_id, student_id, prospect_student_id, branch_id, test_branch_id, created_branch_id,
                              subject_code, grade_code, mode_code, level_code, exam_name, scheduled_at, owner_id, created_by, status_code)
select 'PKT773' || lpad(g::text, 6, '0'), a.opportunity_id, a.student_id, a.prospect_student_id, a.branch_id, a.test_branch_id,
       a.created_branch_id, a.subject_code, a.grade_code, a.mode_code, a.level_code, 'Đề giả ' || (g % 50),
       now() + ((g % 90) - 45) * interval '1 day', a.owner_id, a.created_by, (array['DRAFT', 'TESTING', 'COMPLETED'])[1 + g % 3]
  from app.student_test a, generate_series(1, 20000) g -- allow-number: cỡ dữ liệu giả để đo
 where a.id = pg_temp.tid('0907730001');
analyze app.student_test;
create function pg_temp.ms(p_sql text) returns numeric language plpgsql as $$
declare t0 timestamptz := clock_timestamp();
begin
  execute p_sql;
  return round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1); -- allow-number: giây sang mili giây
end $$;
grant execute on function pg_temp.ms(text) to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal2');
select is(pg_temp.n('{}'), 20003, 'Dữ liệu giả lớn: Trưởng cơ sở CS1 thấy 20.003 phiếu');
create temp table tm as
  select 'list trang đầu' as fn, pg_temp.ms($$select app.list_student_tests('{}')$$) as ms
  union all select 'list tìm chữ', pg_temp.ms($$select app.list_student_tests('{"q": "em loc"}')$$)
  union all select 'list lọc khoá mới', pg_temp.ms($$select app.list_student_tests('{"exam_q": "de gia 7", "opp_stage": ["L5"]}')$$)
  union all select 'list trang 50', pg_temp.ms($$select app.list_student_tests('{}', 'time_desc', 50, 2450)$$)
  union all select 'kanban', pg_temp.ms($$select app.student_test_board('{}')$$)
  union all select 'nhóm trạng thái', pg_temp.ms($$select app.student_test_group_counts('{}', array['status'])$$)
  union all select 'nhóm tuần test + đề', pg_temp.ms($$select app.student_test_group_counts('{}', array['test_week', 'exam'])$$)
  union all select 'nhóm Stage cơ hội', pg_temp.ms($$select app.student_test_group_counts('{}', array['opp_stage'])$$);
select diag('Hiệu năng mig 773 (20.003 phiếu CS1, Trưởng cơ sở): ' || string_agg(fn || ' ' || ms || ' ms', ' · ')) from tm;
select ok((select max(ms) from tm) < 3000, 'Mỗi hàm Phiếu Test dưới 3 giây trên 20.003 phiếu'); -- allow-number: ngưỡng đo trên máy CI

select * from finish();
rollback;
