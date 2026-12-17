-- Mig 891 (Code A, việc 6.6 / 6.3a, anh chốt Q-13 17/12): bộ lọc dòng của nhóm Group By cho Lead, Cơ hội (danh sách, xuất, bảng Kanban). Dữ liệu giả.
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
create function pg_temp.lead_data(p_phone text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('parent_name', 'Chị Hình Thức', 'parent_phone', p_phone, 'student_name', 'Em Thử', 'student_birth_year', 2012,
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5'), ('hs');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on function pg_temp.uid(text) to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p891.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p891.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' when 'sale5' then 'SALES' else 'STUDENT' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as
  $$ select id from app.lead where parent_phone = p_phone order by code limit 1 $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Dữ liệu giả: lead 1 có trường, nhu cầu, năm sinh 2011; lead 2 không có trường, nhu cầu. Cả hai thành cơ hội.
select app.create_lead(pg_temp.lead_data('0900891001', '{"school": "Trường giả A", "student_birth_year": 2011, "need": "Cần học Toán"}'));
select app.create_lead(pg_temp.lead_data('0900891002'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where parent_phone like '09008910%'$$);
select app.create_opportunity(pg_temp.lid('0900891001'));
select app.create_opportunity(pg_temp.lid('0900891002'));
select pg_temp.sudo(format($$update app.lead set supporter_id = %L where parent_phone = '0900891001'$$, pg_temp.uid('sale5')));
select pg_temp.sudo(format($$update app.opportunity set supporter_id = %L where lead_id = pg_temp.lid('0900891001')$$, pg_temp.uid('sale5')));

-- ================= Từng bộ lọc mới, Lead =================
select is((app.list_leads('{"q": "09008910", "record_status": ["DANG_DUNG"]}'::jsonb) ->> 'total')::int, 2, 'Lead: lọc trạng thái bản ghi Đang dùng');
select is((app.list_leads('{"q": "09008910", "record_status": ["DA_GOP"]}'::jsonb) ->> 'total')::int, 0, 'Lead: lọc trạng thái bản ghi Đã gộp không có dòng');
select is((app.list_leads(format('{"q": "09008910", "supporter_id": "%s"}', pg_temp.uid('sale5'))::jsonb) ->> 'total')::int, 1, 'Lead: lọc người hỗ trợ');
select is((app.list_leads('{"q": "09008910", "school": "Trường giả A"}'::jsonb) ->> 'total')::int, 1, 'Lead: lọc trường học');
select is((app.list_leads('{"q": "09008910", "student_birth_year": 2011}'::jsonb) ->> 'total')::int, 1, 'Lead: lọc năm sinh');
select is((app.list_leads('{"q": "09008910", "need": "Cần học Toán"}'::jsonb) ->> 'total')::int, 1, 'Lead: lọc nhu cầu');

-- ================= Nhóm «Chưa có» (empty_fields): khớp số đếm của lead_group_counts, từng trường =================
select is((select count(*)::int from unnest(array['substage', 'channel', 'study_mode', 'campaign', 'supporter', 'school', 'need', 'student_birth_year']) f
            where (app.list_leads(jsonb_build_object('q', '09008910', 'empty_fields', jsonb_build_array(f))) ->> 'total')::bigint
                  is distinct from coalesce((select (g ->> 'count')::bigint from jsonb_array_elements(app.lead_group_counts('{"q": "09008910"}'::jsonb, array[f]) -> 'groups') g where g ->> 'k1' = ''), 0)), 0,
          'Lead: dòng của nhóm «Chưa có» khớp số đếm máy chủ, cả 8 trường');
select is((app.list_leads('{"q": "09008910", "empty_fields": ["school"]}'::jsonb) ->> 'total')::int, 1, 'Lead: «Chưa có» trường học = lead không có trường');

-- ================= Từng bộ lọc mới, Cơ hội =================
select is((app.list_opportunities('{"q": "09008910", "record_status": ["DANG_DUNG"]}'::jsonb) ->> 'total')::int, 2, 'Cơ hội: lọc trạng thái bản ghi Đang dùng');
select is((app.list_opportunities(format('{"q": "09008910", "supporter_id": "%s"}', pg_temp.uid('sale5'))::jsonb) ->> 'total')::int, 1, 'Cơ hội: lọc người hỗ trợ');
select is((app.list_opportunities('{"q": "09008910", "school": "Trường giả A"}'::jsonb) ->> 'total')::int, 1, 'Cơ hội: lọc trường học');
select is((app.list_opportunities('{"q": "09008910", "student_birth_year": 2011}'::jsonb) ->> 'total')::int, 1, 'Cơ hội: lọc năm sinh');
select is((app.list_opportunities('{"q": "09008910", "need": "Cần học Toán"}'::jsonb) ->> 'total')::int, 1, 'Cơ hội: lọc nhu cầu');
select is((select count(*)::int from unnest(array['substage', 'channel', 'study_mode', 'campaign', 'supporter', 'school', 'need', 'student_birth_year']) f
            where (app.list_opportunities(jsonb_build_object('q', '09008910', 'empty_fields', jsonb_build_array(f))) ->> 'total')::bigint
                  is distinct from coalesce((select (g ->> 'count')::bigint from jsonb_array_elements(app.opportunity_group_counts('{"q": "09008910"}'::jsonb, array[f]) -> 'groups') g where g ->> 'k1' = ''), 0)), 0,
          'Cơ hội: dòng của nhóm «Chưa có» khớp số đếm máy chủ, cả 8 trường');

-- ================= Xuất và bảng Kanban dùng cùng bộ lọc =================
select is((app.export_leads('{"q": "09008910", "school": "Trường giả A"}'::jsonb) ->> 'total')::int, 1, 'Xuất lead: lọc trường học');
select is((app.export_opportunities(('{"q": "09008910", "supporter_id": "' || pg_temp.uid('sale5') || '"}')::jsonb) ->> 'total')::int, 1, 'Xuất cơ hội: lọc người hỗ trợ');
select is((select sum((c ->> 'total')::int) from jsonb_array_elements(app.lead_board('{"q": "09008910", "empty_fields": ["school"]}'::jsonb)) c)::int, 1, 'Bảng lead: «Chưa có» trường học');
select is((select sum((c ->> 'total')::int) from jsonb_array_elements(app.opportunity_board('{"q": "09008910", "student_birth_year": 2011}'::jsonb)) c)::int, 1, 'Bảng cơ hội: lọc năm sinh');

-- ================= Không lọc theo tên, SĐT phụ huynh, tên học sinh =================
select is((app.list_leads('{"q": "09008910", "parent_name": "Không có ai tên vậy", "parent_phone": "000", "student_name": "Không có"}'::jsonb) ->> 'total')::int, 2, 'Lead: khoá parent_name, parent_phone, student_name không có tác dụng lọc');

-- ================= Phạm vi quyền không bị nới =================
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select app.list_leads('{"school": "Trường giả A"}'::jsonb)$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh không xem danh sách lead dù có bộ lọc mới');
select is(pg_temp.err($$select app.list_opportunities('{"empty_fields": ["school"]}'::jsonb)$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh không xem danh sách cơ hội dù có bộ lọc mới');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
-- Chuyển lead 2 (không có trường) sang cơ sở khác: người cơ sở CS5 không thấy dòng.
select pg_temp.sudo($$update app.lead set branch_id = (select id from app.branch where code <> 'CS5' order by code limit 1) where parent_phone = '0900891002'$$);
select pg_temp.sudo($$update app.opportunity set branch_id = (select id from app.branch where code <> 'CS5' order by code limit 1) where lead_id = pg_temp.lid('0900891002')$$);
select is((app.list_leads('{"q": "09008910", "empty_fields": ["school"]}'::jsonb) ->> 'total')::int, 1, 'Quản trị thấy lead cơ sở khác');
select pg_temp.claims(pg_temp.uid('sale5'), 'aal2');
select is((app.list_leads('{"q": "09008910", "empty_fields": ["school"]}'::jsonb) ->> 'total')::int, 0, 'Sale CS5: không thấy lead cơ sở khác dù lọc «Chưa có» trường học');
select is((app.list_opportunities('{"q": "09008910", "empty_fields": ["school"]}'::jsonb) ->> 'total')::int, 0, 'Sale CS5: không thấy cơ hội cơ sở khác');
select is((app.export_leads('{"q": "09008910", "empty_fields": ["school"]}'::jsonb) ->> 'total')::int, 0, 'Sale CS5: xuất không có lead cơ sở khác');
select is((select coalesce(sum((c ->> 'total')::int), 0) from jsonb_array_elements(app.lead_board('{"q": "09008910", "empty_fields": ["school"]}'::jsonb)) c)::int, 0, 'Sale CS5: bảng lead không có lead cơ sở khác');

select * from finish();
rollback;
