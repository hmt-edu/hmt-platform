-- Mig 1051 (Chat 15:12 23/12/2026; Soi UX 2 khung SOI2_TS08): list_campaigns đếm cơ hội, đã chốt; app.update_campaign sửa tên và ngày.
-- Luật: sửa chỉ Admin hoặc người tạo; tên bắt buộc, không trùng chiến dịch khác; ngày kết thúc không trước ngày bắt đầu. Dữ liệu giả.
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale1'), ('cskh1'), ('acc'), ('gv1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1051.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p1051.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case u.key when 'admin' then 'ADMIN' when 'sale1' then 'SALES' when 'cskh1' then 'CSKH' when 'acc' then 'ACCOUNTANT' else 'TEACHER' end from u;
grant execute on all functions in schema pg_temp to public;

create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as
  $$ select id from app.lead where parent_phone = p_phone $$;
create function pg_temp.camp(p_name text) returns jsonb language sql stable as
  $$ select r from jsonb_array_elements(app.list_campaigns(jsonb_build_object('q', p_name)) -> 'rows') r where r ->> 'name' = p_name $$;
grant execute on all functions in schema pg_temp to public;

-- ---- Dựng: chiến dịch của sale1, 3 lead gắn; 2 cơ hội, 1 đã chốt ----
select pg_temp.claims(pg_temp.uid('sale1'), 'aal1');
set local role authenticated;
create temp table c1 as select (app.create_campaign('Thi thử 1051', date '2026-12-01', date '2026-12-31') ->> 'id')::uuid as id;
grant select on c1 to public;
select app.create_campaign('Tên khác 1051');
select app.create_lead(jsonb_build_object('parent_name', 'Chị Một Giả', 'parent_phone', p, 'student_name', 'Em Giả', 'student_birth_year', 2012,
         'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM',
         'campaign_id', (select id from c1)))
  from unnest(array['0907105101', '0907105102', '0907105103']) p;
reset role;
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where parent_phone like '09071051%'$$);
select pg_temp.claims(pg_temp.uid('sale1'), 'aal1');
set local role authenticated;
select app.create_opportunity(pg_temp.lid('0907105101'));
select app.create_opportunity(pg_temp.lid('0907105102'));
reset role;
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8' where lead_id = (select id from app.lead where parent_phone = '0907105101')$$);
-- Lead 01 có thêm cơ hội Renew (tái khai thác, mig 896) cũng ở L8: Cơ hội không đếm Renew, Đăng ký học đếm lead một lần.
select pg_temp.sudo($$set local session_replication_role = 'replica'$$);
select pg_temp.sudo($$insert into app.opportunity
  select (jsonb_populate_record(null::app.opportunity, to_jsonb(o) || jsonb_build_object(
           'id', gen_random_uuid(), 'code', o.code || '-R', 'opportunity_kind', 'RENEW', 'renewed_from_id', o.id))).*
    from app.opportunity o where o.lead_id = (select id from app.lead where parent_phone = '0907105101')$$);
select pg_temp.sudo($$set local session_replication_role = 'origin'$$);

-- ---- Đếm trên danh sách ----
select pg_temp.claims(pg_temp.uid('sale1'), 'aal1');
set local role authenticated;
select is((pg_temp.camp('Thi thử 1051') ->> 'lead_count')::int, 3, 'Danh sách chiến dịch: Lead gắn đếm 3');
select is((pg_temp.camp('Thi thử 1051') ->> 'opportunity_count')::int, 2, 'Danh sách chiến dịch: Cơ hội đếm cơ hội NEW của lead gắn, không đếm Renew');
select is((pg_temp.camp('Thi thử 1051') ->> 'enrolled_count')::int, 1, 'Danh sách chiến dịch: Đăng ký học đếm số lead có cơ hội L8, lead có cơ hội gốc và Renew cùng L8 đếm một lần');
select is((pg_temp.camp('Tên khác 1051') ->> 'opportunity_count')::int, 0, 'Chiến dịch không có lead: 0 cơ hội');

-- ---- Sửa: người tạo ----
select is(pg_temp.err($$select app.update_campaign((select id from c1), 'Thi thử 1051 sửa', date '2026-12-05', date '2027-01-05')$$), null,
          'Người tạo sửa được tên và ngày');
select is((select name || ' ' || starts_on || ' ' || ends_on from app.campaign where id = (select id from c1)),
          'Thi thử 1051 sửa 2026-12-05 2027-01-05', 'Sửa lưu đúng tên và ngày');
select is(pg_temp.err($$select app.update_campaign((select id from c1), 'Thi thử 1051 sửa')$$), null, 'Sửa bỏ ngày được (ngày tuỳ chọn)');
select is(pg_temp.err($$select app.update_campaign((select id from c1), 'THI THỬ 1051 SỬA')$$), null, 'Đổi hoa thường tên của chính nó không tính là trùng');
-- Luật chặn
select is(pg_temp.err($$select app.update_campaign((select id from c1), '   ')$$), 'HMT_CHIEN_DICH_TEN', 'Sửa: tên trống bị chặn');
select is(pg_temp.err($$select app.update_campaign((select id from c1), 'tên khác 1051')$$), 'HMT_CHIEN_DICH_TRUNG', 'Sửa: trùng tên chiến dịch khác bị chặn');
select is(pg_temp.err($$select app.update_campaign((select id from c1), 'X 1051', date '2026-12-31', date '2026-12-01')$$), 'HMT_CHIEN_DICH_NGAY_SAI',
          'Sửa: ngày kết thúc trước ngày bắt đầu bị chặn');
select is(pg_temp.err($$select app.update_campaign(gen_random_uuid(), 'X 1051')$$), 'HMT_KHONG_TIM_THAY', 'Sửa: chiến dịch không tồn tại');
reset role;

-- ---- Sửa: quyền ----
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.update_campaign((select id from c1), 'CSKH sửa 1051')$$), 'HMT_KHONG_CO_QUYEN', 'Sửa: không phải người tạo, không phải Admin bị chặn');
reset role;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(pg_temp.err($$select app.update_campaign((select id from c1), 'Admin sửa 1051')$$), null, 'Sửa: Admin sửa được chiến dịch của người khác');
reset role;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.update_campaign((select id from c1), 'GV sửa 1051')$$), 'HMT_KHONG_CO_QUYEN', 'Sửa: giáo viên (không vào cổng CRM) bị chặn');
reset role;
select ok(not has_function_privilege('anon', 'app.update_campaign(uuid, text, date, date)', 'execute'), 'anon không gọi được update_campaign');

select * from finish();
rollback;
