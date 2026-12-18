-- Mig 896: Tái khai thác (Renew) cơ hội (đợt 7 việc 5; Q-48 sửa 22:28 18/12; Chat duyệt C5, C6, C7 lúc 22:52 18/12). Dữ liệu giả.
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
create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
create function pg_temp.opp(p_phone text, p_student text, p_year integer) returns uuid language plpgsql as $$
declare v_lead uuid;
begin
  v_lead := (app.create_lead(jsonb_build_object('parent_name', 'Chị Thử 896 ' || p_phone, 'parent_phone', p_phone,
    'student_name', p_student, 'student_birth_year', p_year,
    'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM')) ->> 'id')::uuid;
  perform app.change_lead_stage(v_lead, 'C4', 'C4C');
  return (app.create_opportunity(v_lead) ->> 'id')::uuid;
end $$;
create function pg_temp.o(p_id uuid) returns app.opportunity language sql security definer as $$ select * from app.opportunity where id = p_id $$;
create function pg_temp.renewed(p_from uuid) returns app.opportunity language sql security definer as $$
  select * from app.opportunity where renewed_from_id = p_from order by created_at desc limit 1 $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1'), ('sales5');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m896.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m896.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('sales1', 'CS1'), ('sales5', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code) select id, 'SALES' from u;

create temp table k (key text primary key, id uuid);
grant select, insert on k to authenticated;

-- ===== Loại nguồn Renew (Q-48) =====
select is((select array_agg(code || '>' || (extra ->> 'renew_of') order by code) from app.catalog_item
            where catalog_code = 'SOURCE_TYPE' and extra ? 'renew_of'),
          array['RENEW_BAN_GIAM_DOC>BAN_GIAM_DOC', 'RENEW_EVENT>EVENT', 'RENEW_MARKETING>MARKETING', 'RENEW_TELEMARKETING>TELEMARKETING'],
          'Q-48: đủ 4 loại nguồn Renew, mỗi loại nối loại gốc');
select is((select name from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = 'RENEW_MARKETING'), 'Renew Marketing', 'Q-48: tên «Renew Marketing»');
select is((select is_active from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = 'RENEW_BAN_GIAM_DOC'), false,
          'Loại gốc đang Ngừng (Ban Giám Đốc) thì bản Renew cũng Ngừng');

set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
select is(pg_temp.err($$select app.create_lead(jsonb_build_object('parent_name', 'Chị Renew', 'parent_phone', '0900896099',
  'source_type_code', 'RENEW_MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'))$$), 'HMT_NGUON_SAI',
  'Lead không nhận loại nguồn Renew');

-- ===== Tái khai thác cơ hội đang chăm sóc =====
insert into k values ('a', pg_temp.opp('0900896001', 'Em Một', 2014));
select app.create_appointment(null, 'GOI_DIEN', now() + interval '2 days', 'Gọi lại', null, null, (select id from k where key = 'a'));
select is(jsonb_array_length(app.renew_opportunities(array[(select id from k where key = 'a')]) -> 'created'), 1, 'Tái khai thác: tạo được một cơ hội mới');
select is((pg_temp.o((select id from k where key = 'a'))).care_status, 'lost', 'Cơ hội gốc đang chăm sóc tự chuyển Dừng chăm sóc');
select is((pg_temp.o((select id from k where key = 'a'))).stop_reason_code, 'CHUYEN_TAI_KHAI_THAC', 'Lý do dừng của cơ hội gốc là «Chuyển tái khai thác»');
reset role;
select is((select count(*)::int from app.appointment where opportunity_id = (select id from k where key = 'a') and status = 'CHUA_LAM'), 0,
          'Cơ hội gốc: lịch hẹn Chưa làm huỷ kèm');
select is((pg_temp.renewed((select id from k where key = 'a'))).stage_code, 'L1', 'Cơ hội mới ở L1');
select is((pg_temp.renewed((select id from k where key = 'a'))).opportunity_kind, 'RENEW', 'Cơ hội mới là loại Tái khai thác');
select is((pg_temp.renewed((select id from k where key = 'a'))).source_type_code, 'RENEW_MARKETING', 'Q-48: loại nguồn thành Renew Marketing');
select is((pg_temp.renewed((select id from k where key = 'a'))).source_code || '/' || (pg_temp.renewed((select id from k where key = 'a'))).channel_code,
          'FACEBOOK_ADS/FACEBOOK_ADS_LEAD_FORM', 'Q-48: Nguồn và Kênh giữ như cơ hội gốc');
