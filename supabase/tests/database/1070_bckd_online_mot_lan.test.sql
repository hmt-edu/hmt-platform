-- Mig 1070: app.bckd_online_counts đọc tham số ONLINE một lần, so mã trong câu. Kết quả phải y hệt cách đếm cũ (mig 936: gọi
-- app.bckd_is_online cho từng cơ hội). Dữ liệu giả: ba cơ hội nạp ở CS5 (một có cơ sở gốc ONLINE), rồi đổi nguồn, kênh.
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
create function pg_temp.opp(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', '09010700' || lpad(p_n::text, 2, '0'), 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', '09010700' || lpad(p_n::text, 2, '0'), 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n1070',
    'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2') || p_over $$;
-- Cách đếm cũ (thân hàm mig 936), làm mốc so.
create function pg_temp.cu(p_from date, p_to date, p_branches uuid[], p_skip boolean)
returns table (branch_id uuid, n bigint) language sql stable as $$
  select b.id, count(o.id)
    from unnest(p_branches) as b(id)
    left join app.bckd_cohort(p_from, p_to, p_branches, p_skip) c on c.branch_id = b.id
    left join app.opportunity o on o.id = c.opportunity_id and app.bckd_is_online(o.legacy_branch_code, o.source_code, o.channel_code)
   group by b.id $$;
create function pg_temp.moi(p_from date, p_to date, p_branches uuid[], p_skip boolean)
returns table (branch_id uuid, n bigint) language sql stable as $$
  select * from app.bckd_online_counts(p_from, p_to, p_branches, p_skip) $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1070.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap1070.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n1070' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select is((select (r ->> 'imported') || '/' || (r ->> 'errors')
             from (select app.import_records('CO_HOI', jsonb_build_array(pg_temp.opp(1, '{"co_so_goc":" online "}'), pg_temp.opp(2), pg_temp.opp(3)),
                                             true, 'co1070.csv') as r) x),
          '3/0', 'Dữ liệu giả: ba cơ hội nạp được');
reset role;
-- Không đổi nguồn của cơ hội (trigger chặn nguồn lệch loại nguồn, Tester 07:44): dùng mã nguồn thật của ba cơ hội nạp,
-- phần «viết thường, có khoảng trắng» đặt ở phía tham số.
create temp table src as select min(source_code) as code, count(distinct source_code) as n,
                                min(channel_code) as ch, count(distinct channel_code) as nch
                           from app.opportunity where legacy_ref like '090107000_';
select is((select n from src), 1::bigint, 'Dữ liệu giả: ba cơ hội nạp cùng một mã nguồn');
select is((select nch from src), 1::bigint, 'Dữ liệu giả: ba cơ hội nạp cùng một mã kênh');

create temp table b (a uuid[]);
insert into b select array(select id from app.branch order by code);

-- Tham số mặc định KHONG: chỉ cơ sở gốc ONLINE.
select results_eq('select * from pg_temp.moi(date ''2026-09-01'', date ''2026-09-30'', (select a from b), false) order by 1',
                  'select * from pg_temp.cu(date ''2026-09-01'', date ''2026-09-30'', (select a from b), false) order by 1',
                  'Mig 1070: tham số KHONG, số ONLINE từng cơ sở y hệt cách đếm cũ');
select is((select n from pg_temp.moi(date '2026-09-01', date '2026-09-30', array[(select id from app.branch where code = 'CS5')], false)), 1::bigint,
          'Mig 1070: tham số KHONG thì chỉ cơ hội có cơ sở gốc ONLINE được đếm');

-- Tham số có mã (kèm KHONG, ô trống, khoảng trắng, chữ thường).
update app.setting_def set value = ' khong, ' || lower((select code from src)) || ' ,, kenh_x1070' where key = 'bc_online_source_codes';
select results_eq('select * from pg_temp.moi(date ''2026-09-01'', date ''2026-09-30'', (select a from b), false) order by 1',
                  'select * from pg_temp.cu(date ''2026-09-01'', date ''2026-09-30'', (select a from b), false) order by 1',
                  'Mig 1070: tham số có mã nguồn (chữ thường, khoảng trắng, ô trống, KHONG), số ONLINE từng cơ sở y hệt cách đếm cũ');
select is((select n from pg_temp.moi(date '2026-09-01', date '2026-09-30', array[(select id from app.branch where code = 'CS5')], false)), 3::bigint,
          'Mig 1070: nguồn thuộc tham số (không phân biệt hoa thường) được đếm, kể cả cơ hội không có cơ sở gốc ONLINE');
select results_eq('select * from pg_temp.moi(date ''2026-09-01'', date ''2026-09-30'', (select a from b), true) order by 1',
                  'select * from pg_temp.cu(date ''2026-09-01'', date ''2026-09-30'', (select a from b), true) order by 1',
                  'Mig 1070: «Bỏ dữ liệu nạp» bật, số ONLINE y hệt cách đếm cũ');
select is((select n from pg_temp.moi(date '2026-09-01', date '2026-09-30', array[(select id from app.branch where code = 'CS5')], true)), 0::bigint,
          'Mig 1070 chặn: bỏ dữ liệu nạp thì cơ hội nạp không được đếm');
select is((select n from pg_temp.moi(date '2026-10-01', date '2026-10-31', array[(select id from app.branch where code = 'CS5')], false)), 0::bigint,
          'Mig 1070 chặn: cơ hội tạo ngoài kỳ không được đếm');

-- Chỉ mã KÊNH trong tham số (Ra soát 07:52): khớp theo kênh, chữ thường.
update app.setting_def set value = lower((select ch from src)) where key = 'bc_online_source_codes';
select results_eq('select * from pg_temp.moi(date ''2026-09-01'', date ''2026-09-30'', (select a from b), false) order by 1',
                  'select * from pg_temp.cu(date ''2026-09-01'', date ''2026-09-30'', (select a from b), false) order by 1',
                  'Mig 1070: tham số chỉ có mã kênh, số ONLINE từng cơ sở y hệt cách đếm cũ');
select is((select n from pg_temp.moi(date '2026-09-01', date '2026-09-30', array[(select id from app.branch where code = 'CS5')], false)), 3::bigint,
          'Mig 1070: kênh thuộc tham số (không phân biệt hoa thường) được đếm');

-- Quyền: hàm con vẫn không cấp cho authenticated.
select ok(not has_function_privilege('authenticated', 'app.bckd_online_counts(date, date, uuid[], boolean)', 'execute'),
          'Mig 1070: authenticated không gọi thẳng được hàm con');

select * from finish();
rollback;
