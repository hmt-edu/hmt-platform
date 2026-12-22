-- Mig 942 (Chat 14:00 22/12, Q-116 (b)): nạp doanh số lịch sử nhận học sinh đang thuộc cơ sở khác cột co_so, kèm cảnh báo. Dữ liệu giả.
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
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.warn(p_res jsonb, p_row integer) returns text language sql as
  $$ select r -> 'warnings' -> 0 ->> 'code' from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap942.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap942.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: em 1 ở CS5; em 4 ở CS4 (chuyển cơ sở); mã HS942-T trùng giữa CS4 và CS1.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH942-5","ho_ten":"Phụ huynh giả","sdt":"0900942005","co_so":"CS5"},
 {"row":3,"ma_cu":"PH942-4","ho_ten":"Phụ huynh giả hai","sdt":"0900942004","co_so":"CS4"},
 {"row":4,"ma_cu":"PH942-1","ho_ten":"Phụ huynh giả ba","sdt":"0900942001","co_so":"CS1"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '3', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS942-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900942005","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS942-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2013-01-01","sdt_ph":"0900942004","khoi":"7","co_so":"CS4"},
 {"row":4,"ma_cu":"HS942-T","ho_ten":"Em Giả Trùng","ngay_sinh":"2013-01-01","sdt_ph":"0900942004","khoi":"7","co_so":"CS4"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '3', 'Học sinh nền nạp được');
-- Hàm nạp bỏ qua mã cũ đã có (R-V2-30), nên em trùng mã ở CS1 dựng thẳng bằng giao dịch thử (dữ liệu hệ thống cũ có thể đã có sẵn).
reset role;
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id, legacy_ref)
  select s.code || '-CS1', p.id, 'Em Giả Trùng Hai', s.birth_year, p.branch_id, s.legacy_ref
    from app.student s, app.parent p where s.legacy_ref = 'HS942-T' and p.legacy_ref = 'PH942-1'$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

create function pg_temp.r(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_dong_cu', 'LT942-' || p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS942-4', 'ngay', '2025-09-10',
    'so_tien_dong', '6000000', 'loai', 'MOI') || p_over $$;
create function pg_temp.imp(p_rows jsonb, p_dry boolean) returns jsonb language plpgsql as $$
begin return app.import_legacy_revenue(p_rows, p_dry); end $$;
grant execute on all functions in schema pg_temp to public;
reset role;
create function pg_temp.n_lr() returns integer language sql stable security definer as $$
  select count(*)::int from app.legacy_revenue where legacy_ref like 'LT942-%' $$;
create function pg_temp.lr_branch(p_ref text) returns text language sql stable security definer as $$
  select b.code from app.legacy_revenue lr join app.branch b on b.id = lr.branch_id where lr.legacy_ref = p_ref $$;
create function pg_temp.lr_student(p_ref text) returns text language sql stable security definer as $$
  select s.legacy_ref || '@' || b.code from app.legacy_revenue lr join app.student s on s.id = lr.student_id
    join app.branch b on b.id = s.branch_id where lr.legacy_ref = p_ref $$;
create function pg_temp.hs_branch(p_ref text) returns text language sql stable security definer as $$
  select string_agg(b.code, ',' order by b.code) from app.student s join app.branch b on b.id = s.branch_id where s.legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;

-- ================= Đúng: học sinh cơ sở khác =================
create temp table kq (k text, j jsonb);
grant all on kq to public;
insert into kq select 'THU', pg_temp.imp(jsonb_build_array(pg_temp.r(2)), true);
insert into kq select 'TAO', pg_temp.imp(jsonb_build_array(pg_temp.r(2)), false);
select is((select pg_temp.line(j, 2, 'status') from kq where k = 'THU'), 'TAO', 'Chạy thử: học sinh thuộc cơ sở khác cột co_so được nhận');
select is((select pg_temp.warn(j, 2) from kq where k = 'THU'), 'HS_CO_SO_KHAC', 'Chạy thử: báo cảnh báo học sinh cơ sở khác');
select is((select pg_temp.line(j, 2, 'status') from kq where k = 'TAO'), 'TAO', 'Nạp thật: tạo dòng doanh số');
select is((select pg_temp.warn(j, 2) from kq where k = 'TAO'), 'HS_CO_SO_KHAC', 'Nạp thật: kèm cảnh báo HS_CO_SO_KHAC');
reset role;
select is(pg_temp.lr_branch('LT942-2'), 'CS5', 'Doanh số ghi cho cơ sở của dòng (cột co_so)');
select is(pg_temp.lr_student('LT942-2'), 'HS942-4@CS4', 'Dòng gắn đúng học sinh ở cơ sở khác');
select is(pg_temp.hs_branch('HS942-4'), 'CS4', 'Không đổi cơ sở của học sinh');
set local role authenticated;

