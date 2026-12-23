-- Migration 920 (15.4, Code E): xuất lead một cơ sở, một tháng cho Sheet «HMT · Lead MKT 2027». Dữ liệu giả, tháng 11/2026 ở CS4.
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
create function pg_temp.cs(p_code text) returns uuid language sql stable as $$ select id from app.branch where code = p_code $$;
-- Mốc giờ Việt Nam.
create function pg_temp.vn(p text) returns timestamptz language sql immutable as $$ select p::timestamp at time zone 'Asia/Ho_Chi_Minh' $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale4');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@c920.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@c920.hoamatoan.invalid', pg_temp.cs('CS4'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Dữ liệu: cơ hội có sẵn của CS4 đặt thành mẫu (rollback cuối bài) để chỉ đếm cơ hội của bài này.
select pg_temp.sudo($$alter table app.opportunity disable trigger user$$);
select pg_temp.sudo($$alter table app.sales_order disable trigger user$$);
select pg_temp.sudo($$alter table app.student_test disable trigger user$$);
select pg_temp.sudo($$alter table app.note disable trigger user$$);
select pg_temp.sudo($$update app.opportunity set is_demo = true where branch_id = pg_temp.cs('CS4')$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id, ward_code)
  values ('PH920', 'Phụ huynh giả 920', '0900920000', pg_temp.cs('CS4'),
          (select code from app.catalog_item where catalog_code = 'WARD' order by sort_order limit 1))$$);
-- A: tạo 01/11 00:30 giờ VN (31/10 UTC) → thuộc tháng 11; B: 30/11 23:30 giờ VN; C: tạo 01/12 (tháng sau, bỏ);
-- D: nạp từ Sheet (bỏ); E: mẫu (bỏ); F: đã gộp vào A (bỏ); G: tái tục (bỏ); H: L8D có ngày chốt đơn Sheet.
select pg_temp.sudo($$insert into app.opportunity (code, parent_id, branch_id, owner_id, source_type_code, source_code, need,
                                                  created_at, imported_at, is_demo, stage_code, substage_code, external_order_closed_on)
  select v.c, (select id from app.parent where code = 'PH920'), pg_temp.cs('CS4'), (select id from pg_temp.u where key = 'sale4'),
         (select code from app.catalog_item where catalog_code = 'SOURCE_TYPE' order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'SOURCE' order by sort_order limit 1),
         'Nhu cầu giả', pg_temp.vn(v.t), case when v.imp then now() end, v.demo, v.st, v.sub,
         case when v.sub = 'L8D' then date '2026-11-20' end
    from (values ('CH920A', '2026-11-01 00:30', false, false, 'L5', 'L5A'), ('CH920B', '2026-11-30 23:30', false, false, 'L1', null),
                 ('CH920C', '2026-12-01 00:10', false, false, 'L1', null), ('CH920D', '2026-11-10 10:00', true, false, 'L1', null),
                 ('CH920E', '2026-11-10 10:00', false, true, 'L1', null), ('CH920F', '2026-11-10 10:00', false, false, 'L1', null),
                 ('CH920G', '2026-11-10 10:00', false, false, 'L1', null), ('CH920H', '2026-11-15 09:00', false, false, 'L8', 'L8D'))
         v (c, t, imp, demo, st, sub)$$);
create function pg_temp.opp(p_code text) returns uuid language sql stable security definer as $$ select id from app.opportunity where code = p_code $$;
grant execute on function pg_temp.opp(text) to public;
select pg_temp.sudo($$update app.opportunity set record_status = 'DA_GOP', merged_into_id = pg_temp.opp('CH920A') where code = 'CH920F'$$);
select pg_temp.sudo($$update app.opportunity set opportunity_kind = 'RENEW', renewed_from_id = pg_temp.opp('CH920A') where code = 'CH920G'$$);
-- A: em đầu (học sinh khối 9), bốn lần ghi nhận liên hệ (lấy ba lần đầu), một lần đã huỷ, một ghi chú thường.
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, school, grade, branch_id)
  values ('HS920', (select id from app.parent where code = 'PH920'), 'Em giả 920', app.student_birth_year_for_grade(9::smallint, pg_temp.cs('CS4')), 'Trường giả', null, pg_temp.cs('CS4'))$$); -- Mig 950: khối 9 tính từ năm sinh
select pg_temp.sudo($$insert into app.prospect_student (branch_id, opportunity_id, student_id)
  values (pg_temp.cs('CS4'), pg_temp.opp('CH920A'), (select id from app.student where code = 'HS920'))$$);