select is((pg_temp.renewed((select id from k where key = 'a'))).campaign_id, null, 'C6: chiến dịch để trống');
select is((pg_temp.renewed((select id from k where key = 'a'))).owner_id, pg_temp.uid('sales1'), 'C6: người phụ trách cũ còn hoạt động thì giữ');
select is((select full_name || '/' || birth_year from app.prospect_student_v where opportunity_id = (pg_temp.renewed((select id from k where key = 'a'))).id),
          'Em Một/2014', 'C6: chép danh sách em của cơ hội gốc');
select is((select count(*)::int from app.appointment where opportunity_id = (pg_temp.renewed((select id from k where key = 'a'))).id), 0,
          'C6: không chép lịch hẹn');

-- ===== Renew của cơ hội Renew: không thêm tiền tố lần hai =====
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
insert into k select 'a2', (pg_temp.renewed((select id from k where key = 'a'))).id;
select is(jsonb_array_length(app.renew_opportunities(array[(select id from k where key = 'a2')]) -> 'created'), 1, 'Tái khai thác cơ hội Renew: được');
reset role;
select is((pg_temp.renewed((select id from k where key = 'a2'))).source_type_code, 'RENEW_MARKETING', 'Renew của Renew giữ nguyên loại nguồn');

-- ===== Hàng loạt: dòng không qua luật thì bỏ qua, dòng khác vẫn tạo =====
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
insert into k values ('b', pg_temp.opp('0900896002', 'Em Hai', 2013));
insert into k values ('c', pg_temp.opp('0900896003', 'Em Ba', 2013));
reset role;
select pg_temp.sudo($$insert into app.sales_order (code, branch_id, opportunity_id, parent_id, priced_on, status_code)
  select 'DH896C', o.branch_id, o.id, o.parent_id, current_date, 'DA_DUYET' from app.opportunity o where o.id = (select id from k where key = 'c')$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
create temp table r as select app.renew_opportunities(array[(select id from k where key = 'b'), (select id from k where key = 'c')]) as j;
select is(jsonb_array_length((select j from r) -> 'created'), 1, 'Hàng loạt: một dòng tạo được');
select is((select j from r) -> 'skipped' -> 0 ->> 'error_code', 'HMT_CO_HOI_CO_DON_DA_DUYET', 'Hàng loạt: dòng có đơn Đã duyệt bị bỏ qua, nêu lý do');
select is((pg_temp.o((select id from k where key = 'c'))).care_status, 'active', 'Dòng bị bỏ qua không đổi gì (vẫn đang chăm sóc)');

-- ===== C7: cùng phụ huynh + học sinh đã có cơ hội đang chăm sóc =====
-- Cơ hội gốc «a» đã dừng; cơ hội Renew «a2» đã dừng; cơ hội Renew mới nhất đang chăm sóc → tái khai thác «a» lần nữa bị bỏ qua.
select is((app.renew_opportunities(array[(select id from k where key = 'a')]) -> 'skipped' -> 0 ->> 'error_code'), 'HMT_TRUNG_CO_HOI_DANG_CHAM_SOC',
          'C7: cùng phụ huynh, cùng em đang có cơ hội chăm sóc thì bỏ qua');

-- ===== Quyền: cơ sở khác bị bỏ qua =====
select pg_temp.claims(pg_temp.uid('sales5'));
select is((app.renew_opportunities(array[(select id from k where key = 'b')]) -> 'skipped' -> 0 ->> 'error_code'), 'HMT_KHONG_CO_QUYEN',
          'Sale cơ sở khác: bỏ qua vì không có quyền');
select is(pg_temp.err($$select app.renew_opportunities(array[]::uuid[])$$), 'HMT_THIEU_THONG_TIN', 'Không chọn cơ hội nào thì bị chặn');

-- ===== C5: report.lead_funnel =====
reset role;
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true)$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8', substage_code = null where id = (pg_temp.renewed((select id from k where key = 'b'))).id$$);
select pg_temp.sudo($$select set_config('hmt.migration', '', true)$$);
-- Lead của sales1 trong bài: a, b, c (mỗi lead một cơ hội gốc; a có 2 cơ hội Renew, b có 1 cơ hội Renew ở L8).
create temp table f as
select sum(opportunities)::int as opps, sum(opportunities_won)::int as won
  from report.lead_funnel where owner_id = pg_temp.uid('sales1');
select is((select opps from f), 3, 'C5: cột cơ hội không đếm cơ hội Renew (3 lead, 3 cơ hội gốc)');
select is((select won from f), 1, 'C5: lead có cơ hội Renew nối tiếp lên L8 tính chốt một lần');

select * from finish();
rollback;
