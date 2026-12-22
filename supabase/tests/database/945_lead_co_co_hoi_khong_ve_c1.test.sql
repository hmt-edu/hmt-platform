-- Migration 945 (Q-123, anh OK 22/12): lead đã có cơ hội đang dùng không chuyển về C1 «Data mới». Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@ht945.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@ht945.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'SALES' from u;

create temp table t (k text primary key, id uuid);
grant all on t to public;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
set local role authenticated;
insert into t select 'lead', (app.create_lead(jsonb_build_object('parent_name', 'Phụ huynh giả 945', 'parent_phone', '0909450001',
  'student_name', 'Em Giả', 'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM')) ->> 'id')::uuid;
insert into t select 'lead2', (app.create_lead(jsonb_build_object('parent_name', 'Phụ huynh giả 945 b', 'parent_phone', '0909450002',
  'student_name', 'Em Giả b', 'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM')) ->> 'id')::uuid;

-- ===== Lead chưa có cơ hội: về C1 được như cũ (R-CRM-09) =====
select is(pg_temp.err($$select app.change_lead_stage((select id from t where k = 'lead2'), 'C3', 'C3A')$$), 'KHONG_LOI', 'Nền: lead chưa có cơ hội đổi C1 → C3');
select is(pg_temp.err($$select app.change_lead_stage((select id from t where k = 'lead2'), 'C1')$$), 'KHONG_LOI', 'Đúng: lead chưa có cơ hội về C1 được');

-- ===== Lead đã có cơ hội =====
select is(pg_temp.err($$select app.change_lead_stage((select id from t where k = 'lead'), 'C4', 'C4C')$$), 'KHONG_LOI', 'Nền: lead lên C4C');
select is(pg_temp.err($$select app.create_opportunity((select id from t where k = 'lead'))$$), 'KHONG_LOI', 'Nền: tạo cơ hội từ lead');
select is(pg_temp.err($$select app.change_lead_stage((select id from t where k = 'lead'), 'C1')$$), 'HMT_LEAD_CO_CO_HOI_VE_C1',
          'Chặn: lead đã có cơ hội không kéo về C1');
select is((select stage_code from app.lead where id = (select id from t where k = 'lead')), 'C4', 'Bị chặn thì lead giữ giai đoạn');
select is(pg_temp.err($$select app.change_lead_stage((select id from t where k = 'lead'), 'C3', 'C3A')$$), 'KHONG_LOI',
          'Đúng: lead đã có cơ hội vẫn đổi được sang giai đoạn khác C1');
-- Kanban: thẻ báo có cơ hội để giao diện không cho thả vào cột C1.
select is((select (r ->> 'has_opportunity')::boolean from jsonb_array_elements(app.lead_board('{}'::jsonb)) c, jsonb_array_elements(c -> 'rows') r
            where (r ->> 'id')::uuid = (select id from t where k = 'lead')), true, 'Kanban: thẻ lead có cơ hội có has_opportunity');
select is((select (r ->> 'has_opportunity')::boolean from jsonb_array_elements(app.lead_board('{}'::jsonb)) c, jsonb_array_elements(c -> 'rows') r
            where (r ->> 'id')::uuid = (select id from t where k = 'lead2')), false, 'Kanban: thẻ lead chưa có cơ hội không có cờ');

-- Cơ hội đã gộp vào bản khác (không còn đang dùng) thì không tính.
reset role;
select pg_temp.sudo($$update app.opportunity set record_status = 'DA_GOP' where lead_id = (select id from t where k = 'lead')$$);
set local role authenticated;
select is(pg_temp.err($$select app.change_lead_stage((select id from t where k = 'lead'), 'C1')$$), 'KHONG_LOI',
          'Đúng: không còn cơ hội đang dùng thì lead về C1 được');
reset role;

select * from finish();
rollback;