select pg_temp.sudo($$insert into app.note (entity_type, entity_id, body, created_at, is_cancelled, contact_channel_code, contact_result_code)
  values ('OPPORTUNITY', pg_temp.opp('CH920A'), 'Lần 1', pg_temp.vn('2026-11-01 09:00'), false, 'GOI_DIEN', 'KHONG_NGHE_MAY'),
         ('OPPORTUNITY', pg_temp.opp('CH920A'), 'Đã huỷ', pg_temp.vn('2026-11-01 10:00'), true, 'GOI_DIEN', 'NGHE_MAY'),
         ('OPPORTUNITY', pg_temp.opp('CH920A'), 'Lần 2', pg_temp.vn('2026-11-02 09:00'), false, 'ZALO', 'HEN_GOI_LAI'),
         ('OPPORTUNITY', pg_temp.opp('CH920A'), 'Lần 3', pg_temp.vn('2026-11-03 09:00'), false, 'GOI_DIEN', 'NGHE_MAY'),
         ('OPPORTUNITY', pg_temp.opp('CH920A'), 'Lần 4', pg_temp.vn('2026-11-04 09:00'), false, 'GOI_DIEN', 'NGHE_MAY'),
         ('OPPORTUNITY', pg_temp.opp('CH920A'), 'Ghi chú thường', pg_temp.vn('2026-11-05 09:00'), false, null, null)$$);
-- A: phiếu 1 đã huỷ (hẹn 05/11), phiếu 2 hẹn 07/11 hoàn thành 08/11; đơn đã duyệt 10/11 và đơn huỷ 09/11.
create function pg_temp.test(p_code text, p_opp text, p_at text, p_status text, p_done text, p_created text) returns void
language sql security definer as $$
  insert into app.student_test (code, opportunity_id, student_id, prospect_student_id, branch_id, test_branch_id, created_branch_id,
                                subject_code, grade_code, mode_code, level_code, scheduled_at, owner_id, status_code, completed_at, created_at, cancel_reason_code)
  select p_code, pg_temp.opp(p_opp), (select id from app.student where code = 'HS920'),
         (select id from app.prospect_student where opportunity_id = pg_temp.opp(p_opp) limit 1),
         pg_temp.cs('CS4'), pg_temp.cs('CS4'), pg_temp.cs('CS4'),
         (select code from app.catalog_item where catalog_code = 'SUBJECT' order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'GRADE' order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'TEST_MODE' order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'TEST_LEVEL' order by sort_order limit 1),
         pg_temp.vn(p_at), (select id from pg_temp.u where key = 'sale4'), p_status,
         case when p_done is not null then pg_temp.vn(p_done) end, pg_temp.vn(p_created),
         case when p_status = 'CANCELLED' then (select code from app.catalog_item where catalog_code = 'TEST_CANCEL_REASON' order by sort_order limit 1) end
$$;
select pg_temp.test('PT920A', 'CH920A', '2026-11-05 15:00', 'CANCELLED', null, '2026-11-02 08:00');
select pg_temp.test('PT920B', 'CH920A', '2026-11-07 15:00', 'COMPLETED', '2026-11-08 16:00', '2026-11-03 08:00');
select pg_temp.sudo($$insert into app.sales_order (code, branch_id, parent_id, priced_on, status_code, approved_at, total_amount, opportunity_id)
  values ('DH920A', pg_temp.cs('CS4'), (select id from app.parent where code = 'PH920'), '2026-11-10', 'DA_DUYET', pg_temp.vn('2026-11-10 11:00'), 1000, pg_temp.opp('CH920A')),
         ('DH920B', pg_temp.cs('CS4'), (select id from app.parent where code = 'PH920'), '2026-11-09', 'HUY', pg_temp.vn('2026-11-09 11:00'), 1000, pg_temp.opp('CH920A'))$$);

-- ================= Quyền: chỉ service_role gọi được =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err($$select app.export_marketing_leads('CS4', '2026-11-01')$$), '42501',
  'Quyền: Admin đăng nhập cũng không gọi được hàm xuất (chỉ Function sheet-export)');
select pg_temp.claims(pg_temp.uid('sale4'), 'aal2');
select is(pg_temp.err($$select app.export_marketing_leads('CS4', '2026-11-01')$$), '42501', 'Quyền: Tư vấn tuyển sinh không gọi được');
select is(pg_temp.err($$select app.sheet_lead_row(gen_random_uuid())$$), '42501', 'Quyền: hàm con dựng dòng không cấp cho ai');
select is(pg_temp.err($$select * from app.sheet_export_log$$), '42501', 'Quyền: người đăng nhập không đọc được nhật ký xuất');
reset role;
set local role anon;
select is(pg_temp.err($$select app.export_marketing_leads('CS4', '2026-11-01')$$), '42501', 'Quyền: khách chưa đăng nhập không gọi được');
reset role;

-- ================= Xuất CS4 tháng 11/2026 =================
create temp table e as select (select name from app.catalog_item where catalog_code = 'GRADE' and code = 'K09') as k09,
  (select name from app.catalog_item where catalog_code = 'OPP_STAGE' and code = 'L5') as l5;
