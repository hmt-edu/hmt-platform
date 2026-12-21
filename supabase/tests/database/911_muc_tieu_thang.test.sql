-- 12.3 (mig 911): mục tiêu tháng theo nhân sự (Q-66, Q-70), quyền Trưởng cơ sở + Admin, tổng theo cơ sở. Dữ liệu giả.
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
insert into u (key) values ('admin'), ('ql5'), ('ql4'), ('sale5'), ('sale5b'), ('sale4'), ('khoa5'), ('ph5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.row(p_key text, p_kind text, p_value text) returns jsonb language sql stable as
  $$ select jsonb_build_object('user_id', pg_temp.uid(p_key), 'kind', p_kind, 'value', p_value) $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@mt911.hoamatoan.invalid' from u;
-- ph5: tài khoản phụ huynh ở CS5 (có mã phụ huynh), không phải nhân sự.
insert into app.user_account (id, display_name, login_name, branch_id, parent_code, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@mt911.hoamatoan.invalid',
       pg_temp.cs(case when u.key in ('ql4', 'sale4') then 'CS4' else 'CS5' end),
       case when u.key = 'ph5' then 'PH911001' end, false from u;
insert into app.user_role (user_id, role_code)
select id, case key when 'admin' then 'ADMIN' when 'ql5' then 'BRANCH_MANAGER' when 'ql4' then 'BRANCH_MANAGER' when 'ph5' then 'PARENT' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$update app.user_account set is_locked = true where id = (select id from pg_temp.u where key = 'khoa5')$$);

-- ================= Phân hệ quyền =================
select is((select string_agg(role_code || ':' || action_code || ':' || scope_code, ',' order by role_code, action_code)
             from app.permission where module_code = 'SALES_TARGET' and is_active),
          'ADMIN:SUA:TOAN_HE_THONG,ADMIN:XEM:TOAN_HE_THONG,BRANCH_MANAGER:SUA:CO_SO,BRANCH_MANAGER:XEM:CO_SO',
          'Quyền: Mục tiêu tháng chỉ Admin (toàn hệ thống) và Trưởng cơ sở (cơ sở mình) xem, sửa');
select ok((select note like 'Mig 911%' from app.permission_version order by version_no desc limit 1),
          'Quyền: đổi ma trận qua app.save_permission_matrix, có phiên bản và ghi chú');

set local role authenticated;

-- ================= Lưu mục tiêu =================
select pg_temp.claims(pg_temp.uid('ql5'), 'aal2');
select is(app.save_sales_targets('2027-01-15', pg_temp.cs('CS5'),
            jsonb_build_array(pg_temp.row('sale5', 'HS_MOI', '6'), pg_temp.row('sale5', 'DS_MOI', '90000000'),
                              pg_temp.row('sale5b', 'HS_MOI', '4'), pg_temp.row('sale5b', 'DS_TAI_TUC', '30000000'))), 4,
          'Lưu: Trưởng cơ sở đặt mục tiêu cho nhân sự cơ sở mình, 4 ô');
select is((select string_agg(distinct target_month::text, ',') from app.sales_target where branch_id = pg_temp.cs('CS5')), '2027-01-01',
          'Lưu: ngày bất kỳ trong tháng được đưa về ngày 1');
select is(app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'),
            jsonb_build_array(pg_temp.row('sale5', 'HS_MOI', '8'), pg_temp.row('sale5', 'DS_MOI', '90000000'))), 1,
          'Lưu: sửa một ô, ô giữ nguyên giá trị không ghi lại');
select is((select value from app.sales_target where user_id = pg_temp.uid('sale5') and kind = 'HS_MOI'), 8::bigint,
          'Lưu: mỗi (tháng, nhân sự, loại) một dòng, giá trị mới thay giá trị cũ');
select is((select count(*)::integer from app.sales_target where user_id = pg_temp.uid('sale5')), 2, 'Lưu: không sinh dòng trùng');
select is(app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('sale5b', 'DS_TAI_TUC', ''))), 1,
          'Lưu: để trống là bỏ mục tiêu (đặt 0, không xoá)');

-- ================= Luật bị chặn =================
select is(pg_temp.err($$select app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('sale5', 'DOANH_THU', '1')))$$),
          'HMT_MUC_TIEU_SAI_LOAI', 'Chặn: Q-70 chỉ ba loại mục tiêu');
select is(pg_temp.err($$select app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('sale5', 'HS_MOI', '-3')))$$),
          'HMT_MUC_TIEU_SAI_SO', 'Chặn: mục tiêu âm');
select is(pg_temp.err($$select app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('sale5', 'HS_MOI', '2,5')))$$),
          'HMT_MUC_TIEU_SAI_SO', 'Chặn: mục tiêu không phải số nguyên');
