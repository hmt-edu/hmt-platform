-- Mig 1039 (Chat 13:33 23/12/2026; Soi UX TS-01 dòng 27): xuất Lead «chỉ dòng đã chọn» (p_filters.ids), giữ kiểm phạm vi từng dòng. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@sx1039.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, student_code, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@sx1039.hoamatoan.invalid', (select id from app.branch where code = v.cs),
       case when u.key = 'hs' then 'HS991039' end, false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('sales1', 'CS1'), ('sales1b', 'CS1'), ('sales5', 'CS5'), ('hs', 'CS5'))
       as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('sales1', 'SALES'), ('sales1b', 'SALES'),
  ('sales5', 'SALES'), ('hs', 'STUDENT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ================= Dựng dữ liệu =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0907103901', '{"parent_name": "Chị Một Thử", "student_name": "Em Một"}'));
select app.create_lead(pg_temp.lead_data('0907103902', '{"parent_name": "Chị Hai Thử", "student_name": "Em Hai"}'));
select app.create_lead(pg_temp.lead_data('0907103903', '{"parent_name": "Chị Ba Thử", "student_name": "Em Ba"}'));
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select app.create_lead(pg_temp.lead_data('0907103905', '{"parent_name": "Chị Năm Thử", "student_name": "Em Năm"}'));

create function pg_temp.phones(p jsonb) returns text language sql stable security definer as
  $$ select string_agg(l.parent_phone, ',' order by l.parent_phone)
       from jsonb_array_elements(p -> 'rows') r join app.lead l on l.code = r ->> 'code'
      where l.parent_phone like '09071039%' $$;  -- chỉ lead của bài này (seed có lead khác)
grant execute on function pg_temp.phones(jsonb) to public;

select pg_temp.claims(pg_temp.uid('bm1'), 'aal2');
-- Luật (đúng): có ids thì chỉ xuất các lead đó.
select is(pg_temp.phones(app.export_leads(jsonb_build_object('ids', jsonb_build_array(pg_temp.lid('0907103901'), pg_temp.lid('0907103903'))))),
          '0907103901,0907103903', 'Chỉ dòng đã chọn: xuất đúng hai lead đã chọn');
select is((app.export_leads(jsonb_build_object('ids', jsonb_build_array(pg_temp.lid('0907103901')))) ->> 'total')::int, 1,
          'Chỉ dòng đã chọn: tổng là số dòng đã chọn');
-- Luật (chặn): id ngoài phạm vi (lead CS5 với Trưởng cơ sở CS1) bị bỏ, không báo lỗi, không lộ có tồn tại.
select is(pg_temp.phones(app.export_leads(jsonb_build_object('ids', jsonb_build_array(pg_temp.lid('0907103901'), pg_temp.lid('0907103905'))))),
          '0907103901', 'id ngoài phạm vi bị bỏ, chỉ xuất lead trong phạm vi');
select is(pg_temp.err($$select app.export_leads(jsonb_build_object('ids', jsonb_build_array(gen_random_uuid())))$$), null,
          'id không tồn tại: không báo lỗi');
select is((app.export_leads(jsonb_build_object('ids', jsonb_build_array(gen_random_uuid()))) ->> 'total')::int, 0, 'id không tồn tại: 0 dòng');
-- Luật: ids là VÀ với bộ lọc khác (lọc Stage không khớp thì 0 dòng).
select is((app.export_leads(jsonb_build_object('ids', jsonb_build_array(pg_temp.lid('0907103901')), 'stage', jsonb_build_array('C4'))) ->> 'total')::int, 0,
          'ids VÀ với bộ lọc đang áp');
-- Không có ids: như cũ, mọi lead trong phạm vi.
select is(pg_temp.phones(app.export_leads('{}')), '0907103901,0907103902,0907103903', 'Không gửi ids: xuất theo bộ lọc như cũ');
-- Chặn: danh sách dài hơn giới hạn mỗi lần xuất thì từ chối, không cắt ngầm.
select is(pg_temp.err($$select app.export_leads(jsonb_build_object('ids',
            (select jsonb_agg(gen_random_uuid()) from generate_series(1, app.get_setting_int('export_max_rows') + 1))))$$),
          'HMT_QUA_NHIEU_DONG', 'Chọn quá giới hạn mỗi lần xuất: báo lỗi');

select * from finish();
rollback;
