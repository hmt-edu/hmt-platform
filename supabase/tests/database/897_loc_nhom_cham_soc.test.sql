-- Mig 897: lọc, nhóm, xuất cơ hội theo Chăm sóc (đợt 7 việc 4; anh Trường chốt 08:57 19/12). Dữ liệu giả.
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
  v_lead := (app.create_lead(jsonb_build_object('parent_name', 'Chị Thử 897 ' || p_phone, 'parent_phone', p_phone,
    'student_name', p_student, 'student_birth_year', p_year,
    'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM')) ->> 'id')::uuid;
  perform app.change_lead_stage(v_lead, 'C4', 'C4C');
  return (app.create_opportunity(v_lead) ->> 'id')::uuid;
end $$;
create function pg_temp.o(p_id uuid) returns app.opportunity language sql security definer as $$ select * from app.opportunity where id = p_id $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1'), ('gd');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m897.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m897.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('sales1', 'CS1'), ('gd', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code) select id, case key when 'gd' then 'ADMIN' else 'SALES' end from u;

create temp table k (key text primary key, id uuid);
grant select, insert on k to authenticated;

create function pg_temp.codes(p_filters jsonb) returns text[] language sql as $$
  select coalesce(array_agg(k.key order by k.key), '{}') from jsonb_array_elements(app.list_opportunities(p_filters, 'created_desc', 100, 0) -> 'rows') r
    join k on k.id = (r ->> 'id')::uuid $$;
create function pg_temp.n_board(p_filters jsonb) returns integer language sql as $$
  select sum((c ->> 'total')::int)::int from jsonb_array_elements(app.opportunity_board(p_filters, 50)) c $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
-- a đang chăm sóc; b dừng vì học phí; c tái khai thác từ cơ hội gốc (gốc c0 dừng, c là bản mới).
insert into k values ('a', pg_temp.opp('0900897101', 'Em Loc Mot', 2014)), ('b', pg_temp.opp('0900897102', 'Em Loc Hai', 2014)), ('c0', pg_temp.opp('0900897103', 'Em Loc Ba', 2014));
select app.stop_opportunity_care((select id from k where key = 'b'), 'KHONG_PHU_HOP_HOC_PHI');
insert into k select 'c', (app.renew_opportunities(array[(select id from k where key = 'c0')]) #>> '{created,0,id}')::uuid;

-- ===== Ba lựa chọn Chăm sóc (anh Trường 08:57 19/12) =====
select is(pg_temp.codes('{"q":"09008971","care_status":["active"]}'), array['a', 'c'], 'Danh sách «Đang chăm sóc»: chỉ cơ hội đang chăm sóc');
select is(pg_temp.codes('{"q":"09008971","care_status":["lost"]}'), array['b', 'c0'], 'Danh sách «Dừng chăm sóc»: chỉ cơ hội đã dừng');
select is(pg_temp.codes('{"q":"09008971"}'), array['a', 'b', 'c', 'c0'], 'Danh sách «Tất cả»: đủ cả hai loại');
select is((select r ->> 'care_status' from jsonb_array_elements(app.list_opportunities('{"q":"09008971"}', 'created_desc', 100, 0) -> 'rows') r
            where (r ->> 'id')::uuid = (select id from k where key = 'b')), 'lost', 'Dòng danh sách trả care_status để gắn nhãn cơ hội đã dừng');
select is(pg_temp.n_board('{"q":"09008971","care_status":["active"]}'), 2, 'Kanban «Đang chăm sóc»: đếm đúng');
select is(pg_temp.n_board('{"q":"09008971","care_status":["lost"]}'), 2, 'Kanban «Dừng chăm sóc»: đếm đúng');
select is(pg_temp.n_board('{"q":"09008971"}'), 4, 'Kanban «Tất cả»: đếm đúng');
select is((select count(*)::int from jsonb_array_elements(app.opportunity_board('{"q":"09008971"}', 50)) c, jsonb_array_elements(c -> 'rows') r where r ->> 'care_status' = 'lost'),
          2, 'Thẻ Kanban trả care_status');

-- ===== Lý do dừng, loại cơ hội =====
select is(pg_temp.codes('{"q":"09008971","stop_reason":["KHONG_PHU_HOP_HOC_PHI"]}'), array['b'], 'Lọc theo lý do dừng');
select is(pg_temp.codes('{"q":"09008971","stop_reason_group":["HE_THONG"]}'), array['c0'], 'Lọc theo nhóm lý do: cơ hội gốc của Tái khai thác');
select is(pg_temp.codes('{"q":"09008971","opportunity_kind":["RENEW"]}'), array['c'], 'Lọc loại cơ hội: Tái khai thác');
select is(pg_temp.codes('{"q":"09008971","empty_fields":["stop_reason"]}'), array['a', 'c'], 'Lọc chưa có lý do dừng');

-- ===== Group By =====
select ok(app.opportunity_group_counts('{"q":"09008971"}', array['care_status'])::text like '%Dừng chăm sóc%', 'Group By Chăm sóc khi chọn «Tất cả»: có nhóm «Dừng chăm sóc»');
select ok(app.opportunity_group_counts('{"q":"09008971"}', array['care_status'])::text like '%Đang chăm sóc%', 'Group By Chăm sóc khi chọn «Tất cả»: có nhóm «Đang chăm sóc»');
select ok(app.opportunity_group_counts('{"q":"09008971","care_status":["active"]}', array['care_status'])::text not like '%Dừng chăm sóc%',
          'Group By Chăm sóc khi lọc «Đang chăm sóc»: không có nhóm đã dừng');
select is(pg_temp.err($$select app.opportunity_group_counts('{}', array['opportunity_kind', 'stop_reason_group', 'stop_reason'])$$), null, 'Group By theo loại cơ hội, nhóm lý do, lý do dừng: chạy được');

-- ===== Xuất CSV theo đúng bộ lọc =====
select pg_temp.claims(pg_temp.uid('gd'));
select is((app.export_opportunities('{"q":"09008971","care_status":["lost"]}') ->> 'total')::int, 2, 'Xuất «Dừng chăm sóc»: chỉ cơ hội đã dừng');
select is((app.export_opportunities('{"q":"09008971"}') ->> 'total')::int, 4, 'Xuất «Tất cả»: đủ cả hai loại');
select ok((app.export_opportunities('{"q":"09008971","care_status":["lost"]}') -> 'rows')::text like '%Không phù hợp học phí%', 'File xuất có tên lý do dừng');

-- ===== V4-LOI-01: nhóm lý do chọn tay được thì phải có lý do chọn tay được =====
reset role;
select is((select extra -> 'system' from app.catalog_item where catalog_code = 'OPP_STOP_REASON_GROUP' and code = 'HE_THONG'),
          'true'::jsonb, 'Nhóm lý do «Hệ thống» có cờ hệ thống nên không hiện ở ô chọn tay');
select is((select count(*)::int from app.catalog_item g
            where g.catalog_code = 'OPP_STOP_REASON_GROUP' and g.is_active and coalesce(g.extra ->> 'system', '') <> 'true'
              and not exists (select from app.catalog_item r where r.catalog_code = 'OPP_STOP_REASON' and r.parent_id = g.id
                                and r.is_active and coalesce(r.extra ->> 'system', '') <> 'true')),
          0, 'Mọi nhóm lý do chọn tay được đều có ít nhất một lý do chọn tay được');

select * from finish();
rollback;
