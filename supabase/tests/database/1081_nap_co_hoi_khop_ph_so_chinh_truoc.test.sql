-- Mig 1081 (Chat 10:24 24/12): nạp cơ hội chọn phụ huynh có số chính đúng SĐT PH trước hồ sơ chỉ trùng số thứ hai. Dữ liệu giả.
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
create function pg_temp.opp(p_n integer, p_sdt text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', 'CO1081-' || p_n, 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', p_sdt, 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n1081',
    'giai_doan', 'L3') || p_over $$;
-- Mã phụ huynh mà cơ hội (theo mã cũ) được gắn vào.
create function pg_temp.ph_of(p_n integer) returns text language sql security definer as
  $$ select p.code from app.opportunity o join app.parent p on p.id = o.parent_id where o.legacy_ref = 'CO1081-' || p_n $$;
create function pg_temp.ph(p_key text) returns text language sql security definer as
  $$ select code from app.parent where full_name = 'PH giả 1081 ' || p_key $$;
create function pg_temp.warn(p_res jsonb, p_row integer) returns text language sql as
  $$ select coalesce(string_agg(w, ' | '), '') from jsonb_array_elements(p_res -> 'rows') r, jsonb_array_elements_text(r -> 'warnings') w
      where (r ->> 'row')::integer = p_row $$;
create function pg_temp.ph2(p_key text) returns text language sql security definer as
  $$ select phone_2 from app.parent where full_name = 'PH giả 1081 ' || p_key $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1081.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap1081.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n1081' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Nền (tạo theo thứ tự thời gian, hồ sơ CŨ trước):
--   X: số thứ hai 0901081001 (cũ nhất).        Y: số chính 0901081001 (mới hơn X).
--   Z: số chính 0901081002, số thứ hai 0901081003.   W: số chính 0901081003 (mới hơn Z).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, phone_2, branch_id)
  select app.issue_person_code('PH'), 'PH giả 1081 ' || x.k, x.sdt, x.sdt2, (select id from app.branch where code = 'CS5')
    from (values ('X', '0901081099', '0901081001'), ('Y', '0901081001', null),
                 ('Z', '0901081002', '0901081003'), ('W', '0901081003', null)) x(k, sdt, sdt2)$$);
-- Đặt ngày tạo khác nhau (X cũ nhất) bằng tay, tắt trigger khung chung để không bị ghi đè.
select pg_temp.sudo($$alter table app.parent disable trigger user$$);
select pg_temp.sudo($$update app.parent p set created_at = now() - x.tuoi * interval '1 day'
  from (values ('X', 4), ('Y', 3), ('Z', 2), ('W', 1)) x(k, tuoi) where p.full_name = 'PH giả 1081 ' || x.k$$);
select pg_temp.sudo($$alter table app.parent enable trigger user$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

create temp table co (j jsonb);
grant all on co to public;
insert into co select app.import_records('CO_HOI', jsonb_build_array(
  pg_temp.opp(1, '0901081001'),
  pg_temp.opp(2, '0901081003'),
  pg_temp.opp(3, '0901081077', '{"sdt_2":"0901081003"}'),
  pg_temp.opp(4, '0901081099'),
  pg_temp.opp(5, '0901081066', '{"sdt_2":"0901081002"}')), true, 'co1081.csv');
select is((select (j ->> 'errors') from co), '0', 'Cơ hội: không dòng nào lỗi');

-- Ca đúng (lỗi vòng 8): hồ sơ cũ hơn chỉ có số thứ hai trùng, hồ sơ mới hơn có số chính đúng SĐT PH → gắn vào hồ sơ số chính.
select is(pg_temp.ph_of(1), pg_temp.ph('Y'), 'SĐT PH là số chính của Y, số thứ hai của X (cũ hơn): gắn vào Y');
select is(pg_temp.ph_of(2), pg_temp.ph('W'), 'SĐT PH là số chính của W, số thứ hai của Z (cũ hơn): gắn vào W');
-- Luật R-V2-04 giữ nguyên: vẫn khớp theo số thứ hai và theo SĐT 2 của dòng khi không có số chính khớp SĐT PH.
select is(pg_temp.ph_of(3), pg_temp.ph('W'), 'Chỉ SĐT 2 của dòng khớp: ưu tiên hồ sơ có số chính = SĐT 2 (W) hơn hồ sơ chỉ có số thứ hai (Z)');
select is(pg_temp.ph_of(4), pg_temp.ph('X'), 'SĐT PH là số chính của X: gắn vào X như cũ');
-- Q-180: gắn qua SĐT 2 của dòng mà SĐT PH chưa có ở hồ sơ thì giữ số đó.
select ok((select pg_temp.warn(j, 3) like '%Thêm SĐT phụ huynh của dòng vào số thứ hai%' from co), 'Hồ sơ trống số thứ hai: báo đã thêm SĐT PH');
select is(pg_temp.ph_of(5), pg_temp.ph('Z'), 'Chỉ SĐT 2 của dòng khớp số chính Z: vẫn gắn vào Z (Q-180 giữ luật gộp)');
select ok((select pg_temp.warn(j, 5) like '%[SDT_PH_CHUA_LUU]%' from co), 'Hồ sơ đã đủ hai số: cảnh báo SDT_PH_CHUA_LUU, không ghi đè');
select ok((select pg_temp.warn(j, 1) not like '%SĐT phụ huynh của dòng%' from co), 'SĐT PH đã có ở hồ sơ: không thêm, không cảnh báo');
reset role;
select is(pg_temp.ph2('W'), '0901081077', 'SĐT PH của dòng điền vào số thứ hai còn trống của hồ sơ được gắn');
select is(pg_temp.ph2('Z'), '0901081003', 'Hồ sơ đã có số thứ hai: giữ nguyên, không ghi đè');
select is((select count(*)::int from app.parent where full_name like 'PH giả 1081 %'), 4, 'Khớp được hồ sơ có sẵn thì không tạo phụ huynh mới');
select is((select count(*)::int from app.parent where opportunity_import and phone like '0901081%'), 0, 'Không phụ huynh mới nào từ lượt nạp này');

select * from finish();
rollback;
