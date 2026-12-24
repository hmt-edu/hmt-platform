-- 12.11 (mig 916): hàm đọc cho màn Cấu hình › Mục tiêu tháng (Q-66, Q-89): danh sách nhân viên + mục tiêu,
-- tháng trước đã đạt, lịch sử thay đổi. Dữ liệu giả.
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('ql5'), ('ql4'), ('sale5'), ('cskh5'), ('sale4'), ('khoa5'), ('gv5'), ('doi5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.row(p_key text, p_kind text, p_value text) returns jsonb language sql stable as
  $$ select jsonb_build_object('user_id', pg_temp.uid(p_key), 'kind', p_kind, 'value', p_value) $$;
-- Dòng của một nhân viên trong kết quả get_sales_targets.
create function pg_temp.r(p_res jsonb, p_key text) returns jsonb language sql stable as
  $$ select e from jsonb_array_elements(p_res -> 'rows') e where (e ->> 'user_id')::uuid = pg_temp.uid(p_key) $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@mt916.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@mt916.hoamatoan.invalid',
       pg_temp.cs(case when u.key in ('ql4', 'sale4') then 'CS4' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case key when 'admin' then 'ADMIN' when 'ql5' then 'BRANCH_MANAGER' when 'ql4' then 'BRANCH_MANAGER'
                    when 'cskh5' then 'CSKH' when 'gv5' then 'TEACHER' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$update app.user_account set is_locked = true where id = (select id from pg_temp.u where key = 'khoa5')$$);

set local role authenticated;
-- Tháng 01/2027 đã có mục tiêu (doi5 sau đó đổi vai trò); tháng 02/2027 chưa có.
select pg_temp.claims(pg_temp.uid('ql5'), 'aal2');
select app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'),
  jsonb_build_array(pg_temp.row('sale5', 'HS_MOI', '6'), pg_temp.row('sale5', 'DS_MOI', '90000000'),
                    pg_temp.row('cskh5', 'DS_TAI_TUC', '30000000'), pg_temp.row('doi5', 'HS_MOI', '2')));
select app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('sale5', 'HS_MOI', '7')));
reset role;
select pg_temp.sudo($$update app.user_role set is_active = false where user_id = (select id from pg_temp.u where key = 'doi5')$$);
select pg_temp.sudo($$insert into app.user_role (user_id, role_code) select id, 'TEACHER' from pg_temp.u where key = 'doi5'$$);

-- Đơn đã duyệt tháng 01/2027 ở CS5 (dựng thẳng, tắt trigger): sale5 một đơn Mới 2 em 40 tr; cskh5 một đơn Tái tục 25 tr;
-- một đơn Mới của sale5 ở CS4 và một đơn chưa duyệt không được tính.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH916', 'Phụ huynh giả 916', '0900916000', pg_temp.cs('CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HS916-' || n, (select id from app.parent where code = 'PH916'), 'Em giả 916 số ' || n, 2012, pg_temp.cs('CS5') from generate_series(1, 2) n$$);
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions, max_students, status_code)
  values ('LOP916', pg_temp.cs('CS5'), '2627', 'TOAN', 'K09', 'CB', 'A', '2026-12-01', 10, 10, 'DA_DUYET')$$);
select pg_temp.sudo($$alter table app.opportunity disable trigger user$$);
select pg_temp.sudo($$alter table app.upsale_ticket disable trigger user$$);
select pg_temp.sudo($$alter table app.sales_order disable trigger user$$);
select pg_temp.sudo($$alter table app.sales_order_line disable trigger user$$);
select pg_temp.sudo($$insert into app.opportunity (code, parent_id, branch_id, owner_id, source_type_code, source_code)
  select c, (select id from app.parent where code = 'PH916'), pg_temp.cs(b), (select id from pg_temp.u where key = 'sale5'),
         (select code from app.catalog_item where catalog_code = 'SOURCE_TYPE' order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'SOURCE' order by sort_order limit 1)
    from (values ('CH916A', 'CS5'), ('CH916B', 'CS4'), ('CH916C', 'CS5')) v (c, b)$$);
select pg_temp.sudo($$insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, owner_id, stage_code, origin_code)
  values ('TT916', pg_temp.cs('CS5'), (select id from app.student where code = 'HS916-1'), (select id from app.parent where code = 'PH916'),
          (select id from app.class where code = 'LOP916'), (select id from pg_temp.u where key = 'cskh5'), 'L8', 'HE_THONG')$$);
