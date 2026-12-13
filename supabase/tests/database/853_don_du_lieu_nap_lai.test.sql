-- Mig 852, 853: nạp lại sau khi dọn cơ sở (anh Trường nạp dữ liệu thật CS4 sau khi dọn). Dữ liệu giả.
-- Chứng minh: nạp cơ hội có mã cũ, dọn cơ sở, nạp lại đúng file đó thì tạo MỚI (không ra «Trùng»).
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
create function pg_temp.opp(p_n integer) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', '09008530' || lpad(p_n::text, 2, '0'), 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', '09008530' || lpad(p_n::text, 2, '0'), 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n853',
    'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2') $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on function pg_temp.uid(text) to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@n853.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@n853.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n853' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.deployment_env (env_code) values ('STAGING') on conflict (singleton) do update set env_code = 'STAGING'$$);

create temp table r1 (j jsonb);
create temp table r2 (j jsonb);
grant all on r1, r2 to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into r1 select app.import_records('CO_HOI', jsonb_build_array(pg_temp.opp(1), pg_temp.opp(2)), true, 'co.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from r1), '2/0', 'Lần nạp đầu: 2 cơ hội');
reset role;

-- Dọn cơ sở CS5 (hai bước).
select app.purge_branch_preview('CS5', 'test-853');
select app.purge_branch_run('CS5', app.purge_confirm_code('CS5'), 'test-853');
select is((select count(*)::int from app.opportunity where legacy_ref like '09008530%'), 0, 'Sau khi dọn: cơ hội đã nạp biến mất');
select is((select count(*)::int from app.parent where phone like '09008530%'), 0, 'Sau khi dọn: phụ huynh đã nạp biến mất');

-- Nạp lại đúng file đó.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into r2 select app.import_records('CO_HOI', jsonb_build_array(pg_temp.opp(1), pg_temp.opp(2)), true, 'co.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'duplicates') || '/' || (j ->> 'errors') from r2), '2/0/0', 'Nạp lại sau khi dọn: tạo MỚI cả 2 dòng, không ra Trùng (bỏ qua)');
reset role;
select is((select count(*)::int from app.opportunity where legacy_ref like '09008530%'), 2, 'Nạp lại: có đủ 2 cơ hội mới');

select * from finish();
rollback;
