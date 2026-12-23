-- Migration 1028: đối từng dòng cơ hội, em đã nối hồ sơ học sinh thì ten_hs, nam_sinh đọc qua hồ sơ (Migrate 10:54 23/12). Dữ liệu giả.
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
create function pg_temp.err(p_sql text) returns text language plpgsql security definer as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Nền: tài khoản, dữ liệu nạp giả =================
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1028.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap1028.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n1028' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'sale5' then 'SALES' else 'ADMIN' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$delete from app.deployment_env$$);
select pg_temp.sudo($$insert into app.deployment_env (env_code) values ('STAGING')$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Cơ hội có hai em: «Em Mười Tám» (năm 2013) và «Em Hai Tám» (năm trống). Sau đó nạp hồ sơ học sinh cho cả hai em.
select is((select app.import_records('CO_HOI', jsonb_build_array(jsonb_build_object('row', 2, 'ma_cu', '0900102801', 'ngay_tao', '2026-09-15',
  'ho_ten_ph', 'Phụ huynh giả 1028', 'sdt_ph', '0900102801', 'danh_sach_em', 'Em Mười Tám; Em Hai Tám', 'nam_sinh', '2013;', 'khoi', '7',
  'nhu_cau', 'Học Toán', 'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5',
  'nguoi_phu_trach', 'sale.cs5.n1028', 'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2')), true, 'co.csv') ->> 'imported'), '1',
  'Nền: cơ hội giả nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1028-1","ho_ten":"Em Mười Tám","ngay_sinh":"2013","sdt_ph":"0900102801","khoi":"7","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1028-2","ho_ten":"Em Hai Tám","ngay_sinh":"2015","sdt_ph":"0900102801","khoi":"5","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Nền: hai học sinh giả nạp được');
select is((select count(*) from app.prospect_student ps join app.opportunity o on o.id = ps.opportunity_id
            where o.legacy_ref = '0900102801' and ps.student_id is not null and ps.full_name is null), 2::bigint,
          'Nền: cả hai em đã nối hồ sơ, ô tạm họ tên bị xoá (như dữ liệu thật vòng 5)');

create temp table fp (j jsonb);
grant all on fp to public;
insert into fp select app.legacy_row_fingerprints('co_hoi', 'CS5', 'muoi-thu-1028-abcdef');
create function pg_temp.h(p_field text, p_canon text) returns boolean language sql stable as $$
  select (r -> 'h' -> p_field) ? app.legacy_hash('muoi-thu-1028-abcdef', p_field, p_canon)
    from fp, jsonb_array_elements(fp.j -> 'rows') r
   where r ->> 'ref' = app.legacy_hash('muoi-thu-1028-abcdef', 'ref', '0900102801') $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Luật ten_hs: em đã nối thì họ tên đọc qua hồ sơ =================
select ok(pg_temp.h('ten_hs', 'em mười tám;em hai tám'), 'Đúng: em đã nối hồ sơ, mã băm tên các em lấy họ tên ở hồ sơ, giữ dấu, theo vị trí');
select ok(not pg_temp.h('ten_hs', ';'), 'Chặn: không còn băm ra tên trống khi em đã nối hồ sơ');
select ok(not pg_temp.h('ten_hs', 'em muoi tam;em hai tam'), 'Chặn khớp sai: tên bỏ dấu không khớp');
-- ================= Luật nam_sinh: nhận chuỗi của file (ô tạm) hoặc chuỗi đọc qua hồ sơ =================
select ok(pg_temp.h('nam_sinh', '2013;2015'), 'Đúng: năm sinh đọc qua hồ sơ khớp');
select ok(pg_temp.h('nam_sinh', ';'), 'Đúng: chuỗi cũ (ô tạm đã xoá) vẫn nhận, không sinh LỆCH giả cho dòng file trống năm');
select ok(not pg_temp.h('nam_sinh', '2014;2015'), 'Chặn khớp sai: năm sinh khác không khớp');
-- ================= Không trả giá trị gốc =================
select is((select count(*) from fp where fp.j::text like '%Mười Tám%' or fp.j::text like '%0900102801%'),
          -- (không dò năm sinh: chuỗi 4 chữ số có thể tình cờ nằm trong mã băm hex)
          0::bigint, 'Đúng: kết quả không chứa tên, SĐT gốc');
-- ================= Quyền giữ như mig 935 =================
select pg_temp.claims(pg_temp.uid('sale5'), 'aal2');
select is(pg_temp.err($$select app.legacy_row_fingerprints('co_hoi', 'CS5', 'muoi-thu-1028-abcdef')$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn: Sale không lấy được mã băm');

select pg_temp.sudo($$delete from app.deployment_env$$);
select * from finish();
rollback;