select pg_temp.sudo($$insert into app.sales_order (code, branch_id, parent_id, priced_on, status_code, approved_at, total_amount, opportunity_id, renewal_ticket_id)
  values ('DH916A', pg_temp.cs('CS5'), (select id from app.parent where code = 'PH916'), '2027-01-10', 'DA_DUYET', '2027-01-10 03:00+00', 40000000,
          (select id from app.opportunity where code = 'CH916A'), null),
         ('DH916B', pg_temp.cs('CS4'), (select id from app.parent where code = 'PH916'), '2027-01-10', 'DA_DUYET', '2027-01-10 03:00+00', 11000000,
          (select id from app.opportunity where code = 'CH916B'), null),
         ('DH916C', pg_temp.cs('CS5'), (select id from app.parent where code = 'PH916'), '2027-01-12', 'DA_TRINH', null, 13000000,
          (select id from app.opportunity where code = 'CH916C'), null),
         ('DH916D', pg_temp.cs('CS5'), (select id from app.parent where code = 'PH916'), '2027-01-20', 'DA_DUYET', '2027-01-20 03:00+00', 25000000,
          null, (select id from app.upsale_ticket where code = 'TT916'))$$);
select pg_temp.sudo($$insert into app.sales_order_line (order_id, branch_id, line_no, line_kind, package_code, package_name, package_type_code, unit_code,
                                                        quantity, unit_price, gross_amount, line_total, student_id, package_id, delivery_mode_code)
  select o.id, o.branch_id, n, 'ENROL', 'GOI916', 'Gói giả 916', 'GIO', 'GIO', 10, 1, 10, 10,
         (select id from app.student where code = 'HS916-' || n), (select id from app.sales_package order by code limit 1), 'OFFLINE'
    from app.sales_order o, generate_series(1, 2) n where o.code = 'DH916A'$$);

-- ================= Đọc mục tiêu =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('ql5'), 'aal2');
create temp table res as select app.get_sales_targets('2027-02-14', pg_temp.cs('CS5')) as j;
create temp table jan as select app.get_sales_targets('2027-01-31', pg_temp.cs('CS5')) as j;

select is((select j ->> 'month' from res), '2027-02-01', 'Đọc: ngày bất kỳ trong tháng được đưa về ngày 1');
select is((select j ->> 'prev_month' from res), '2027-01-01', 'Đọc: tháng trước của 02/2027 là 01/2027');
select is((select (j ->> 'has_targets')::boolean from res), false, 'Đọc: tháng 02/2027 chưa có mục tiêu (màn trống MT02)');
select is((select (j ->> 'prev_has_targets')::boolean from res), true, 'Đọc: tháng trước đã có mục tiêu (hiện nút Chép từ tháng trước)');
select ok((select pg_temp.r(j, 'sale5') is not null and pg_temp.r(j, 'cskh5') is not null from res),
          'Q-66: danh sách có nhân viên Tuyển sinh và CSKH của cơ sở, kể cả khi tháng chưa có mục tiêu');
select ok((select pg_temp.r(j, 'sale4') is null and pg_temp.r(j, 'khoa5') is null and pg_temp.r(j, 'gv5') is null
                  and pg_temp.r(j, 'ql5') is null from res),
          'Q-66: không có nhân viên cơ sở khác, tài khoản đã khoá, giáo viên, Trưởng cơ sở');
select is((select pg_temp.r(j, 'doi5') from res), null, 'Q-66: người đã đổi vai trò không có dòng ở tháng chưa đặt mục tiêu');
select ok((select pg_temp.r(j, 'doi5') is not null from jan), 'Q-66: người đã có mục tiêu tháng đó vẫn hiện để sửa, dù đã đổi vai trò');
select is((select pg_temp.r(j, 'sale5') -> 'targets' from res), 'null'::jsonb, 'Đọc: tháng chưa đặt thì targets rỗng');
select is((select pg_temp.r(j, 'sale5') -> 'prev_targets' from res), '{"HS_MOI": 7, "DS_MOI": 90000000}'::jsonb,
          'Chép từ tháng trước: trả mục tiêu tháng trước của từng nhân viên (số mới nhất)');