select is(pg_temp.err($$select app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('sale4', 'HS_MOI', '3')))$$),
          'HMT_MUC_TIEU_NGOAI_CO_SO', 'Chặn: Q-66 nhân sự cơ sở khác');
select is(pg_temp.err($$select app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('khoa5', 'HS_MOI', '3')))$$),
          'HMT_MUC_TIEU_NGOAI_CO_SO', 'Chặn: nhân sự đã khoá tài khoản');
select is(pg_temp.err($$select app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('ph5', 'HS_MOI', '3')))$$),
          'HMT_MUC_TIEU_NGOAI_CO_SO', 'Chặn: tài khoản phụ huynh không phải nhân sự (Ra soát 12:12)');
select is(pg_temp.err($$select app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'), '[]'::jsonb)$$),
          'HMT_KHONG_CO_THAY_DOI', 'Chặn: không có ô nào');
select is(pg_temp.err($$select app.save_sales_targets('2027-01-01', pg_temp.cs('CS4'), jsonb_build_array(pg_temp.row('sale4', 'HS_MOI', '3')))$$),
          'HMT_KHONG_CO_QUYEN', 'Chặn quyền: Trưởng cơ sở CS5 không sửa mục tiêu CS4');
select is(pg_temp.err($$select app.save_sales_targets('2027-01-01', pg_temp.cs('CS3'), jsonb_build_array(pg_temp.row('sale5', 'HS_MOI', '3')))$$),
          'HMT_KHONG_CO_QUYEN', 'Chặn quyền: Trưởng cơ sở không đặt mục tiêu ở cơ sở khác (CS3)');
select is(pg_temp.err($$insert into app.sales_target (target_month, branch_id, user_id, kind, value)
  values ('2027-01-01', pg_temp.cs('CS5'), pg_temp.uid('sale5'), 'HS_MOI', 1)$$), '42501', 'Chặn: không ghi thẳng vào bảng');

select pg_temp.claims(pg_temp.uid('sale5'), 'aal2');
select is(pg_temp.err($$select app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('sale5', 'HS_MOI', '20')))$$),
          'HMT_KHONG_CO_QUYEN', 'Chặn quyền: Tuyển sinh không tự sửa mục tiêu');
select is((select count(*)::integer from app.sales_target), 0, 'RLS: Tuyển sinh không có quyền xem mục tiêu');

-- ================= Tổng theo cơ sở, RLS =================
select pg_temp.claims(pg_temp.uid('ql4'), 'aal2');
select is(app.save_sales_targets('2027-01-01', pg_temp.cs('CS4'), jsonb_build_array(pg_temp.row('sale4', 'HS_MOI', '5'))), 1,
          'Lưu: Trưởng cơ sở CS4 đặt mục tiêu CS4');
select is((select count(*)::integer from app.sales_target where branch_id = pg_temp.cs('CS5')), 0, 'RLS: Trưởng cơ sở CS4 không thấy mục tiêu CS5');

select pg_temp.claims(pg_temp.uid('ql5'), 'aal2');
select is((select total_value from report.sales_target_branch
            where branch_id = pg_temp.cs('CS5') and target_month = '2027-01-01' and kind = 'HS_MOI'), 12::bigint,
          'Tổng cơ sở: Q-66 tự cộng từ nhân sự (8 + 4)');
select is((select staff_count from report.sales_target_branch
            where branch_id = pg_temp.cs('CS5') and target_month = '2027-01-01' and kind = 'DS_TAI_TUC'), 0::bigint,
          'Tổng cơ sở: ô đã bỏ (0) không tính là nhân sự có mục tiêu');
select is((select count(*)::integer from report.sales_target_branch where branch_id = pg_temp.cs('CS4')), 0,
          'RLS: view tổng không lộ cơ sở khác cho Trưởng cơ sở CS5');

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select count(distinct branch_id)::integer from report.sales_target_branch where target_month = '2027-01-01'), 2,
          'RLS: Admin xem tổng mọi cơ sở');
select is(app.save_sales_targets('2027-02-01', pg_temp.cs('CS4'), jsonb_build_array(pg_temp.row('sale4', 'DS_MOI', '50000000'))), 1,
          'Lưu: Admin sửa được mọi cơ sở');
reset role;

select is((select count(*)::integer from app.audit_log a join app.audited_table t on t.id = a.table_id where t.table_name = 'app.sales_target'), 8,
          'Nhật ký: mỗi lần thêm, sửa ô mục tiêu ghi một dòng (6 thêm + 2 sửa)');

select * from finish();
rollback;
