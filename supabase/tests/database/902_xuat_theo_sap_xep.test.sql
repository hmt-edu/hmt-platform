-- Mig 902: file xuất Lead, Cơ hội, Phiếu Test xếp dòng theo cách sắp xếp đang chọn trên bảng. Dữ liệu giả.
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
-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('sales1'), ('sales1b'), ('sales5'), ('hs');
grant select on u to authenticated;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@sx902.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, student_code, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@sx902.hoamatoan.invalid', (select id from app.branch where code = v.cs),
       case when u.key = 'hs' then 'HS999902' end, false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('sales1', 'CS1'), ('sales1b', 'CS1'), ('sales5', 'CS5'), ('hs', 'CS5'))
       as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('sales1', 'SALES'), ('sales1b', 'SALES'),
  ('sales5', 'SALES'), ('hs', 'STUDENT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ================= Dựng dữ liệu =================
-- Ba lead CS1, tên phụ huynh và học sinh cố ý không theo thứ tự tạo; ba phiếu test lịch khác nhau.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0907730001', '{"parent_name": "Chị Cúc Thử", "student_name": "Em Cúc", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0907730002', '{"parent_name": "Chị An Thử", "student_name": "Em An", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0907730003', '{"parent_name": "Chị Bưởi Thử", "student_name": "Em Bưởi", "student_birth_year": 2012}'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0907730001'));
select app.create_opportunity(pg_temp.lid('0907730002'));
select app.create_opportunity(pg_temp.lid('0907730003'));
select app.change_opportunity_stage(pg_temp.oid('0907730001'), 'L5');
select app.change_opportunity_stage(pg_temp.oid('0907730002'), 'L5');
select app.change_opportunity_stage(pg_temp.oid('0907730003'), 'L5');
select app.create_student_test(pg_temp.oid('0907730001'), pg_temp.test_data(jsonb_build_object('scheduled_at', now() + interval '4 days')));
select app.create_student_test(pg_temp.oid('0907730002'), pg_temp.test_data(jsonb_build_object('scheduled_at', now() + interval '2 days')));
select app.create_student_test(pg_temp.oid('0907730003'), pg_temp.test_data(jsonb_build_object('scheduled_at', now() + interval '3 days')));

-- Mã các dòng theo đúng thứ tự hàm trả về.
create function pg_temp.codes(p jsonb) returns text language sql immutable as
  $$ select string_agg(r ->> 'code', ',' order by n) from jsonb_array_elements(p -> 'rows') with ordinality x (r, n) $$;
grant execute on function pg_temp.codes(jsonb) to public;

select pg_temp.claims(pg_temp.uid('bm1'), 'aal2');
-- ================= Xuất cùng thứ tự với danh sách =================
select is(pg_temp.codes(app.export_leads('{}', s)), pg_temp.codes(app.list_leads('{}', s)), 'Xuất Lead xếp như bảng: ' || s)
  from unnest(array['created_desc', 'created_asc', 'name_asc', 'next_appointment_asc']) s;
select is(pg_temp.codes(app.export_opportunities('{}', s)), pg_temp.codes(app.list_opportunities('{}', s)), 'Xuất Cơ hội xếp như bảng: ' || s)
  from unnest(array['created_desc', 'created_asc', 'name_asc', 'next_appointment_asc']) s;
select is(pg_temp.codes(app.export_student_tests('{}', s)), pg_temp.codes(app.list_student_tests('{}', s)), 'Xuất Phiếu Test xếp như bảng: ' || s)
  from unnest(array['time_asc', 'time_desc', 'created_desc']) s;

select is((select string_agg(r ->> 'parent_name', ',' order by n)
             from jsonb_array_elements(app.export_leads('{}', 'name_asc') -> 'rows') with ordinality x (r, n)),
          'Chị An Thử,Chị Bưởi Thử,Chị Cúc Thử', 'Xuất Lead theo tên phụ huynh A-Z');
select is((select string_agg(r ->> 'student_name', ',' order by n)
             from jsonb_array_elements(app.export_opportunities('{}', 'name_asc') -> 'rows') with ordinality x (r, n)),
          'Em An,Em Bưởi,Em Cúc', 'Xuất Cơ hội theo tên học sinh A-Z');
select is((select string_agg(r ->> 'student_name', ',' order by n)
             from jsonb_array_elements(app.export_student_tests('{}', 'time_asc') -> 'rows') with ordinality x (r, n)),
          'Em An,Em Bưởi,Em Cúc', 'Xuất Phiếu Test lịch cũ trước như mặc định của bảng');
select is((select string_agg(r ->> 'student_name', ',' order by n)
             from jsonb_array_elements(app.export_student_tests('{}') -> 'rows') with ordinality x (r, n)),
          'Em Cúc,Em Bưởi,Em An', 'Không gửi p_sort: giữ thứ tự cũ (lịch mới nhất trước)');

select * from finish();
rollback;
