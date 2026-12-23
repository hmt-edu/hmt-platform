-- Mig 877: dọn dữ liệu một cơ sở (staging) xoá được cả tệp bài test (stored_file) gắn phiếu test của cơ sở; không đụng tệp của cơ sở khác. Dữ liệu giả.
-- Luật: mig 852, 853 (chỉ staging, xem trước rồi chạy thật), mig 782 (tệp BAI_TEST gắn phiếu test). Tái hiện lỗi: xem trước CS4 hỏng ở stored_file_student_test_id_fkey.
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
create function pg_temp.fid(p_k text) returns uuid language plpgsql security definer as $$ begin return (select id from app.stored_file where storage_key = 'drive-bt-' || p_k); end $$;
create function pg_temp.linked() returns boolean language plpgsql security definer as $$
begin return (select student_code is not null from app.user_account where id = (select id from pg_temp.u where key = 'hs'))
          and (select parent_code is not null from app.user_account where id = (select id from pg_temp.u where key = 'ph')); end $$;
create function pg_temp.retention() returns integer language plpgsql security definer as $$
begin return (select value::integer from app.setting_def where key = 'file_retention_days'); end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sales1'), ('sales5'), ('teacher1'), ('teacher2'), ('teacher5'), ('ta1'), ('ke1'), ('hs'), ('ph');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m877.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m877.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('sales1', 'CS1'), ('sales5', 'CS5'), ('teacher1', 'CS1'), ('teacher2', 'CS1'), ('teacher5', 'CS5'), ('ta1', 'CS1'), ('ke1', 'CS1'),
    ('hs', 'CS1'), ('ph', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales1', 'SALES'), ('sales5', 'SALES'), ('teacher1', 'TEACHER'), ('teacher2', 'TEACHER'), ('teacher5', 'TEACHER'),
  ('ta1', 'TA'), ('ke1', 'ACCOUNTANT'), ('hs', 'STUDENT'), ('ph', 'PARENT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

select pg_temp.sudo($$insert into app.deployment_env (env_code) values ('STAGING') on conflict (singleton) do update set env_code = 'STAGING'$$);

-- ----- Phiếu test + ba tệp BAI_TEST ở cs1 -----
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(jsonb_build_object('parent_name', 'Chị Thử Dọn cs1', 'parent_phone', '0900877001', 'student_name', 'Em Học Toán',
  'student_birth_year', 2014, 'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));
select pg_temp.sudo($$create temp table ids_cs1 as select id from app.lead where parent_phone = '0900877001'$$);
select pg_temp.sudo($$grant select on ids_cs1 to authenticated$$);
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where id = (select id from ids_cs1)$$);
select app.create_opportunity((select id from ids_cs1));
select pg_temp.sudo($$create temp table co_cs1 as select id from app.opportunity where lead_id = (select id from ids_cs1)$$);
select pg_temp.sudo($$grant select on co_cs1 to authenticated$$);
select app.change_opportunity_stage((select id from co_cs1), 'L5');
select app.create_student_test((select id from co_cs1), jsonb_build_object('subject_code', 'TOAN',
  'grade_code', (select code from app.catalog_item where catalog_code = 'GRADE' order by sort_order limit 1),
  'mode_code', 'OFFLINE', 'level_code', 'CO_BAN', 'exam_name', 'Toán cơ bản', 'scheduled_at', now() + interval '3 days',
  'grader_id', pg_temp.uid('teacher1')));
reset role;
select pg_temp.sudo($$create temp table pkt_cs1 as select id, branch_id from app.student_test where opportunity_id = (select id from co_cs1)$$);
select pg_temp.sudo($$insert into app.stored_file (storage_key, thumb_storage_key, sha256, kind, branch_id, student_test_id, owner_user_id, mime_type, size_bytes, delete_after, status)
  select 'drive-877-cs1-1', 'drive-877-cs1-1t', repeat('a', 64), 'BAI_TEST', branch_id, id, pg_temp.uid('sales1'), 'image/webp', 150000, current_date + 60, 'DANG_DUNG' from pkt_cs1$$);
select pg_temp.sudo($$insert into app.stored_file (storage_key, sha256, kind, branch_id, student_test_id, mime_type, size_bytes, delete_after, status)
  select 'drive-877-cs1-2', repeat('b', 64), 'BAI_TEST', branch_id, id, 'image/webp', 150000, current_date + 60, 'CHO_TAI' from pkt_cs1$$);


-- ----- Phiếu test + ba tệp BAI_TEST ở cs5 -----
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select app.create_lead(jsonb_build_object('parent_name', 'Chị Thử Dọn cs5', 'parent_phone', '0900877005', 'student_name', 'Em Học Toán',
  'student_birth_year', 2014, 'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));
select pg_temp.sudo($$create temp table ids_cs5 as select id from app.lead where parent_phone = '0900877005'$$);
select pg_temp.sudo($$grant select on ids_cs5 to authenticated$$);
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where id = (select id from ids_cs5)$$);
select app.create_opportunity((select id from ids_cs5));
select pg_temp.sudo($$create temp table co_cs5 as select id from app.opportunity where lead_id = (select id from ids_cs5)$$);
select pg_temp.sudo($$grant select on co_cs5 to authenticated$$);
select app.change_opportunity_stage((select id from co_cs5), 'L5');
select app.create_student_test((select id from co_cs5), jsonb_build_object('subject_code', 'TOAN',
  'grade_code', (select code from app.catalog_item where catalog_code = 'GRADE' order by sort_order limit 1),
  'mode_code', 'OFFLINE', 'level_code', 'CO_BAN', 'exam_name', 'Toán cơ bản', 'scheduled_at', now() + interval '3 days',
  'grader_id', pg_temp.uid('teacher5')));
reset role;
select pg_temp.sudo($$create temp table pkt_cs5 as select id, branch_id from app.student_test where opportunity_id = (select id from co_cs5)$$);
select pg_temp.sudo($$insert into app.stored_file (storage_key, thumb_storage_key, sha256, kind, branch_id, student_test_id, owner_user_id, mime_type, size_bytes, delete_after, status)
  select 'drive-877-cs5-1', 'drive-877-cs5-1t', repeat('a', 64), 'BAI_TEST', branch_id, id, pg_temp.uid('sales5'), 'image/webp', 150000, current_date + 60, 'DANG_DUNG' from pkt_cs5$$);
select pg_temp.sudo($$insert into app.stored_file (storage_key, sha256, kind, branch_id, student_test_id, mime_type, size_bytes, delete_after, status)
  select 'drive-877-cs5-2', repeat('b', 64), 'BAI_TEST', branch_id, id, 'image/webp', 150000, current_date + 60, 'CHO_TAI' from pkt_cs5$$);


select is((select count(*)::int from app.stored_file where storage_key like 'drive-877-cs5-%'), 2, 'Chuẩn bị: CS5 có 2 tệp gắn phiếu test');
select is((select count(*)::int from app.stored_file where storage_key like 'drive-877-cs1-%'), 2, 'Chuẩn bị: CS1 có 2 tệp gắn phiếu test');
select is((select action from app.purge_scope where table_name = 'app.stored_file'::regclass), 'XOA', 'stored_file nằm trong phạm vi dọn');
-- Xem trước: trước mig 877 bước này hỏng ở khoá ngoại stored_file_student_test_id_fkey.
create temp table pv (j jsonb);
select pg_temp.sudo($$insert into pv select app.purge_branch_preview('CS5', 'test-877')$$);
select is((select j ->> 'delete_check' from pv), 'OK', 'Xem trước: chạy thử xoá đạt, không vướng khoá ngoại stored_file');
select is((select (e ->> 'rows')::int from pv, jsonb_array_elements(pv.j -> 'tables') e where e ->> 'table' = 'app.stored_file'), 2, 'Xem trước đếm tệp stored_file của CS5');
select is((select count(*)::int from app.stored_file where storage_key like 'drive-877-cs5-%'), 2, 'Xem trước không xoá gì');
-- Chạy thật.
select pg_temp.sudo(format($$select app.purge_branch_run('CS5', %L, 'test-877')$$, app.purge_confirm_code('CS5')));
select is((select count(*)::int from app.stored_file where storage_key like 'drive-877-cs5-%'), 0, 'Chạy thật: hết tệp gắn phiếu test của CS5');
select is((select count(*)::int from app.student_test where branch_id = (select id from app.branch where code = 'CS5')), 0, 'Chạy thật: phiếu test CS5 cũng hết (không còn bị khoá ngoại chặn)');
select is((select count(*)::int from app.stored_file where storage_key like 'drive-877-cs1-%'), 2, 'Tệp của cơ sở khác còn nguyên');
select is((select count(*)::int from app.student_test where branch_id = (select id from app.branch where code = 'CS1') and id in (select id from pkt_cs1)), 1, 'Phiếu test của cơ sở khác còn nguyên');
select is((select count(*)::int from pg_trigger where tgrelid = 'app.stored_file'::regclass and tgenabled = 'D'), 0, 'Trigger của stored_file được bật lại sau khi dọn');

select * from finish();
rollback;
