-- Mig 899: Group By Phiếu Test theo Ngày test, Ngày tạo có mức gom Ngày, Tuần, Tháng, Quý, Năm (như Lead, Cơ hội).
-- Kiểm: khoá và nhãn từng mức, mốc giờ Việt Nam, số đếm nhóm = số dòng mở ra, lời gọi hai tham số cũ, mức lạ bị chặn, phạm vi quyền.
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
create function pg_temp.test_data(p_extra jsonb default '{}'::jsonb) returns jsonb language sql stable as $$
  select jsonb_build_object('subject_code', 'TOAN', 'grade_code', pg_temp.cat('GRADE', 1), 'mode_code', 'OFFLINE',
                            'level_code', 'CO_BAN', 'exam_name', 'Toán cơ bản', 'scheduled_at', now() + interval '3 days') || p_extra;
$$;
create function pg_temp.n(p_filters jsonb) returns integer language sql stable as $$
  select (app.list_student_tests(p_filters) ->> 'total')::int $$;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('sales1'), ('sales1b'), ('sales5'), ('hs');
grant select on u to authenticated;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@loc899.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, student_code, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@loc899.hoamatoan.invalid', (select id from app.branch where code = v.cs),
       case when u.key = 'hs' then 'HS999899' end, false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('sales1', 'CS1'), ('sales1b', 'CS1'), ('sales5', 'CS5'), ('hs', 'CS5'))
       as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('sales1', 'SALES'), ('sales1b', 'SALES'),
  ('sales5', 'SALES'), ('hs', 'STUDENT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ================= Dựng dữ liệu =================
-- A (CS1): Nháp, có phòng TK899. B (CS1): Đang test. C (CS1): Huỷ. D (CS5): Nháp, của sales5.
insert into app.room (branch_id, code, name, capacity) select id, 'TK899', 'Phòng 899', 10 from app.branch where code = 'CS1';
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0908990001', '{"student_name": "Em Trống A", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0908990002', '{"student_name": "Em Trống B", "student_birth_year": 2013}'));
select app.create_lead(pg_temp.lead_data('0908990003', '{"student_name": "Em Trống C", "student_birth_year": 2011}'));
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select app.create_lead(pg_temp.lead_data('0908990004', '{"student_name": "Em Trống D", "student_birth_year": 2012}'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0908990001'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0908990002'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0908990003'));
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0908990004'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.change_opportunity_stage(pg_temp.oid('0908990001'), 'L5');
select app.change_opportunity_stage(pg_temp.oid('0908990002'), 'L5');
select app.change_opportunity_stage(pg_temp.oid('0908990003'), 'L5');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select app.change_opportunity_stage(pg_temp.oid('0908990004'), 'L5');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_student_test(pg_temp.oid('0908990001'), pg_temp.test_data(jsonb_build_object(
  'room_id', (select id from app.room where code = 'TK899'))));
select app.create_student_test(pg_temp.oid('0908990002'), pg_temp.test_data());
select app.create_student_test(pg_temp.oid('0908990003'), pg_temp.test_data());
select app.start_student_test(pg_temp.tid('0908990002'));
select app.cancel_student_test(pg_temp.tid('0908990003'), (select code from app.catalog_item where catalog_code = 'TEST_CANCEL_REASON' and not requires_note order by sort_order limit 1));
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select app.create_student_test(pg_temp.oid('0908990004'), pg_temp.test_data());

reset role;
-- Ngày giờ test đặt sát ranh tháng, quý, năm theo giờ Việt Nam (UTC thì rơi sang kỳ trước). A: 31/03/2031 23:30; B: 01/04/2031 00:30;
-- C: 01/01/2032 00:15; D (CS5): 01/04/2031 00:30.
set local session_replication_role = 'replica';
update app.student_test set scheduled_at = '2031-03-31 23:30+07' where id = pg_temp.tid('0908990001');
update app.student_test set scheduled_at = '2031-04-01 00:30+07' where id in (pg_temp.tid('0908990002'), pg_temp.tid('0908990004'));
update app.student_test set scheduled_at = '2032-01-01 00:15+07' where id = pg_temp.tid('0908990003');
set local session_replication_role = 'origin';

-- «khoá=nhãn=số» của mọi nhóm khi nhóm Ngày test theo một mức.
create function pg_temp.gom(p_field text, p_level text) returns text language sql stable as $$
  select string_agg((g ->> 'k1') || '=' || (g ->> 'l1') || '=' || (g ->> 'count'), '; ' order by g ->> 'k1')
    from jsonb_array_elements(app.student_test_group_counts('{}', array[p_field], jsonb_build_object(p_field, p_level)) -> 'groups') g $$;
grant execute on function pg_temp.gom(text, text) to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');

-- ================= Từng mức gom của Ngày test (Sales CS1: thấy A, B, C) =================
select is(pg_temp.gom('test_at', 'ngay'), '2031-03-31=31/03/2031=1; 2031-04-01=01/04/2031=1; 2032-01-01=01/01/2032=1', 'Mức ngày: theo ngày Việt Nam');
select is(pg_temp.gom('test_at', 'tuan'), '2031-03-31=Tuần từ 31/03/2031=2; 2031-12-29=Tuần từ 29/12/2031=1', 'Mức tuần: khoá là thứ Hai');
select is(pg_temp.gom('test_at', 'thang'), '2031-03=Tháng 03/2031=1; 2031-04=Tháng 04/2031=1; 2032-01=Tháng 01/2032=1', 'Mức tháng');
select is(pg_temp.gom('test_at', 'quy'), '2031-Q1=Quý 1/2031=1; 2031-Q2=Quý 2/2031=1; 2032-Q1=Quý 1/2032=1', 'Mức quý');
select is(pg_temp.gom('test_at', 'nam'), '2031=Năm 2031=2; 2032=Năm 2032=1', 'Mức năm');
select is(pg_temp.gom('created_at', 'nam'),
  to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYYY') || '=Năm ' || to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYYY') || '=3', 'Ngày tạo, mức năm');
select is((select count(*)::int from jsonb_array_elements(app.student_test_group_counts('{}', array['test_at']) -> 'groups') g where g ->> 'k1' ~ '^[0-9]{4}-[0-9]{2}$'),
  3, 'Thiếu mức: gom theo tháng');

-- ================= Số đếm nhóm = số dòng mở ra (khoảng thời gian giao diện gửi) =================
select is(pg_temp.n('{"from": "2031-03-31T17:00:00Z", "to": "2031-06-30T17:00:00Z"}'), 1, 'Mở nhóm Quý 2/2031: một phiếu, bằng số đếm');
select is(pg_temp.n('{"from": "2030-12-31T17:00:00Z", "to": "2031-12-31T17:00:00Z"}'), 2, 'Mở nhóm Năm 2031: hai phiếu, bằng số đếm');

-- ================= Nhiều cấp, trường cũ, lời gọi cũ =================
select is((app.student_test_group_counts('{}', array['status', 'test_at', 'created_at'], '{"test_at": "quy", "created_at": "nam"}') ->> 'total')::int,
  3, 'Ba cấp, hai trường ngày khác mức: tổng đủ');
select is((app.student_test_group_counts('{}', array['test_day']) ->> 'total')::int, 3, 'Lời gọi hai tham số với trường cũ vẫn chạy');
select is((app.student_test_group_counts('{"from": "2031-12-31T17:00:00Z"}', array['test_at'], '{"test_at": "nam"}') ->> 'total')::int, 1, 'Áp bộ lọc đang chọn');

-- ================= Trường hợp bị chặn =================
select is(pg_temp.err($$select app.student_test_group_counts('{}', array['test_at'], '{"test_at": "nua_nam"}')$$), 'HMT_NHOM_SAI', 'Mức gom lạ: bị chặn');
select is(pg_temp.err($$select app.student_test_group_counts('{}', array['parent_phone'], '{}')$$), 'HMT_GROUP_BY_TRUONG_CAM', 'Nhóm theo SĐT: vẫn cấm');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(pg_temp.gom('test_at', 'quy'), '2031-Q2=Quý 2/2031=1', 'Sales CS5 chỉ đếm phiếu của CS5');
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select app.student_test_group_counts('{}', array['test_at'], '{}')$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh không đếm nhóm được');
reset role;
select ok(not has_function_privilege('anon', 'app.student_test_group_counts(jsonb, text[], jsonb)', 'execute'), 'Chưa đăng nhập: không gọi được');
select is((select count(*)::int from pg_proc where proname = 'student_test_group_counts' and pronamespace = 'app'::regnamespace), 1, 'Chỉ còn một bản của hàm');

select * from finish();
rollback;
