-- Mig 1066 (Chat 21:03 23/12): nạp Phụ huynh, SĐT 1 trùng phụ huynh do Cơ hội tạo (chưa có mã cũ) thì gắn mã cũ [NOI_HO_SO]. Dữ liệu giả.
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
create function pg_temp.imp(p_kind text, p_rows jsonb) returns jsonb language sql as
  $$ select app.import_records(p_kind, p_rows, true, 'nap1066.csv') $$;
create function pg_temp.hs(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.warn(p_res jsonb, p_row integer) returns text language sql as
  $$ select coalesce(string_agg(w, ' | '), '') from jsonb_array_elements(p_res -> 'rows') r, jsonb_array_elements_text(r -> 'warnings') w
      where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1066.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1066.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Nền dựng thẳng: PH-A 0900106601 chưa có mã cũ (như phụ huynh do lượt nạp Cơ hội tạo), địa chỉ «Nhà A»;
--   PH-B 0900106602 đã có mã cũ PH1066-CU; PH-C số thứ hai 0900106603, chưa có mã cũ.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, phone_2, address, branch_id, legacy_ref)
  select app.issue_person_code('PH'), x.ten, x.sdt, x.sdt2, 'Nhà ' || x.k, (select id from app.branch where code = 'CS5'), x.ma
    from (values ('A', 'PH giả A', '0900106601', null, null), ('B', 'PH giả B', '0900106602', null, 'PH1066-CU'),
                 ('C', 'PH giả C', '0900106699', '0900106603', null)) x(k, ten, sdt, sdt2, ma)$$);
create function pg_temp.ph(p_phone text) returns app.parent language sql stable security definer as
  $$ select p from app.parent p where p.phone = p_phone order by created_at limit 1 $$;
create function pg_temp.n_ph(p_phone text) returns integer language sql stable security definer as
  $$ select count(*)::int from app.parent where phone = p_phone or phone_2 = p_phone $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

create temp table kq (k text, j jsonb);
grant all on kq to public;
insert into kq select 'PH', pg_temp.imp('PHU_HUYNH', '[
 {"row":2,"ma_cu":"PH1066-1","ho_ten":"PH giả A","sdt":"0900106601","dia_chi":"Nhà khác","sdt_2":"0900106688","co_so":"CS5"},
 {"row":3,"ma_cu":"PH1066-2","ho_ten":"PH giả B","sdt":"0900106602","co_so":"CS5"},
 {"row":4,"ma_cu":"PH1066-3","ho_ten":"Tên Khác Hẳn","sdt":"0900106603","co_so":"CS5"}]');

-- Ca đúng: hồ sơ có sẵn chưa có mã cũ.
select is((select pg_temp.hs(j, 2, 'status') from kq where k = 'PH'), 'TRUNG', 'SĐT 1 trùng phụ huynh chưa có mã cũ: không tạo mới');
select ok((select pg_temp.warn(j, 2) like '%[NOI_HO_SO]%' from kq where k = 'PH'), 'Báo NOI_HO_SO');
select is((select pg_temp.hs(j, 2, 'code') from kq where k = 'PH'), (pg_temp.ph('0900106601')).code, 'Kết quả trả mã hồ sơ được nối');
reset role;
select is((pg_temp.ph('0900106601')).legacy_ref, 'PH1066-1', 'Gắn mã cũ của dòng vào phụ huynh có sẵn (đối từng dòng tìm ra phụ huynh)');
select is((pg_temp.ph('0900106601')).full_name, 'PH giả A', 'Không đổi tên hồ sơ có sẵn');
select is((pg_temp.ph('0900106601')).address, 'Nhà A', 'Không đổi địa chỉ hồ sơ có sẵn');
select is((pg_temp.ph('0900106601')).phone_2, null, 'Không thêm SĐT 2 của dòng vào hồ sơ có sẵn');
select is(pg_temp.n_ph('0900106601'), 1, 'Không nhân đôi phụ huynh');
set local role authenticated;
select ok((select pg_temp.warn(j, 2) not like '%[TEN_FILE_KHAC]%' from kq where k = 'PH'), 'Tên trùng thì không cảnh báo tên');

-- Ca đúng, khớp số thứ hai và tên ở file khác: vẫn nối, giữ tên, cảnh báo.
select ok((select pg_temp.warn(j, 4) like '%[NOI_HO_SO]%' from kq where k = 'PH'), 'SĐT 1 trùng số thứ hai của hồ sơ chưa có mã cũ: cũng nối');
select ok((select pg_temp.warn(j, 4) like '%[TEN_FILE_KHAC]%' from kq where k = 'PH'), 'Tên ở file khác: cảnh báo TEN_FILE_KHAC');
reset role;
select is((pg_temp.ph('0900106699')).legacy_ref, 'PH1066-3', 'Hồ sơ khớp số thứ hai nhận mã cũ của dòng');
select is((pg_temp.ph('0900106699')).full_name, 'PH giả C', 'Tên ở file khác: giữ tên đang có');
set local role authenticated;

-- Ca bị chặn: hồ sơ có sẵn đã mang mã cũ khác.
select is((select pg_temp.hs(j, 3, 'status') from kq where k = 'PH'), 'TRUNG', 'Chặn: phụ huynh đã có mã cũ khác thì vẫn TRUNG như cũ');
select ok((select pg_temp.warn(j, 3) not like '%[NOI_HO_SO]%' from kq where k = 'PH'), 'Đã có mã cũ khác: không báo NOI_HO_SO');
reset role;
select is((pg_temp.ph('0900106602')).legacy_ref, 'PH1066-CU', 'Bị chặn: mã cũ của hồ sơ có sẵn giữ nguyên');
set local role authenticated;
select is((select jsonb_array_length(j -> 'rows') from kq where k = 'PH'), 3, 'Không dòng nào biến mất khỏi kết quả');

-- Chạy lại cùng dòng: nay trùng mã cũ, không nối lại.
insert into kq select 'PH2', pg_temp.imp('PHU_HUYNH', '[
 {"row":2,"ma_cu":"PH1066-1","ho_ten":"PH giả A","sdt":"0900106601","co_so":"CS5"}]');
select is((select pg_temp.hs(j, 2, 'message') from kq where k = 'PH2'), 'Trùng mã cũ, đã có hồ sơ', 'Chạy lại: trùng mã cũ');

-- Học sinh nạp sau vẫn tìm ra phụ huynh đã nối.
insert into kq select 'HS', pg_temp.imp('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1066-1","ho_ten":"Em Giả Một Không Sáu","ngay_sinh":"2014-01-01","sdt_ph":"0900106601","khoi":"6","co_so":"CS5"}]');
select is((select pg_temp.hs(j, 2, 'status') from kq where k = 'HS'), 'HOP_LE', 'Học sinh của phụ huynh vừa nối nạp được');

select * from finish();
rollback;
