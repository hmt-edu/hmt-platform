-- Mig 851 (Code D, anh chốt 13/12 22:30): «Hình thức học» (Offline/Online) trên lead và cơ hội, lọc và Group By, nạp 05_COHOI (hinh_thuc, L8D). Dữ liệu giả.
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
create function pg_temp.st(p_res jsonb, p_row integer) returns text language sql as
  $$ select r ->> 'status' from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.opp(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', '09008510' || lpad(p_n::text, 2, '0'), 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', '09008510' || lpad(p_n::text, 2, '0'), 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n851',
    'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2') || p_over $$;
create function pg_temp.lead_data(p_phone text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('parent_name', 'Chị Hình Thức', 'parent_phone', p_phone, 'student_name', 'Em Thử', 'student_birth_year', 2012,
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on function pg_temp.uid(text) to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p851.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@p851.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n851' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
create function pg_temp.oid(p_phone text) returns uuid language sql stable security definer as
  $$ select o.id from app.opportunity o join app.parent p on p.id = o.parent_id where p.phone = p_phone $$;
create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as
  $$ select id from app.lead where parent_phone = p_phone order by code limit 1 $$;
create function pg_temp.lmode(p_phone text) returns text language sql stable security definer as
  $$ select study_mode_code from app.lead where id = pg_temp.lid(p_phone) $$;
create function pg_temp.omode(p_phone text) returns text language sql stable security definer as
  $$ select study_mode_code from app.opportunity where id = pg_temp.oid(p_phone) $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Danh mục =================
select is((select array_agg(code order by code) from app.catalog_item where catalog_code = 'STUDY_MODE' and is_active), array['OFF', 'ONL'], 'Hình thức học: Offline, Online (danh mục có sẵn)');

-- ================= Lead =================
select app.create_lead(pg_temp.lead_data('0900851001', '{"study_mode_code": "ONL"}'));
select app.create_lead(pg_temp.lead_data('0900851002'));
select app.create_lead(pg_temp.lead_data('0900851003', '{"study_mode_code": "OFF"}'));
select is(pg_temp.lmode('0900851001'), 'ONL', 'Tạo lead: lưu hình thức Online');
select is(pg_temp.lmode('0900851002'), null, 'Không chọn hình thức: để trống (không mặc định Offline)');
select is(pg_temp.err($$select app.create_lead(pg_temp.lead_data('0900851009', '{"study_mode_code": "XXX"}'))$$), 'HMT_DANH_MUC_KHONG_CO', 'Mã hình thức không có trong danh mục: chặn');
select is(pg_temp.err($$select app.update_lead(pg_temp.lid('0900851002'), '{"study_mode_code": "XXX"}'::jsonb)$$), 'HMT_DANH_MUC_KHONG_CO', 'Sửa lead sang mã sai: chặn');
select is(pg_temp.err($$select app.update_lead(pg_temp.lid('0900851002'), '{"study_mode_code": "OFF"}'::jsonb)$$), null, 'Sửa lead: chọn Offline được');
select is(pg_temp.lmode('0900851002'), 'OFF', 'Lead đã lưu Offline');
select is(pg_temp.err($$select app.update_lead(pg_temp.lid('0900851002'), '{"need": "Học Toán"}'::jsonb)$$), null, 'Sửa lead không nhắc tới hình thức');
select is(pg_temp.lmode('0900851002'), 'OFF', 'Không nhắc tới hình thức thì giữ nguyên');

-- ================= Cơ hội: tạo từ lead chép hình thức =================
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0900851001'));
select app.create_opportunity(pg_temp.lid('0900851003'), '{"study_mode_code": "ONL"}'::jsonb);
select is(pg_temp.omode('0900851001'), 'ONL', 'Cơ hội tạo từ lead chép hình thức của lead');
select is(pg_temp.omode('0900851003'), 'ONL', 'Cơ hội tạo từ lead: p_data ghi đè được');
select is((select study_mode_code from app.lead where id = pg_temp.lid('0900851003')), 'OFF', 'Lead gốc không đổi khi cơ hội ghi đè');
select is(pg_temp.err($$select app.update_opportunity(pg_temp.oid('0900851001'), '{"study_mode_code": "OFF"}'::jsonb)$$), null, 'Sửa cơ hội: đổi sang Offline được');
select is(pg_temp.omode('0900851001'), 'OFF', 'Cơ hội đã lưu Offline');
select is(pg_temp.err($$select app.update_opportunity(pg_temp.oid('0900851001'), '{"study_mode_code": "XXX"}'::jsonb)$$), 'HMT_DANH_MUC_KHONG_CO', 'Sửa cơ hội sang mã sai: chặn');
select app.create_opportunity_direct('{"parent_name": "Chị Trực Tiếp", "parent_phone": "0900851004", "source_type_code": "MARKETING", "source_code": "FACEBOOK_ADS", "channel_code": "FACEBOOK_ADS_LEAD_FORM", "study_mode_code": "ONL"}'::jsonb);
select is(pg_temp.omode('0900851004'), 'ONL', 'Tạo cơ hội trực tiếp: lưu hình thức');

-- ================= Danh sách: lọc, Group By, cột =================
select is((select (app.list_leads('{"study_mode": ["ONL"], "q": "0900851"}'::jsonb) ->> 'total')::int), 1, 'Danh sách lead: lọc Online ra đúng 1');
select is((select r ->> 'study_mode_code' from jsonb_array_elements(app.list_leads('{"study_mode": ["ONL"], "q": "0900851"}'::jsonb) -> 'rows') r limit 1), 'ONL', 'Dòng lead trả cột study_mode_code');
select is((select (app.list_opportunities('{"study_mode": ["OFF"], "q": "09008510"}'::jsonb) ->> 'total')::int), 1, 'Danh sách cơ hội: lọc Offline');
select is((select (app.list_opportunities('{"study_mode": ["ONL"], "q": "09008510"}'::jsonb) ->> 'total')::int), 2, 'Danh sách cơ hội: lọc Online ra 2 (từ lead ghi đè và tạo trực tiếp)');
select is((select string_agg((g ->> 'l1') || ':' || (g ->> 'count'), ',' order by g ->> 'l1')
             from jsonb_array_elements(app.lead_group_counts('{"q": "0900851"}'::jsonb, array['study_mode']) -> 'groups') g), 'Offline:2,Online:1', 'Group By hình thức (lead)');
select is((select string_agg((g ->> 'l1') || ':' || (g ->> 'count'), ',' order by g ->> 'l1')
             from jsonb_array_elements(app.opportunity_group_counts('{"q": "09008510"}'::jsonb, array['study_mode']) -> 'groups') g), 'Offline:1,Online:2', 'Group By hình thức (cơ hội)');
select is(pg_temp.err($$select app.lead_group_counts('{}'::jsonb, array['khong_co'])$$), 'HMT_NHOM_SAI', 'Group By trường lạ vẫn bị chặn');
select is((select (app.lead_board('{"study_mode": ["ONL"], "q": "0900851"}'::jsonb)) is not null), true, 'Bảng Kanban lead nhận lọc hình thức');
select is((select (app.opportunity_board('{"study_mode": ["ONL"], "q": "09008510"}'::jsonb)) is not null), true, 'Bảng Kanban cơ hội nhận lọc hình thức');

-- ================= Nạp 05_COHOI: hinh_thuc =================
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opp_l8_external_order_enabled', id, 'false', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = 'false', is_active = true$$);
create temp table co (j jsonb);
grant all on co to public;
insert into co select app.import_records('CO_HOI', jsonb_build_array(
  pg_temp.opp(1, '{"hinh_thuc": "Online"}'),
  pg_temp.opp(2),
  pg_temp.opp(3, '{"hinh_thuc": "Hình thức lạ"}'),
  pg_temp.opp(4, '{"giai_doan": "L8", "nhom_con": "L8D", "ngay_chot_don_sheet": "2026-12-01"}'),
  pg_temp.opp(5, '{"nhom_con": "L2A", "ngay_chot_don_sheet": "2026-12-01"}'),
  pg_temp.opp(6, '{"giai_doan": "L5", "nhom_con": "L8D", "ngay_chot_don_sheet": "2026-12-01"}')), true, 'co.csv');
select is(pg_temp.st((select j from co), 1), 'HOP_LE', 'Nạp: hinh_thuc Online hợp lệ');
select is((select study_mode_code from app.opportunity where legacy_ref = '0900851001'), 'ONL', 'Nạp: Online lưu study_mode_code');
select is((select study_mode_code from app.opportunity where legacy_ref = '0900851002'), null, 'Nạp: trống hinh_thuc thì để trống (khác ghi danh)');
select is(pg_temp.line((select j from co), 3, 'error_code'), 'HMT_NAP_HINH_THUC_SAI', 'Nạp: hình thức không có trong danh mục: dòng Lỗi');
select is(pg_temp.line((select j from co), 4, 'error_code'), 'HMT_NAP_L8D_TAT', 'Nạp L8D khi cơ sở chưa bật tham số: dòng Lỗi');
select is(pg_temp.line((select j from co), 5, 'error_code'), 'HMT_NAP_NGAY_CHOT_THUA', 'Nạp: có ngày chốt mà không phải L8D: dòng Lỗi');
select is(pg_temp.line((select j from co), 6, 'error_code'), 'HMT_NHOM_CON_SAI', 'Nạp: L8D ở giai đoạn khác L8: dòng Lỗi');

-- ================= Nạp 05_COHOI: L8D khi bật tham số =================
select pg_temp.sudo($$update app.setting_branch set value = 'true' where setting_key = 'opp_l8_external_order_enabled'$$);
create temp table co2 (j jsonb);
grant all on co2 to public;
insert into co2 select app.import_records('CO_HOI', jsonb_build_array(
  pg_temp.opp(4, '{"giai_doan": "L8", "nhom_con": "L8D", "ngay_chot_don_sheet": "2026-12-01"}'),
  pg_temp.opp(7, '{"giai_doan": "L8", "nhom_con": "L8D"}'),
  pg_temp.opp(8, '{"giai_doan": "L8", "nhom_con": "L8D", "ngay_chot_don_sheet": "2999-01-01"}'),
  pg_temp.opp(9, '{"giai_doan": "L8", "nhom_con": "L8D", "ngay_chot_don_sheet": "01/12/2026"}')), true, 'co2.csv');
select is(pg_temp.st((select j from co2), 4), 'HOP_LE', 'Nạp L8D khi cơ sở bật: hợp lệ');
select is((select substage_code || '/' || external_order_closed_on::text from app.opportunity where legacy_ref = '0900851004'), 'L8D/2026-12-01', 'Nạp: nhóm con L8D và ngày chốt lưu đúng');
select is(pg_temp.line((select j from co2), 7, 'error_code'), 'HMT_NAP_THIEU_COT', 'Nạp L8D thiếu ngày chốt: dòng Lỗi');
select is(pg_temp.line((select j from co2), 8, 'error_code'), 'HMT_NAP_NGAY_SAI', 'Nạp L8D ngày chốt ở tương lai: dòng Lỗi');
select is(pg_temp.line((select j from co2), 9, 'error_code'), 'HMT_NAP_NGAY_SAI', 'Nạp L8D ngày chốt sai dạng: dòng Lỗi');
select is((select count(*)::int from app.note n join app.opportunity o on o.id = n.entity_id where o.legacy_ref = '0900851004' and n.body like '%Nhóm con cũ%'), 0,
          'Nạp L8D: không ghi «Nhóm con cũ» vào ghi chú (L8D là nhóm con thật)');

select * from finish();
rollback;