select is((select pg_temp.r(j, 'sale5') -> 'targets' from jan), '{"HS_MOI": 7, "DS_MOI": 90000000}'::jsonb, 'Đọc: mục tiêu tháng đã đặt');
select is((select pg_temp.r(j, 'sale5') ->> 'role_name' from res), (select name from app.role where code = 'SALES'), 'Đọc: tên vai trò dưới tên nhân viên');
select is((select j ->> 'last_saved_by' from jan), 'Giả ql5', 'Đọc: «Lưu lần cuối … bởi» người lưu gần nhất');
select is((select j ->> 'last_saved_at' from res), null, 'Đọc: tháng chưa lưu thì không có lần lưu cuối');

-- Q-89: tháng trước đã đạt.
select is((select pg_temp.r(j, 'sale5') -> 'achieved' from res), '{"hs_moi": 2, "ds_moi": 40000000, "ds_tai_tuc": 0, "ti_le_tai_tuc": null}'::jsonb,
          'Q-89: đã đạt tháng trước = đơn Mới đã duyệt của nhân viên ở cơ sở này (2 em, 40 tr); bỏ đơn chưa duyệt, đơn cơ sở khác');
select is((select pg_temp.r(j, 'cskh5') -> 'achieved' from res), '{"hs_moi": 0, "ds_moi": 0, "ds_tai_tuc": 25000000, "ti_le_tai_tuc": null}'::jsonb,
          'Q-89: đơn Tái tục tính vào DS tái tục của người phụ trách phiếu, không tính HS mới');
select is((select pg_temp.r(j, 'sale5') -> 'achieved' from jan), '{"hs_moi": 0, "ds_moi": 0, "ds_tai_tuc": 0, "ti_le_tai_tuc": null}'::jsonb,
          'Q-89: «đã đạt» là của tháng trước tháng đang xem (12/2026 không có đơn)');

-- ================= Quyền =================
select is(pg_temp.err($$select app.get_sales_targets('2027-02-01', pg_temp.cs('CS4'))$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn quyền: Trưởng cơ sở CS5 không đọc mục tiêu CS4');
select is(pg_temp.err($$select app.list_sales_target_history(pg_temp.cs('CS4'))$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn quyền: Trưởng cơ sở CS5 không đọc lịch sử CS4');
select pg_temp.claims(pg_temp.uid('sale5'), 'aal2');
select is(pg_temp.err($$select app.get_sales_targets('2027-02-01', pg_temp.cs('CS5'))$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn quyền: Tuyển sinh không vào màn Mục tiêu tháng');
select is(pg_temp.err($$select app.list_sales_target_history(pg_temp.cs('CS5'))$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn quyền: Tuyển sinh không đọc lịch sử mục tiêu');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select ok((select pg_temp.r(app.get_sales_targets('2027-02-01', pg_temp.cs('CS4')), 'sale4') is not null),
          'Quyền: Admin (Ban giám đốc) chọn cơ sở bất kỳ');

-- ================= Lịch sử thay đổi =================
select pg_temp.claims(pg_temp.uid('ql5'), 'aal2');
create temp table his as select app.list_sales_target_history(pg_temp.cs('CS5')) as j;
select is((select (j ->> 'total')::integer from his), 5, 'Lịch sử: 4 lần đặt + 1 lần đổi ô');
select is((select j -> 'rows' -> 0 ->> 'new_value' from his), '7', 'Lịch sử: mới nhất lên đầu, số mới');
select is((select j -> 'rows' -> 0 ->> 'old_value' from his), '6', 'Lịch sử: kèm số cũ');
select is((select e ->> 'new_value' from his, jsonb_array_elements(j -> 'rows') e
            where e ->> 'old_value' is null and e ->> 'kind' = 'HS_MOI' and e ->> 'staff_name' = 'Giả sale5'), '6',
          'Lịch sử: lần đặt đầu ghi số lúc tạo, không lấy số hiện tại');
select is((select j -> 'rows' -> 0 ->> 'actor_name' from his), 'Giả ql5', 'Lịch sử: ghi ai lưu');
select is((select jsonb_array_length(j -> 'rows') from (select app.list_sales_target_history(pg_temp.cs('CS5'), 2, 0) j) x), 2,
          'Lịch sử: phân trang ở DB');
reset role;

select * from finish();
rollback;
