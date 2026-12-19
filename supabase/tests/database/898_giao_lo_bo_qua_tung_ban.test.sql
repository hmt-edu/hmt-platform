-- Mig 898 (sửa việc 7.3): giao hàng loạt để «Giữ nguyên» Stage bỏ qua TỪNG bản ghi không qua luật (ở đây: cơ hội đã gộp), trả đủ mọi bản ghi
-- bị bỏ qua. Cơ hội đang dừng chăm sóc (mig 895): giao người được, giao kèm đổi giai đoạn thì bỏ qua. Một bản ghi vẫn báo thẳng lỗi. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- Bảng người dùng giả tạo TRƯỚC các hàm pg_temp.* đọc nó (hàm SQL kiểm bảng lúc tạo).
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1'), ('sales1b'), ('sales5'), ('teacher1');
grant select on u to authenticated;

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
  select jsonb_build_object('parent_name', 'Chị Thử Giao', 'parent_phone', p_phone, 'student_name', 'Em Thử',
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra;
$$;
-- Đọc bản ghi bằng quyền chủ DB (không phụ thuộc RLS của vai đang đóng).
create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as $$
  select id from app.lead where parent_phone = p_phone $$;
create function pg_temp.oid(p_phone text) returns uuid language sql stable security definer as $$
  select o.id from app.opportunity o join app.lead l on l.id = o.lead_id where l.parent_phone = p_phone $$;
create function pg_temp.opp(p_phone text) returns text[] language sql stable security definer as $$
  select array[o.stage_code, o.substage_code, (o.owner_id = (select id from pg_temp.u where key = 'sales1b'))::text]
    from app.opportunity o join app.lead l on l.id = o.lead_id where l.parent_phone = p_phone $$;
create function pg_temp.ids(p_from int, p_to int) returns uuid[] language sql stable as $$
  select array_agg(pg_temp.oid('09000898' || lpad(n::text, 2, '0'))) from generate_series(p_from, p_to) n $$;
create function pg_temp.care(p_phone text) returns text language sql stable security definer as $$
  select o.care_status from app.opportunity o join app.lead l on l.id = o.lead_id where l.parent_phone = p_phone $$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@giao898.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@giao898.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('sales1', 'CS1'), ('sales1b', 'CS1'), ('sales5', 'CS5'), ('teacher1', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('sales1', 'SALES'), ('sales1b', 'SALES'), ('sales5', 'SALES'), ('teacher1', 'TEACHER'))
  as v (key, role) on v.key = u.key;

-- ---------- Dữ liệu: mười một cơ hội CS1: 1–5 đang dừng chăm sóc, 6–7 bình thường, 8–11 đã gộp ----------
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('09000898' || lpad(n::text, 2, '0'), jsonb_build_object('student_name', 'Em Số ' || n, 'student_birth_year', 2012)))
  from generate_series(1, 11) n;
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where parent_phone like '09000898%'$$);
select app.create_opportunity(pg_temp.lid('09000898' || lpad(n::text, 2, '0'))) from generate_series(1, 11) n;
select app.stop_opportunity_care(pg_temp.oid('09000898' || lpad(n::text, 2, '0')), 'KHONG_CO_NHU_CAU') from generate_series(1, 5) n;

select pg_temp.sudo($$update app.opportunity set record_status = 'DA_GOP', merged_into_id = pg_temp.oid('0900089806') where id = any (pg_temp.ids(8, 11))$$);

-- ================= Giữ nguyên Stage, hàng loạt =================
select pg_temp.sudo($$create temp table kq as select app.assign_with_stage('OPPORTUNITY', pg_temp.ids(1, 11), pg_temp.uid('sales1b')) as r$$);
select pg_temp.sudo($$grant select on kq to authenticated$$);
select is((select (r ->> 'assigned')::int from kq), 7, 'Giữ nguyên Stage: giao được hai cơ hội thường và năm cơ hội đang dừng chăm sóc');
select is((select jsonb_array_length(r -> 'skipped') from kq), 4, 'Bốn cơ hội đã gộp bị bỏ qua, trả ĐỦ, không từ chối cả lô');
select ok((select bool_and(s ->> 'code' like 'CO%' and s ->> 'reason' like '%đã gộp%') from kq, jsonb_array_elements(r -> 'skipped') s),
          'Mỗi cơ hội bỏ qua có mã và lý do');