grant select on e to service_role;
set local role service_role;
create temp table r as select app.export_marketing_leads('cs4', '2026-11-17') as j;
select is((select j ->> 'month' from r), '2026-11', 'Tháng: ngày bất kỳ trong tháng quy về tháng đó');
select is((select j ->> 'branch_code' from r), 'CS4', 'Mã cơ sở không phân biệt hoa thường');
select is((select jsonb_array_length(j -> 'columns') from r), 26, 'Khuôn có đúng 26 cột');
select is((select j -> 'columns' ->> 0 from r), 'Mã lead', 'Cột 1 là Mã lead (HMT.COT.MA)');
select is((select j -> 'columns' ->> 16 from r), 'Giai đoạn', 'Cột 17 là Giai đoạn (HMT.COT.GIAI_DOAN)');
select is((select array_agg(x ->> 0 order by ord) from r, jsonb_array_elements(j -> 'rows') with ordinality e(x, ord)),
  array['CH920A', 'CH920H', 'CH920B'],
  'Tab tháng = cơ hội mới tạo trong tháng (giờ VN), xếp theo lúc tạo; bỏ tháng sau, nạp từ Sheet, mẫu, đã gộp, tái tục');
select is((select bool_and(jsonb_array_length(x) = 26) from r, jsonb_array_elements(j -> 'rows') x), true, 'Mỗi dòng đủ 26 ô');
create temp table a as select x from r, jsonb_array_elements(j -> 'rows') x where x ->> 0 = 'CH920A';
select is((select x ->> 1 from a), '01/11/2026 00:30', 'Ngày giờ nhận theo giờ Việt Nam');
select is((select x ->> 2 from a), 'CS4', 'Cơ sở');
select is((select x ->> 7 from a), 'Phụ huynh giả 920', 'Họ tên PH');
select is((select x ->> 9 from a), 'Em giả 920', 'Họ tên HS là em đầu');
select is((select x ->> 10 from a), (select k09 from e), 'Khối của học sinh');
select is((select x ->> 11 from a), '2012', 'Năm sinh HS');
select ok((select x ->> 13 from a) is not null, 'Phường/xã lấy tên danh mục');
select is((select x ->> 15 from a), 'Giả sale4', 'Người phụ trách');
select is((select x ->> 16 from a), 'L5 · ' || (select l5 from e),
  'Giai đoạn dạng «mã · tên»');
select ok((select x ->> 18 from a) like '01/11/2026 09:00 · Gọi điện · Không nghe máy: Lần 1', 'Liên hệ lần 1 = lần ghi nhận đầu tiên');
select ok((select x ->> 19 from a) like '%: Lần 2', 'Liên hệ lần 2 bỏ lần đã huỷ');
select ok((select x ->> 20 from a) like '%: Lần 3', 'Liên hệ lần 3; lần thứ tư không xuất');
select is((select x ->> 21 from a), '07/11/2026 15:00', 'Ngày hẹn test = phiếu đầu tiên chưa huỷ');
select is((select x ->> 22 from a), '08/11/2026', 'Ngày test = phiếu Hoàn thành đầu tiên');
select is((select x ->> 23 from a), '10/11/2026', 'Ngày chốt = ngày duyệt đơn đầu tiên, bỏ đơn huỷ');
select is((select x ->> 24 from a), 'Ghi chú thường', 'Ghi chú = ghi chú thường mới nhất');
select ok((select x -> 25 from a) = 'null'::jsonb, 'Cảnh báo để trống (Sheet tự tính)');
select is((select x ->> 23 from r, jsonb_array_elements(j -> 'rows') x where x ->> 0 = 'CH920H'), '20/11/2026',
  'Ngày chốt của L8D chưa có đơn = ngày chốt đơn Sheet');
select ok((select x -> 18 from r, jsonb_array_elements(j -> 'rows') x where x ->> 0 = 'CH920B') = 'null'::jsonb,
  'Chưa có ghi nhận liên hệ thì ô trống');

-- ================= Cơ sở không có trong tham số: từ chối, vẫn ghi nhật ký =================
select is((select app.export_marketing_leads('CS5', '2026-11-01') -> 'error' ->> 'code'), 'HMT_SHEET_CO_SO_KHONG_DUOC_XUAT',
  'Cơ sở không có trong sheet_export_branches thì từ chối');
select is((select app.export_marketing_leads('XYZ', '2026-11-01') -> 'error' ->> 'code'), 'HMT_SHEET_CO_SO_KHONG_DUOC_XUAT',
  'Mã cơ sở không có thì từ chối');
select is(pg_temp.err($$select app.export_marketing_leads('CS4', null)$$), 'HMT_DAU_VAO_SAI', 'Thiếu tháng thì báo lỗi');
reset role;
select is((select count(*)::integer from app.sheet_export_log where branch_code = 'CS4' and ok and row_count = 3), 1,
  'Nhật ký: lần xuất được ghi kèm số dòng');
select is((select count(*)::integer from app.sheet_export_log where not ok and error_code = 'HMT_SHEET_CO_SO_KHONG_DUOC_XUAT'), 2,
  'Nhật ký: lần bị từ chối vẫn được ghi');
-- Mở thêm CS5 bằng tham số thì xuất được (không sửa code).
update app.setting_def set value = 'CS4, CS5' where key = 'sheet_export_branches';
set local role service_role;
select ok((select app.export_marketing_leads('CS5', '2026-11-01') ? 'rows'), 'Thêm CS5 vào tham số thì CS5 xuất được');
reset role;

select * from finish();
rollback;
