-- Mig 900: lọc nâng cao theo Sale phụ trách, Sale hỗ trợ (nhiều người, «Chưa giao») ở Lead và Cơ hội. Dữ liệu giả.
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
create function pg_temp.lead_data(p_phone text) returns jsonb language sql as $$
  select jsonb_build_object('parent_name', 'Chị Lọc Sale', 'parent_phone', p_phone, 'student_name', 'Em Thử', 'student_birth_year', 2012,
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5'), ('sale5b'), ('hs');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p900.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p900.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' when 'hs' then 'STUDENT' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as
  $$ select id from app.lead where parent_phone = p_phone order by code limit 1 $$;

-- Sửa thẳng dữ liệu thử bằng quyền chủ DB (không qua phạm vi của người đang đóng vai).
create function pg_temp.len_c4() returns void language sql security definer as
  $$ update app.lead set stage_code = 'C4', substage_code = 'C4C' where parent_phone like '09090009%' $$;
create function pg_temp.giao(p_phone text, p_owner text, p_supporter text) returns void language plpgsql security definer as $$
begin
  update app.lead set owner_id = pg_temp.uid(p_owner), supporter_id = pg_temp.uid(p_supporter) where parent_phone = p_phone;
  update app.opportunity set owner_id = pg_temp.uid(p_owner), supporter_id = pg_temp.uid(p_supporter) where lead_id = pg_temp.lid(p_phone);
end $$;
create function pg_temp.khoa(p_key text) returns void language sql security definer as
  $$ update app.user_account set is_locked = true where id = pg_temp.uid(p_key) $$;
create function pg_temp.sang_co_so_khac(p_phone text) returns void language plpgsql security definer as $$
declare v_branch uuid := (select id from app.branch where code <> 'CS5' order by code limit 1);
begin
  update app.lead set branch_id = v_branch where parent_phone = p_phone;
  update app.opportunity set branch_id = v_branch where lead_id = pg_temp.lid(p_phone);
end $$;

-- Danh sách khoá người (cách nhau dấu phẩy) thành mảng mã.
create function pg_temp.ids(p_keys text) returns jsonb language sql stable as
  $$ select jsonb_agg(pg_temp.uid(k)) from unnest(string_to_array(p_keys, ',')) k $$;
-- Bộ lọc: người phụ trách, người hỗ trợ, gồm «Chưa giao».
create function pg_temp.loc(p_owners text, p_supporters text, p_none boolean) returns jsonb language sql stable as $$
  select jsonb_strip_nulls(jsonb_build_object('q', '09090009', 'owner_ids', pg_temp.ids(p_owners),
                                              'supporter_ids', pg_temp.ids(p_supporters), 'supporter_none', p_none)) $$;
-- Số dòng của cả tám hàm với cùng bộ lọc: danh sách, xuất, bảng, nhóm của Lead rồi của Cơ hội.
create function pg_temp.tam(f jsonb) returns integer[] language plpgsql as $$
begin
  return array[
    (app.list_leads(f) ->> 'total')::int, (app.export_leads(f) ->> 'total')::int,
    (select coalesce(sum((c ->> 'total')::int), 0) from jsonb_array_elements(app.lead_board(f)) c)::int,
    (app.lead_group_counts(f, array['stage']) ->> 'total')::int,
    (app.list_opportunities(f) ->> 'total')::int, (app.export_opportunities(f) ->> 'total')::int,
    (select coalesce(sum((c ->> 'total')::int), 0) from jsonb_array_elements(app.opportunity_board(f)) c)::int,
    (app.opportunity_group_counts(f, array['stage']) ->> 'total')::int];
end $$;
create function pg_temp.deu(p_n integer) returns integer[] language sql immutable as $$ select array_fill(p_n, array[8]) $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Dựng dữ liệu: ba lead, ba cơ hội ở CS5 =================
-- 1: phụ trách sale5, hỗ trợ sale5b. 2: phụ trách sale5b, chưa có hỗ trợ. 3: phụ trách admin, hỗ trợ sale5.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.create_lead(pg_temp.lead_data('0909000901'));
select app.create_lead(pg_temp.lead_data('0909000902'));
select app.create_lead(pg_temp.lead_data('0909000903'));
select pg_temp.len_c4();
select app.create_opportunity(pg_temp.lid('0909000901'));
select app.create_opportunity(pg_temp.lid('0909000902'));
select app.create_opportunity(pg_temp.lid('0909000903'));
select pg_temp.giao('0909000901', 'sale5', 'sale5b');
select pg_temp.giao('0909000902', 'sale5b', null);
select pg_temp.giao('0909000903', 'admin', 'sale5');

-- ================= Cùng một bộ lọc, tám hàm ra cùng số dòng =================
select is(pg_temp.tam(pg_temp.loc(null, null, false)), pg_temp.deu(3), 'Không lọc theo Sale: đủ ba');
select is(pg_temp.tam(pg_temp.loc('sale5', null, false)), pg_temp.deu(1), 'Một Sale phụ trách');
select is(pg_temp.tam(pg_temp.loc('sale5,sale5b', null, false)), pg_temp.deu(2), 'Hai Sale phụ trách: HOẶC');
select is(pg_temp.tam(pg_temp.loc(null, 'sale5,sale5b', false)), pg_temp.deu(2), 'Hai Sale hỗ trợ: HOẶC, không lấy bản ghi chưa giao');
select is(pg_temp.tam(pg_temp.loc(null, null, true)), pg_temp.deu(1), 'Hỗ trợ «Chưa giao»: chỉ bản ghi trống');
select is(pg_temp.tam(pg_temp.loc(null, 'sale5', true)), pg_temp.deu(2), 'Một Sale hỗ trợ HOẶC «Chưa giao»');
select is(pg_temp.tam(pg_temp.loc('sale5b', null, true)), pg_temp.deu(1), 'Phụ trách VÀ hỗ trợ «Chưa giao»');
select is(pg_temp.tam(pg_temp.loc('sale5', 'sale5', false)), pg_temp.deu(0), 'Phụ trách VÀ hỗ trợ không cùng khớp: rỗng');
select is(pg_temp.tam(pg_temp.loc('sale5,sale5b', null, false) || jsonb_build_object('owner_id', pg_temp.uid('sale5'))), pg_temp.deu(1),
  'Mở nhóm của một Sale khi đang lọc hai Sale: chỉ dòng của người đó');
select is(pg_temp.tam('{"q": "09090009", "owner_ids": [], "supporter_ids": []}'), pg_temp.deu(3), 'Mảng rỗng: như không lọc');

-- ================= Danh sách người để chọn =================
select ok((select is_owner and is_supporter and not is_locked from app.list_record_staff('OPPORTUNITY') where id = pg_temp.uid('sale5')),
  'sale5 vừa phụ trách vừa hỗ trợ cơ hội');
select is((select count(*)::int from app.list_record_staff('LEAD') where id = pg_temp.uid('hs')), 0, 'Người không có bản ghi nào thì không có trong danh sách');
select is((select count(*)::int - count(distinct id)::int from app.list_record_staff('LEAD')), 0, 'Mỗi người một dòng');
select pg_temp.khoa('sale5b');
select ok((select is_locked from app.list_record_staff('LEAD') where id = pg_temp.uid('sale5b')), 'Người đã khoá vẫn có để lọc, kèm cờ đã khoá');

-- ================= Phạm vi quyền =================
-- Bản ghi 2 (của sale5b) sang cơ sở khác: người CS5 không thấy dòng, lọc theo tên cũng không.
select pg_temp.sang_co_so_khac('0909000902');
select pg_temp.claims(pg_temp.uid('sale5'), 'aal2');
select is((app.list_leads(pg_temp.loc('sale5b', null, false)) ->> 'total')::int, 0, 'Sale CS5 lọc theo người khác: không thấy lead cơ sở khác');
select is((app.list_opportunities(pg_temp.loc('sale5b', null, false)) ->> 'total')::int, 0, 'Sale CS5 lọc theo người khác: không thấy cơ hội cơ sở khác');
select ok((select is_supporter and not is_owner from app.list_record_staff('LEAD') where id = pg_temp.uid('sale5b')),
  'Sale CS5: danh sách người chỉ tính bản ghi của cơ sở mình');
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select * from app.list_record_staff('LEAD')$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh không lấy được danh sách nhân sự');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err($$select * from app.list_record_staff('STUDENT_TEST')$$), 'HMT_LOAI_BAN_GHI_SAI', 'Loại bản ghi khác: bị chặn');
reset role;
select ok(not has_function_privilege('anon', 'app.list_record_staff(text)', 'execute'), 'Chưa đăng nhập: không gọi được');

select * from finish();
rollback;
