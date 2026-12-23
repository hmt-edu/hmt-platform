-- Migration 1044: nạp cơ hội giữ nhóm con L5, L6 của file khi chưa có phiếu test (Q-149 đọc lại, Chat 13:46 23/12/2026). Dữ liệu giả.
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
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.opp(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', '09010000' || lpad(p_n::text, 2, '0'), 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', '09010000' || lpad(p_n::text, 2, '0'), 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n1044',
    'giai_doan', 'L5') || p_over $$;
create function pg_temp.pt(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', 'PT1044-' || p_n, 'sdt_ph', '09010000' || lpad(p_n::text, 2, '0'),
    'ngay_test', '2026-09-14', 'gio_test', '17:30', 'ho_ten_hs', 'Em Một', 'khoi', '7', 'diem', '7,5', 'trang_thai_phieu', 'Hoàn thành') || p_over $$;
create function pg_temp.sub(p_n integer) returns text language sql security definer as
  $$ select stage_code || '/' || coalesce(substage_code, '-') from app.opportunity where legacy_ref = '09010000' || lpad(p_n::text, 2, '0') $$;
create function pg_temp.note(p_n integer) returns text language sql security definer as
  $$ select string_agg(n.body, ' | ') from app.note n join app.opportunity o on o.id = n.entity_id
      where n.entity_type = 'OPPORTUNITY' and o.legacy_ref = '09010000' || lpad(p_n::text, 2, '0') $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1044.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap1044.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n1044' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Cơ hội =================
create temp table co (j jsonb);
grant all on co to public;
insert into co select app.import_records('CO_HOI', jsonb_build_array(
  pg_temp.opp(1, '{"nhom_con":"L5M"}'),
  pg_temp.opp(2, '{"giai_doan":"L6","nhom_con":"L6A"}'),
  pg_temp.opp(3, '{"nhom_con":"L6A"}'),
  pg_temp.opp(4),
  pg_temp.opp(5, '{"giai_doan":"L8","nhom_con":"L8C"}'),
  pg_temp.opp(6, '{"giai_doan":"L6","nhom_con":"L6A"}'),
  pg_temp.opp(7, '{"giai_doan":"L6"}')), true, 'co.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from co), '7/0', 'Cơ hội: cả 7 dòng nạp được');

select is(pg_temp.sub(1), 'L5/L5M', 'Giữ nhóm con: L5 chưa có phiếu test giữ L5M «Huỷ test» của file, không thành L5A');
select is(pg_temp.sub(2), 'L6/L6A', 'Giữ nhóm con: L6 chưa có phiếu test giữ L6A của file, không thành L6B');
select ok(coalesce(pg_temp.note(1), '') not like '%Nhóm con cũ%', 'Giữ nhóm con: không ghi «Nhóm con cũ» khi đã giữ');
select is(pg_temp.sub(3), 'L5/L5A', 'Không giữ: mã nhóm con không thuộc giai đoạn L5 thì hệ thống tính như cũ (L5A)');
select ok(pg_temp.note(3) like '%Nhóm con cũ: L6A%', 'Không giữ: mã sai thì chữ cũ vào ghi chú, dòng vẫn nạp');
select is(pg_temp.sub(4), 'L5/L5A', 'Không giữ: file trống nhóm con thì hệ thống tính như cũ (L5A)');
select is(pg_temp.sub(7), 'L6/L6B', 'Không giữ: L6 trống nhóm con, chưa có phiếu thì như cũ (L6B)');
select is(pg_temp.sub(5), 'L8/L8A', 'L8 không đổi: nhóm con theo tiến độ đơn (mig 789), không nhận L8C của file');

-- ================= Học sinh nền cho phiếu, rồi Phiếu test =================
select is((select app.import_records('HOC_SINH', jsonb_build_array(
  jsonb_build_object('row', 2, 'ma_cu', 'HS1044-6', 'ho_ten', 'Em Một', 'ngay_sinh', '2013-01-01', 'sdt_ph', '0901000006', 'khoi', '7', 'co_so', 'CS5')),
  true, 'hs.csv') ->> 'imported'), '1', 'Học sinh nền nạp được');
select is((select app.import_training_records('PHIEU_TEST', jsonb_build_array(pg_temp.pt(6)), true, 'pt.csv') ->> 'imported'), '1',
          'Phiếu test hoàn thành nạp được');
select is(pg_temp.sub(6), 'L6/L6B', 'Có phiếu thật: nạp phiếu Hoàn thành sau thì tính lại như luật cũ (L6A của file thành L6B)');

-- ================= Gọi lại hàm nhóm con của lượt nạp; thao tác thật không đổi =================
reset role;
select app.import_opp_refresh_substage((select id from app.opportunity where legacy_ref = '0901000002'));
select is(pg_temp.sub(2), 'L6/L6A', 'Giữ nhóm con: gọi lại hàm nhóm con của lượt nạp khi chưa có phiếu thì vẫn L6A');
select is((select app.opp_keep_substage_without_test(id) from app.opportunity where legacy_ref = '0901000006'), false,
          'Không giữ: cơ hội đã có phiếu test thì tính theo phiếu');
select is((select app.opp_keep_substage_without_test(id) from app.opportunity where legacy_ref = '0901000001'), true,
          'Giữ: L5 chưa có phiếu, đang có nhóm con');
select app.refresh_opportunity_l5_substage((select id from app.opportunity where legacy_ref = '0901000001'));
select is(pg_temp.sub(1), 'L5/L5A', 'Thao tác thật (tính lại L5 như khi gộp trùng) vẫn theo luật 08/12, không bị luật giữ của lượt nạp chặn');
set local role authenticated;
select is(pg_temp.err($$select app.opp_keep_substage_without_test(gen_random_uuid())$$), '42501', 'Người dùng không gọi thẳng app.opp_keep_substage_without_test');

select * from finish();
rollback;