select is((select count(distinct s ->> 'code')::int from kq, jsonb_array_elements(r -> 'skipped') s), 4, 'Bốn mã khác nhau');
select is(pg_temp.opp('0900089806'), array['L1', null, 'true'], 'Cơ hội thường: đã giao, giai đoạn giữ nguyên');
select is(pg_temp.opp('0900089801'), array['L1', null, 'true'], 'Cơ hội đang dừng: đã đổi người phụ trách, giai đoạn giữ nguyên');
select is(pg_temp.care('0900089801'), 'lost', 'Giao người không mở lại chăm sóc: cơ hội vẫn đang dừng');
select is(pg_temp.opp('0900089808'), array['L1', null, 'false'], 'Cơ hội đã gộp: không đổi người phụ trách');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', pg_temp.ids(1, 1), pg_temp.uid('sales1'))$$), null,
          'Một cơ hội đang dừng: giao người được');
select is(pg_temp.err($$select pg_temp.sudo('update app.opportunity set supporter_id = pg_temp.uid(''sales1b'') where id = any (pg_temp.ids(1, 1))')$$), null,
          'Cơ hội đang dừng: đổi người hỗ trợ được');

-- ================= Kèm Stage, hàng loạt =================
select pg_temp.sudo($$create temp table kq2 as select app.assign_with_stage('OPPORTUNITY', pg_temp.ids(1, 1) || pg_temp.ids(6, 6), pg_temp.uid('sales1b'), 'L4') as r$$);
select pg_temp.sudo($$grant select on kq2 to authenticated$$);
select is((select r -> 'assigned' from kq2), '1'::jsonb, 'Kèm Stage, lô có cơ hội đang dừng: cơ hội thường vẫn được giao');
select is((select r -> 'skipped' -> 0 ->> 'reason' from kq2), 'Cơ hội đang dừng chăm sóc, không đổi được giai đoạn.', 'Cơ hội đang dừng bị bỏ qua, đúng câu lý do');
select is((pg_temp.opp('0900089806'))[1:1], array['L4'], 'Cơ hội thường: đã sang L4');
select is(pg_temp.opp('0900089801'), array['L1', null, 'false'], 'Cơ hội đang dừng bị bỏ qua cả bản: giữ L1, giữ người phụ trách cũ');
select is(pg_temp.err($$select pg_temp.sudo('update app.opportunity set branch_id = (select id from app.branch where code = ''CS5'') where id = any (pg_temp.ids(1, 1))')$$),
          'HMT_CO_HOI_DUNG_CHAM_SOC', 'Cơ hội đang dừng: vẫn không đổi được cơ sở');

-- ================= Một bản ghi và đầu vào sai: vẫn báo thẳng lỗi =================
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', pg_temp.ids(1, 1), pg_temp.uid('sales1b'), 'L4')$$),
          'HMT_CO_HOI_DUNG_CHAM_SOC', 'Một cơ hội đang dừng, kèm Stage: báo thẳng lỗi, không trả «bỏ qua»');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', pg_temp.ids(6, 7), pg_temp.uid('sales1b'), null, 'L4A')$$),
          'HMT_THIEU_THONG_TIN', 'Chặn: chọn Sub-stage mà không chọn Stage');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[]::uuid[], pg_temp.uid('sales1b'))$$),
          'HMT_THIEU_THONG_TIN', 'Chặn: không chọn bản ghi');
select is(pg_temp.err($$select app.assign_with_stage('KHAC', pg_temp.ids(6, 7), pg_temp.uid('sales1b'))$$),
          'HMT_LOAI_BAN_GHI_SAI', 'Chặn: loại bản ghi lạ');

-- ================= Quyền: không nới =================
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(app.assign_with_stage('OPPORTUNITY', pg_temp.ids(6, 7), pg_temp.uid('sales5')) -> 'assigned', '0'::jsonb,
          'Tuyển sinh CS5 giao lô cơ hội CS1: không cái nào được giao');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', pg_temp.ids(6, 6), pg_temp.uid('sales5'))$$),
          'HMT_KHONG_CO_QUYEN', 'Tuyển sinh CS5 giao một cơ hội CS1: báo không có quyền');
select is((pg_temp.opp('0900089806'))[3:3], array['true'], 'Cơ hội CS1 giữ người phụ trách cũ');

select * from finish();
rollback;