-- ================= Chạy lại =================
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(2)), false), 2, 'status'), 'GIU', 'Chạy lại cùng số: GIU');
select is(pg_temp.n_lr(), 1, 'Chạy lại: không nhân đôi');
select is(pg_temp.warn(pg_temp.imp(jsonb_build_array(pg_temp.r(2)), true), 2), 'HS_CO_SO_KHAC', 'Chạy lại: vẫn báo cảnh báo');
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(2, '{"so_tien_dong":"6500000"}')), false), 2, 'status'), 'DOI',
  'Chạy lại với số đã sửa: DOI');
select is(pg_temp.n_lr(), 1, 'Sửa số: vẫn một dòng');

-- ================= Học sinh ở đúng cơ sở của dòng thì ưu tiên, không cảnh báo =================
insert into kq select 'DUNG', pg_temp.imp(jsonb_build_array(pg_temp.r(3, '{"co_so":"CS4","hoc_sinh_ma_cu":"HS942-T"}')), false);
select is((select pg_temp.line(j, 3, 'status') from kq where k = 'DUNG'), 'TAO', 'Mã trùng nhưng có ở cơ sở của dòng: nhận em ở cơ sở đó');
select is((select pg_temp.warn(j, 3) from kq where k = 'DUNG'), null, 'Học sinh cùng cơ sở với dòng: không cảnh báo');
reset role;
select is(pg_temp.lr_student('LT942-3'), 'HS942-T@CS4', 'Mã trùng: gắn em ở cơ sở của dòng');
set local role authenticated;

-- ================= Bị chặn =================
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(4, '{"hoc_sinh_ma_cu":"HS942-T"}')), false), 4, 'error_code'),
  'HMT_NAP_HS_TRUNG_MA_CO_SO_KHAC', 'Chặn: mã cũ khớp nhiều học sinh ở các cơ sở khác (không đoán em nào)');
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(5, '{"hoc_sinh_ma_cu":"HS942-KHONG"}')), false), 5, 'error_code'),
  'HMT_NAP_HOC_SINH_CHUA_CO', 'Chặn: mã học sinh không có ở cơ sở nào');
select is(pg_temp.n_lr(), 2, 'Dòng bị chặn không ghi gì');

-- ================= Phạm vi: theo cơ sở của dòng =================
-- Như bài 934: vai CSKH (tài khoản CS5) được cấp ADMIN · Xem, Tạo phạm vi CO_SO, tắt trigger bảng quyền trong giao dịch thử.
reset role;
select pg_temp.sudo($$alter table app.permission disable trigger user$$);
select pg_temp.sudo($$insert into app.permission (role_code, module_code, action_code, scope_code, is_active)
  values ('CSKH', 'ADMIN', 'XEM', 'CO_SO', true), ('CSKH', 'ADMIN', 'TAO', 'CO_SO', true)
  on conflict (role_code, module_code, action_code) do update set scope_code = 'CO_SO', is_active = true$$);
select pg_temp.sudo($$alter table app.permission enable trigger user$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh'), 'aal2');
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(6, '{"co_so":"CS4","hoc_sinh_ma_cu":"HS942-1"}')), true), 6, 'error_code'),
  'HMT_NAP_NGOAI_CO_SO', 'Chặn: dòng của cơ sở ngoài phạm vi, dù học sinh thuộc cơ sở mình');
select is(pg_temp.line(pg_temp.imp(jsonb_build_array(pg_temp.r(7)), true), 7, 'status'), 'TAO',
  'Dòng của cơ sở trong phạm vi: nhận học sinh cơ sở khác');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Báo cáo theo cơ sở của dòng doanh số =================
create function pg_temp.kq_bc(p_branch text, p_code text) returns jsonb language sql as $$
  select app.report_business('T2', 'KET_QUA', '2025-09-01', '2025-09-30', (select id from app.branch where code = p_branch), 'prev', false)
           -> 'metrics' -> p_code $$;
grant execute on all functions in schema pg_temp to public;
select is((pg_temp.kq_bc('CS5', 'M01_DOANH_SO') ->> 'value')::bigint, 6500000::bigint, 'Báo cáo M01: doanh số tính cho cơ sở của dòng');
select is((pg_temp.kq_bc('CS5', 'M02_HS_MOI') ->> 'value')::int, 1, 'Báo cáo M02: HS mới tính cho cơ sở của dòng');
select is((pg_temp.kq_bc('CS4', 'M01_DOANH_SO') ->> 'value')::bigint, 6000000::bigint,
  'Báo cáo M01 cơ sở của học sinh: chỉ có dòng ghi cho cơ sở đó (dòng LT942-3), không cộng dòng ghi cho CS5');
select is((pg_temp.kq_bc('CS1', 'M02_HS_MOI') ->> 'value')::int, 0, 'Báo cáo M02 cơ sở không có dòng: 0');

select * from finish();
rollback;
