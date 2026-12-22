-- Mig 949 (Chat 15:06 22/12): bước Chốt ở phễu báo cáo Khối Kinh doanh. Cơ hội nạp từ dữ liệu cũ đang ở L8 (kể cả L8D) tính là Chốt,
-- theo ngày tạo như các bước khác; cơ hội tạo trên hệ thống giữ luật cũ (có đơn Đã duyệt không phải đơn đầu kỳ). Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.opp(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', '09009490' || lpad(p_n::text, 2, '0'), 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', '09009490' || lpad(p_n::text, 2, '0'), 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n949',
    'tinh_trang_cu', 'Đã chốt', 'giai_doan', 'L2') || p_over $$;
create function pg_temp.closed(p_ref text) returns boolean language sql security definer as $$
  select c.closed from app.bckd_cohort(date '2026-09-01', date '2026-09-30', array[(select id from app.branch where code = 'CS5')], false) c
    join app.opportunity o on o.id = c.opportunity_id where o.legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap949.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap949.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n949' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opp_l8_external_order_enabled', id, 'true', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = 'true', is_active = true$$);

-- Nạp bốn cơ hội cũ: L8, L8D, L6, L2 (cùng ngày tạo 15/09/2026).
create temp table co (j jsonb);
grant all on co to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into co select app.import_records('CO_HOI', jsonb_build_array(
  pg_temp.opp(1, '{"giai_doan": "L8"}'),
  pg_temp.opp(2, '{"giai_doan": "L8", "nhom_con": "L8D", "ngay_chot_don_sheet": "2026-09-20"}'),
  pg_temp.opp(3, '{"giai_doan": "L6"}'),
  pg_temp.opp(4)), true, 'co949.csv');
reset role;
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from co), '4/0', 'Chuẩn bị: bốn cơ hội cũ nạp được');

-- ================= Luật: cơ hội nạp ở L8 là Chốt =================
select is(pg_temp.closed('0900949001'), true, 'Cơ hội nạp ở L8 (không có đơn mới) tính là Chốt');
select is(pg_temp.closed('0900949002'), true, 'Cơ hội nạp ở L8, nhóm con L8D, tính là Chốt');
select is((select c.is_l8d from app.bckd_cohort(date '2026-09-01', date '2026-09-30', array[(select id from app.branch where code = 'CS5')], false) c
             join app.opportunity o on o.id = c.opportunity_id where o.legacy_ref = '0900949002'), false,
          'L8D nạp đã vào bước Chốt thì không còn tính là «chốt ngoài hệ thống»');
select is(pg_temp.closed('0900949003'), false, 'Chặn: cơ hội nạp ở L6 không phải Chốt');
select is(pg_temp.closed('0900949004'), false, 'Chặn: cơ hội nạp ở L2 không phải Chốt');

-- ================= Luật: theo ngày tạo =================
select is((select count(*)::int from app.bckd_cohort(date '2026-10-01', date '2026-10-31', array[(select id from app.branch where code = 'CS5')], false) c
             join app.opportunity o on o.id = c.opportunity_id where o.legacy_ref like '09009490%'), 0,
          'Chốt của cơ hội nạp theo ngày tạo (15/09), không tính vào tháng có ngày chốt hay ngày nạp');

-- ================= Luật: cơ hội tạo trên hệ thống giữ luật cũ =================
select pg_temp.sudo($$select set_config('hmt.migration', 'on', true);
  update app.opportunity set imported_at = null where legacy_ref = '0900949001';
  select set_config('hmt.migration', '', true)$$);
select is(pg_temp.closed('0900949001'), false, 'Chặn: cơ hội tạo trên hệ thống ở L8 mà chưa có đơn Đã duyệt không phải Chốt');

-- ================= Phễu: bước Chốt và nút «Bỏ dữ liệu nạp» =================
select is((select f.nc::int from app.bckd_funnel_raw(date '2026-09-01', date '2026-09-30', array[(select id from app.branch where code = 'CS5')], false) f),
          (select count(*)::int from app.bckd_cohort(date '2026-09-01', date '2026-09-30', array[(select id from app.branch where code = 'CS5')], false) c where c.closed),
          'Bước Chốt của phễu đếm đúng tập Chốt của cohort');
select is((select count(*)::int from app.bckd_cohort(date '2026-09-01', date '2026-09-30', array[(select id from app.branch where code = 'CS5')], true) c
             join app.opportunity o on o.id = c.opportunity_id where o.legacy_ref = '0900949002'), 0,
          'Bỏ dữ liệu nạp: cơ hội nạp L8D không còn trong phễu');

select * from finish();
rollback;
