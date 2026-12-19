-- Mig 894 (việc 7.3): hộp Giao chọn thêm Stage, Sub-stage, một bản ghi và hàng loạt (app.assign_with_stage).
-- Luật chuyển giai đoạn là của hàm gốc (R-CRM-02, 03, 13, 14, 16, 41); ở đây kiểm: đi qua ĐÚNG luật đó, một bản ghi thì báo lỗi,
-- hàng loạt thì bỏ qua cả bản ghi (không giao, không đổi) và trả lý do; quyền giữ như app.assign_owner.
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
create function pg_temp.lead(p_phone text) returns text[] language sql stable security definer as $$
  select array[stage_code, substage_code, (owner_id = (select id from pg_temp.u where key = 'sales1b'))::text]
    from app.lead where parent_phone = p_phone $$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@giao.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@giao.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('sales1', 'CS1'), ('sales1b', 'CS1'), ('sales5', 'CS5'), ('teacher1', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('sales1', 'SALES'), ('sales1b', 'SALES'), ('sales5', 'SALES'), ('teacher1', 'TEACHER'))
  as v (key, role) on v.key = u.key;

-- ---------- Dữ liệu: lead CS1, cơ hội từ các lead đó ----------
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0900089401', '{"student_name": "Em Một", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900089402', '{"student_name": "Em Hai", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900089403', '{"student_name": null, "student_birth_year": null}'));
select app.create_lead(pg_temp.lead_data('0900089404', '{"student_name": "Em Bốn", "student_birth_year": 2013}'));
select app.create_lead(pg_temp.lead_data('0900089405', '{"student_name": "Em Năm", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900089411', '{"student_name": "Em Lead Một", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900089412', '{"student_name": "Em Lead Hai", "student_birth_year": 2012}'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where parent_phone in ('0900089401', '0900089402', '0900089403', '0900089404', '0900089405')$$);
select app.create_opportunity(pg_temp.lid('0900089401'));
select app.create_opportunity(pg_temp.lid('0900089402'));
select app.create_opportunity(pg_temp.lid('0900089403'));
select app.create_opportunity(pg_temp.lid('0900089404'));
select app.create_opportunity(pg_temp.lid('0900089405'));
-- Cơ hội 05 lên L7 đúng đường (bỏ qua test có lý do) để thử bước xác nhận L8.
select app.change_opportunity_stage(pg_temp.oid('0900089405'), 'L7', null, 'BQ1');
select is((select count(*)::int from unnest(array[pg_temp.oid('0900089401'), pg_temp.oid('0900089402'), pg_temp.oid('0900089403'), pg_temp.oid('0900089404')]) x where x is not null),
          4, 'Dựng đủ bốn cơ hội thử ở L1');

-- ================= Không chọn Stage: giao như cũ =================
select is(app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089404')], pg_temp.uid('sales1b')),
          '{"assigned": 1, "skipped": []}'::jsonb, 'Không chọn Stage: chỉ giao người phụ trách, như app.assign_owner');
select is(pg_temp.opp('0900089404'), array['L1', null, 'true'], 'Không chọn Stage: giai đoạn giữ nguyên, đã đổi người phụ trách');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089404')], pg_temp.uid('sales1b'), null, 'L4A')$$),
          'HMT_THIEU_THONG_TIN', 'Chặn: chọn Sub-stage mà không chọn Stage');

-- ================= Một bản ghi: đi qua đúng luật chuyển giai đoạn, lỗi thì báo thẳng =================
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089401')], pg_temp.uid('sales1b'), 'L4')$$),
          null, 'Một cơ hội: giao kèm chuyển L1 → L4 được');
select is((pg_temp.opp('0900089401'))[1:1] || (pg_temp.opp('0900089401'))[3:3], array['L4', 'true'], 'Một cơ hội: đã ở L4 và đã giao');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089401')], pg_temp.uid('sales1'), 'L2')$$),
          'HMT_CO_HOI_KHONG_LUI', 'R-CRM-02: giao kèm Stage lùi L4 → L2 bị chặn (một bản ghi báo lỗi)');
select is((pg_temp.opp('0900089401'))[1:1] || (pg_temp.opp('0900089401'))[3:3], array['L4', 'true'],
          'Bị chặn thì không giao: người phụ trách giữ nguyên');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089401')], pg_temp.uid('sales1b'), 'L4')$$),
          null, 'Đã ở đúng Stage đích: vẫn giao được, không báo «không thay đổi»');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089402')], pg_temp.uid('sales1b'), 'L6')$$),
          'HMT_L6_HE_THONG', 'R-CRM-13: giao kèm L6 bị chặn, L6 chỉ hệ thống chuyển');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089403')], pg_temp.uid('sales1b'), 'L5')$$),
          'HMT_THIEU_HOC_SINH', 'R-CRM-03: giao kèm L5 khi thiếu tên, năm sinh học sinh bị chặn');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089402')], pg_temp.uid('sales1b'), 'L8')$$),
          'HMT_THIEU_LY_DO', 'R-CRM-14: giao kèm L8 khi chưa có phiếu hoàn thành và chưa có lý do bỏ qua test bị chặn');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089405')], pg_temp.uid('sales1b'), 'L8')$$),
          'HMT_L8_CAN_XAC_NHAN', 'R-CRM-16: giao kèm L8 chưa xác nhận không hoàn tác bị chặn');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089405')], pg_temp.uid('sales1b'), 'L8', null, true)$$),
          null, 'R-CRM-16: giao kèm L8 có xác nhận: được');
