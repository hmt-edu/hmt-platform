-- Mig 774 (B-30-90 PR4, Chat 19:00): khoá «để trống» của Phiếu Test (grader_empty, room_empty, creator_empty, exam_empty,
-- suggested_level_empty, suggested_framework_empty, cancel_reason_empty, opp_substage_empty) để mở nhóm «Chưa có» đúng.
-- Kiểm: mỗi khoá có ca khớp và ca loại; false thì như không lọc; phạm vi quyền không đổi; và SỐ ĐẾM NHÓM = SỐ DÒNG MỞ RA cho MỌI
-- trường nhóm, MỌI nhóm (cả «Chưa có»), một cấp và hai cấp (Chat 19:00 (3)); bộ lọc mở nhóm chép đúng cách giao diện gửi.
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
       join app.parent p on p.id = o.parent_id where p.phone = '0907740003' $$;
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@loc774.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, student_code, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@loc774.hoamatoan.invalid', (select id from app.branch where code = v.cs),
       case when u.key = 'hs' then 'HS999774' end, false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('sales1', 'CS1'), ('sales1b', 'CS1'), ('sales5', 'CS5'), ('hs', 'CS5'))
       as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('sales1', 'SALES'), ('sales1b', 'SALES'),
  ('sales5', 'SALES'), ('hs', 'STUDENT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ================= Dựng dữ liệu =================
-- A (CS1): Nháp, có phòng TK773. B (CS1): Đang test, khối thứ hai, cơ sở tạo CS5, đề «Đề nâng cao Hè», có trình độ và phân loại
-- đề xuất. C (CS1): Huỷ. D (CS5): Nháp, của sales5.
insert into app.room (branch_id, code, name, capacity) select id, 'TK774', 'Phòng 774', 10 from app.branch where code = 'CS1';
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0907740001', '{"student_name": "Em Trống A", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0907740002', '{"student_name": "Em Trống B", "student_birth_year": 2013}'));
select app.create_lead(pg_temp.lead_data('0907740003', '{"student_name": "Em Trống C", "student_birth_year": 2011}'));
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select app.create_lead(pg_temp.lead_data('0907740004', '{"student_name": "Em Trống D", "student_birth_year": 2012}'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0907740001'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0907740002'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0907740003'));
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0907740004'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.change_opportunity_stage(pg_temp.oid('0907740001'), 'L5');
select app.change_opportunity_stage(pg_temp.oid('0907740002'), 'L5');
select app.change_opportunity_stage(pg_temp.oid('0907740003'), 'L5');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select app.change_opportunity_stage(pg_temp.oid('0907740004'), 'L5');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_student_test(pg_temp.oid('0907740001'), pg_temp.test_data(jsonb_build_object(
  'room_id', (select id from app.room where code = 'TK774'))));
select app.create_student_test(pg_temp.oid('0907740002'), pg_temp.test_data());
select app.create_student_test(pg_temp.oid('0907740003'), pg_temp.test_data());
select app.start_student_test(pg_temp.tid('0907740002'));
select app.cancel_student_test(pg_temp.tid('0907740003'), (select code from app.catalog_item where catalog_code = 'TEST_CANCEL_REASON' and not requires_note order by sort_order limit 1));
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select app.create_student_test(pg_temp.oid('0907740004'), pg_temp.test_data());
select pg_temp.sudo(format($$update app.student_test
   set grade_code = %L, created_branch_id = %L, exam_name = 'Đề nâng cao Hè', suggested_level_code = %L,
       suggested_framework_code = %L
 where id = %L$$, pg_temp.cat('GRADE', 2), pg_temp.bid('CS5'), pg_temp.cat('LEVEL', 1), pg_temp.cat('FRAMEWORK_LEVEL', 1),
  pg_temp.tid('0907740002')));

reset role;
-- Thêm cho 774: A có giáo viên chấm (sales1b, chỉ để có giá trị); C không có tên đề (null); D (CS5) tên đề rỗng.
select pg_temp.sudo(format($$update app.student_test set grader_id = %L where id = %L$$, pg_temp.uid('sales1b'), pg_temp.tid('0907740001')));
select pg_temp.sudo(format($$update app.student_test set exam_name = null where id = %L$$, pg_temp.tid('0907740003')));
select pg_temp.sudo(format($$update app.student_test set exam_name = '' where id = %L$$, pg_temp.tid('0907740004')));

-- Bộ lọc mở một nhóm, chép đúng cách giao diện gửi (testGroupFilter): khoá rỗng của trường để trống được → khoá «để trống».
create function pg_temp.vn(p_key text) returns text language sql immutable as
  $$ select to_char((p_key::date::timestamp at time zone 'Asia/Ho_Chi_Minh') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') $$;
create function pg_temp.gf(p_field text, p_key text) returns jsonb language sql immutable as $$
  select case
    when p_key = '' and p_field in ('grader', 'room', 'creator', 'exam', 'suggested_level', 'suggested_framework', 'cancel_reason', 'opp_substage')
      then jsonb_build_object(p_field || '_empty', true)
    when p_key = '' then '{}'::jsonb
    when p_field in ('status', 'subject', 'mode', 'level', 'grade', 'suggested_level', 'suggested_framework', 'cancel_reason', 'opp_stage', 'opp_substage')
      then jsonb_build_object(p_field, jsonb_build_array(p_key))
    when p_field in ('owner', 'grader', 'room', 'test_branch', 'branch', 'created_branch') then jsonb_build_object(p_field || '_id', p_key)
    when p_field = 'creator' then jsonb_build_object('created_by_id', p_key)
    when p_field = 'exam' then jsonb_build_object('exam_name', p_key)
    when p_field = 'test_day' then jsonb_build_object('from', pg_temp.vn(p_key), 'to', pg_temp.vn((p_key::date + 1)::text))
    when p_field = 'test_week' then jsonb_build_object('from', pg_temp.vn(p_key), 'to', pg_temp.vn((p_key::date + 7)::text))
    when p_field = 'created_day' then jsonb_build_object('created_from', pg_temp.vn(p_key), 'created_to', pg_temp.vn((p_key::date + 1)::text))
  end $$;
grant execute on function pg_temp.vn(text), pg_temp.gf(text, text) to public;
-- Mọi trường nhóm của student_test_group_counts.
create temp table fields (f text primary key);
insert into fields values ('status'), ('subject'), ('mode'), ('level'), ('owner'), ('grader'), ('test_branch'), ('grade'), ('branch'),
  ('created_branch'), ('room'), ('creator'), ('exam'), ('suggested_level'), ('suggested_framework'), ('cancel_reason'), ('opp_stage'),
  ('opp_substage'), ('test_day'), ('test_week'), ('created_day');
grant select on fields to public;
-- Số nhóm (một cấp) có số đếm KHÁC số dòng list_student_tests mở ra với {...p_base, ...bộ lọc nhóm}.
create function pg_temp.mismatch1(p_base jsonb) returns text language sql stable as $$
  select string_agg(x.f || '=' || (g ->> 'k1') || ' đếm ' || (g ->> 'count') || ' mở ' || pg_temp.n(p_base || pg_temp.gf(x.f, g ->> 'k1')), '; ')
    from pg_temp.fields x, jsonb_array_elements(app.student_test_group_counts(p_base, array[x.f]) -> 'groups') g
   where (g ->> 'count')::int <> pg_temp.n(p_base || pg_temp.gf(x.f, g ->> 'k1')) $$;
-- Như trên, hai cấp: mọi cặp trường khác nhau.
create function pg_temp.mismatch2(p_base jsonb) returns text language sql stable as $$
  select string_agg(a.f || '/' || b.f || '=' || (g ->> 'k1') || '/' || (g ->> 'k2'), '; ')
    from pg_temp.fields a, pg_temp.fields b,
         jsonb_array_elements(app.student_test_group_counts(p_base, array[a.f, b.f]) -> 'groups') g
   where a.f <> b.f
     and (g ->> 'count')::int <> pg_temp.n(p_base || pg_temp.gf(a.f, g ->> 'k1') || pg_temp.gf(b.f, g ->> 'k2')) $$;
grant execute on function pg_temp.mismatch1(jsonb), pg_temp.mismatch2(jsonb) to public;
set local role authenticated;

-- ================= Khoá «để trống» (Sales CS1: thấy A, B, C) =================
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.n('{}'), 3, 'Sales CS1 thấy 3 phiếu (như trước)');
select is(pg_temp.n('{"grader_empty": true}'), 2, 'GV chấm để trống: B, C');
select is(pg_temp.n('{"room_empty": true}'), 2, 'Phòng để trống: B, C');
select is(pg_temp.n('{"creator_empty": true}'), 0, 'Người tạo để trống: không có');
select is(pg_temp.n('{"exam_empty": true}'), 1, 'Đề để trống (null): C');
select is(pg_temp.n('{"suggested_level_empty": true}'), 2, 'Trình độ đề xuất để trống: A, C');
select is(pg_temp.n('{"suggested_framework_empty": true}'), 2, 'Phân loại đề xuất để trống: A, C');
select is(pg_temp.n('{"cancel_reason_empty": true}'), 2, 'Lý do huỷ để trống: A, B (C đã huỷ)');
select is(pg_temp.n('{"opp_substage_empty": true}'), pg_temp.g('opp_substage', ''), 'Sub-stage để trống: bằng nhóm «Chưa có» của Sub-stage');
select is(pg_temp.n('{"room_empty": true, "grader_empty": true}'), 2, 'Hai khoá để trống ghép VÀ');
select is(pg_temp.n('{"room_empty": true, "cancel_reason_empty": true}'), 1, 'Phòng trống VÀ chưa huỷ: chỉ B');
select is(pg_temp.n('{"room_empty": false, "grader_empty": false}'), 3, 'Giá trị false: như không lọc');
select is(pg_temp.n(jsonb_build_object('room_empty', true, 'room_id', (select id from app.room where code = 'TK774'))), 0, 'Phòng trống VÀ đúng phòng: rỗng');
select is(pg_temp.col('{"grader_empty": true}', 'TESTING'), 1, 'Kanban nhận khoá để trống');
select is((app.student_test_group_counts('{"room_empty": true}', array['status']) ->> 'total')::int, 2, 'Nhóm theo bộ lọc có khoá để trống');
select is(pg_temp.g('exam', ''), 1, 'Nhóm «Đề test» có nhóm «Chưa có» (C)');

-- ================= Số đếm nhóm = số dòng mở ra (Chat 19:00 (3)) =================
select is(pg_temp.mismatch1('{}'), null, 'Một cấp, không lọc: mọi nhóm của mọi trường khớp');
select is(pg_temp.mismatch1('{"status": ["DRAFT", "TESTING"]}'), null, 'Một cấp, đang lọc trạng thái: khớp');
select is(pg_temp.mismatch2('{}'), null, 'Hai cấp, mọi cặp trường: khớp');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.mismatch1('{}'), null, 'Admin (cả dữ liệu mẫu, nhiều cơ sở), một cấp: khớp');
select is(pg_temp.mismatch1('{"grade": []}'), null, 'Admin, khoá mảng rỗng: khớp');

-- ================= Phạm vi quyền không đổi =================
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(pg_temp.n('{"exam_empty": true}'), 1, 'Sales CS5 đề để trống: chỉ D (chuỗi rỗng)');
select is((select array_agg((r ->> 'id')::uuid) from jsonb_array_elements(app.list_student_tests('{"exam_empty": true}') -> 'rows') r),
          array[pg_temp.tid('0907740004')], 'Sales CS5 đề để trống: dòng trả về là D, không có C của CS1');
select is((select count(*)::int from jsonb_array_elements(app.list_student_tests('{"grader_empty": true, "room_empty": true}') -> 'rows') r
            where r ->> 'branch_code' <> 'CS5'), 0, 'Sales CS5: khoá để trống không mở rộng phạm vi');
select is(pg_temp.mismatch1('{}'), null, 'Sales CS5, một cấp: khớp');
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select app.list_student_tests('{"room_empty": true}')$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh vẫn bị chặn');

-- ================= Xuất =================
select pg_temp.claims(pg_temp.uid('bm1'), 'aal2');
select is((app.export_student_tests('{"room_empty": true}') ->> 'exported')::int, 2, 'Xuất theo khoá để trống');

select * from finish();
rollback;