select is((pg_temp.opp('0900089405'))[1:1] || (pg_temp.opp('0900089405'))[3:3], array['L8', 'true'], 'Cơ hội đã sang L8 và đã giao');
select is(pg_temp.opp('0900089402'), array['L1', null, 'false'], 'Các lần bị chặn: cơ hội giữ L1, chưa giao');

-- ================= Hàng loạt: bỏ qua bản ghi không qua luật, trả mã và lý do =================
select pg_temp.sudo($$create temp table kq as select app.assign_with_stage('OPPORTUNITY',
  array[pg_temp.oid('0900089401'), pg_temp.oid('0900089402'), pg_temp.oid('0900089403')], pg_temp.uid('sales1b'), 'L5') as r$$);
select pg_temp.sudo($$grant select on kq to authenticated$$);
select is((select (r ->> 'assigned')::int from kq), 2, 'Hàng loạt sang L5: hai cơ hội qua luật được giao (L4 → L5, L1 → L5)');
select is((select jsonb_array_length(r -> 'skipped') from kq), 1, 'Hàng loạt: một cơ hội bị bỏ qua (thiếu học sinh)');
select ok((select bool_and(s ->> 'code' like 'CO%' and length(s ->> 'reason') > 0) from kq, jsonb_array_elements(r -> 'skipped') s),
          'Mỗi bản ghi bỏ qua có mã cơ hội và câu lý do tiếng Việt');
select ok((select bool_or(s ->> 'reason' like '%năm sinh học sinh%') from kq, jsonb_array_elements(r -> 'skipped') s),
          'Lý do bỏ qua nêu đúng luật R-CRM-03 (thiếu năm sinh học sinh)');
select is((pg_temp.opp('0900089402'))[1:1] || (pg_temp.opp('0900089402'))[3:3], array['L5', 'true'], 'Cơ hội qua luật: đã ở L5 và đã giao');
select is(pg_temp.opp('0900089403'), array['L1', null, 'false'], 'Cơ hội bị bỏ qua: không đổi giai đoạn, không giao');
select is(app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089401'), pg_temp.oid('0900089404')], pg_temp.uid('sales1b'), 'L3')
            -> 'assigned', '1'::jsonb, 'Hàng loạt sang L3: cơ hội đang L5 bị bỏ qua (R-CRM-02 chỉ đi tới), cơ hội L1 được giao');
select is((pg_temp.opp('0900089401'))[1:1], array['L5'], 'Cơ hội bị bỏ qua vì lùi: giữ L5');
select is((pg_temp.opp('0900089404'))[1:1], array['L3'], 'Cơ hội qua luật: sang L3');

-- ================= Quyền: giữ như app.assign_owner =================
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089404')], pg_temp.uid('sales5'), 'L4')$$),
          'HMT_KHONG_CO_QUYEN', 'Chặn: Tuyển sinh CS5 giao kèm Stage cơ hội CS1');
select pg_temp.claims(pg_temp.uid('teacher1'), 'aal1');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089404')], pg_temp.uid('sales1b'), 'L4')$$),
          'HMT_KHONG_CO_QUYEN', 'Chặn: Giáo viên không giao việc');
select is(pg_temp.opp('0900089404'), array['L3', null, 'true'], 'Bị chặn quyền: cơ hội không đổi');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[pg_temp.oid('0900089404')], pg_temp.uid('sales5'), 'L4')$$),
          'HMT_NGUOI_PHU_TRACH_SAI', 'Chặn: giao cho người khác cơ sở (kể cả kèm Stage)');
select is(pg_temp.err($$select app.assign_with_stage('KHAC', array[pg_temp.oid('0900089404')], pg_temp.uid('sales1b'), 'L2')$$),
          'HMT_LOAI_BAN_GHI_SAI', 'Chặn: loại bản ghi lạ');
select is(pg_temp.err($$select app.assign_with_stage('OPPORTUNITY', array[]::uuid[], pg_temp.uid('sales1b'), 'L2')$$),
          'HMT_THIEU_THONG_TIN', 'Chặn: không chọn bản ghi');

-- ================= Lead: luật R-CRM-41 (giai đoạn có nhóm con chọn tay phải chọn nhóm con) =================
select is(pg_temp.err($$select app.assign_with_stage('LEAD', array[pg_temp.lid('0900089411')], pg_temp.uid('sales1b'), 'C2')$$),
          'HMT_THIEU_NHOM_CON', 'R-CRM-41: giao lead kèm C2 mà không chọn Sub-stage bị chặn');
select is(pg_temp.err($$select app.assign_with_stage('LEAD', array[pg_temp.lid('0900089411')], pg_temp.uid('sales1b'), 'C4', 'C4D')$$),
          'HMT_C4D_HE_THONG', 'R-CRM-09: giao lead kèm C4D bị chặn (hệ thống gắn)');
select is(app.assign_with_stage('LEAD', array[pg_temp.lid('0900089411'), pg_temp.lid('0900089412')], pg_temp.uid('sales1b'), 'C2', 'C2A'),
          '{"assigned": 2, "skipped": []}'::jsonb, 'Hàng loạt lead kèm C2 · C2A: giao cả hai');
select is(pg_temp.lead('0900089412'), array['C2', 'C2A', 'true'], 'Lead đã ở C2 · C2A và đã giao');

select * from finish();
rollback;
