-- Mig 946 (Chat 14:34 22/12): nạp Phụ huynh chỉ trùng theo SĐT 1; nạp Học sinh nối mã cũ vào hồ sơ có sẵn hoặc báo lỗi rõ. Dữ liệu giả.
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
  $$ select app.import_records(p_kind, p_rows, true, 'nap946.csv') $$;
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap946.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap946.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Nền dựng thẳng (như phụ huynh cơ hội tạo trước lượt nạp, chưa có mã cũ):
--   PH-A số chính 0900946001 (phụ huynh cơ hội); em «Em Giả Cơ Hội» 2014 của PH-A, chưa có mã cũ; em «Em Giả Có Mã» 2014 mã cũ HS946-CU.
--   PH-B có số thứ hai 0900946009, tạo TRƯỚC PH-C có số chính 0900946009 (cả hai có sẵn trong dữ liệu).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, phone_2, branch_id)
  select app.issue_person_code('PH'), x.ten, x.sdt, x.sdt2, (select id from app.branch where code = 'CS5')
    from (values ('PH giả A', '0900946001', null), ('PH giả B', '0900946008', '0900946009')) x(ten, sdt, sdt2)$$);
-- PH-C tạo sau PH-B: tắt trigger trong giao dịch thử để giữ created_at muộn hơn.
select pg_temp.sudo($$set local session_replication_role = replica$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id, created_at)
  values (app.issue_person_code('PH'), 'PH giả C', '0900946009', (select id from app.branch where code = 'CS5'), now() + interval '1 second')$$);
select pg_temp.sudo($$set local session_replication_role = origin$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, grade, branch_id, legacy_ref)
  select app.issue_person_code('HS'), p.id, x.ten, 2014, 6, p.branch_id, x.ma
    from app.parent p, (values ('Em Giả Cơ Hội', null), ('Em Giả Có Mã', 'HS946-CU')) x(ten, ma) where p.phone = '0900946001'$$);
create function pg_temp.ph_code(p_phone text) returns text language sql stable security definer as
  $$ select code from app.parent where phone = p_phone order by created_at limit 1 $$;
create function pg_temp.st_of(p_ref text) returns text language sql stable security definer as
  $$ select p.phone from app.student s join app.parent p on p.id = s.parent_id where s.legacy_ref = p_ref $$;
create function pg_temp.n_st(p_name text) returns integer language sql stable security definer as
  $$ select count(*)::int from app.student where full_name = p_name $$;
create function pg_temp.ref_of(p_name text) returns text language sql stable security definer as
  $$ select legacy_ref from app.student where full_name = p_name $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Phụ huynh: chỉ trùng theo SĐT 1 =================
create temp table kq (k text, j jsonb);
grant all on kq to public;
insert into kq select 'PH', pg_temp.imp('PHU_HUYNH', '[
 {"row":2,"ma_cu":"PH946-1","ho_ten":"PH giả Một","sdt":"0900946101","sdt_2":"0900946001","co_so":"CS5"},
 {"row":3,"ma_cu":"PH946-2","ho_ten":"PH giả Hai","sdt":"0900946001","co_so":"CS5"},
 {"row":4,"ma_cu":"PH946-3","ho_ten":"PH giả Ba","sdt":"0900946008","sdt_2":"0900946555","co_so":"CS5"},
 {"row":5,"ma_cu":"PH946-4","ho_ten":"PH giả Bốn","sdt":"0900946009","co_so":"CS5"}]');
select is((select pg_temp.hs(j, 2, 'status') from kq where k = 'PH'), 'HOP_LE',
  'Ca Migrate 14:32: SĐT 1 mới, SĐT 2 trùng phụ huynh có sẵn → vẫn tạo phụ huynh');
select ok((select pg_temp.warn(j, 2) like '%[SDT_2_TRUNG_HO_SO_KHAC]%' from kq where k = 'PH'), 'Kèm cảnh báo SĐT 2 trùng hồ sơ khác');
select ok((select pg_temp.warn(j, 2) like '%' || pg_temp.ph_code('0900946001') || '%' from kq where k = 'PH'), 'Cảnh báo nêu mã hồ sơ có sẵn để gộp sau');
reset role;
select is((select phone_2 from app.parent where phone = '0900946101'), '0900946001', 'Phụ huynh mới giữ SĐT 2 của dòng');
select is((select merged_into_id from app.parent where phone = '0900946001'), null, 'Không gộp ngầm hồ sơ có sẵn');
set local role authenticated;
select is((select pg_temp.hs(j, 3, 'status') from kq where k = 'PH'), 'TRUNG', 'Chặn: SĐT 1 trùng số chính hồ sơ có sẵn thì TRUNG');
select is((select pg_temp.hs(j, 4, 'status') from kq where k = 'PH'), 'TRUNG', 'Chặn: SĐT 1 trùng số chính hồ sơ có sẵn (SĐT 2 lạ) thì TRUNG');
select is((select pg_temp.hs(j, 5, 'status') from kq where k = 'PH'), 'TRUNG', 'Chặn: SĐT 1 trùng số thứ hai của hồ sơ có sẵn thì TRUNG');
select ok((select bool_and(r ->> 'message' is not null) from kq, jsonb_array_elements(j -> 'rows') r where k = 'PH' and r ->> 'status' = 'TRUNG'),
  'Mọi dòng TRUNG có câu lý do trong kết quả');
select is((select jsonb_array_length(j -> 'rows') from kq where k = 'PH'), 4, 'Không dòng nào biến mất khỏi kết quả');

-- ================= Học sinh =================
insert into kq select 'HS', pg_temp.imp('HOC_SINH', '[
 {"row":2,"ma_cu":"HS946-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900946101","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS946-NOI","ho_ten":"em giả  cơ hội","ngay_sinh":"2014-05-05","sdt_ph":"0900946001","khoi":"6","co_so":"CS5"},
 {"row":4,"ma_cu":"HS946-KHAC","ho_ten":"Em Giả Có Mã","ngay_sinh":"2014-05-05","sdt_ph":"0900946001","khoi":"6","co_so":"CS5"},
 {"row":5,"ma_cu":"HS946-C","ho_ten":"Em Giả Của C","ngay_sinh":"2014-01-01","sdt_ph":"0900946009","khoi":"6","co_so":"CS5"}]');
select is((select pg_temp.hs(j, 2, 'status') from kq where k = 'HS'), 'HOP_LE', 'Học sinh của phụ huynh vừa tạo (SĐT 1) nạp được, không Hoãn');
reset role;
select is(pg_temp.st_of('HS946-1'), '0900946101', 'Học sinh gắn đúng phụ huynh SĐT 1, không gắn phụ huynh có SĐT 2 trùng');
select is(pg_temp.st_of('HS946-C'), '0900946009', 'Ưu tiên phụ huynh có số chính đúng SĐT hơn phụ huynh chỉ có số thứ hai trùng (tạo trước)');
set local role authenticated;
select is((select pg_temp.hs(j, 3, 'status') from kq where k = 'HS'), 'TRUNG', 'Trùng (phụ huynh, tên, năm sinh) với hồ sơ chưa có mã cũ: không tạo mới');
select ok((select pg_temp.warn(j, 3) like '%[NOI_HO_SO]%' from kq where k = 'HS'), 'Báo NOI_HO_SO');
reset role;
select is(pg_temp.ref_of('Em Giả Cơ Hội'), 'HS946-NOI', 'Gắn mã cũ của dòng vào hồ sơ có sẵn (ghi danh, doanh số sau tìm ra em)');
select is(pg_temp.n_st('Em Giả Cơ Hội'), 1, 'Không nhân đôi hồ sơ');
set local role authenticated;
select is((select pg_temp.hs(j, 4, 'status') from kq where k = 'HS'), 'LOI', 'Chặn: trùng hồ sơ đã mang mã cũ khác thì LỖI, không trùng êm');
select is((select pg_temp.hs(j, 4, 'error_code') from kq where k = 'HS'), 'HMT_NAP_HS_TRUNG_MA_CU_KHAC', 'Lỗi có mã riêng');
reset role;
select is(pg_temp.ref_of('Em Giả Có Mã'), 'HS946-CU', 'Bị chặn: mã cũ của hồ sơ có sẵn giữ nguyên');
select ok(exists (select from app.import_row_result x where x.kind = 'HOC_SINH' and x.error_code = 'HMT_NAP_HS_TRUNG_MA_CU_KHAC'),
  'Dòng lỗi nằm trong danh sách sai của lượt nạp');
set local role authenticated;
select is((select jsonb_array_length(j -> 'rows') from kq where k = 'HS'), 4, 'Không dòng học sinh nào biến mất khỏi kết quả');

-- Chạy lại: dòng đã nối mã cũ thành trùng mã cũ, không nối lại.
insert into kq select 'HS2', pg_temp.imp('HOC_SINH', '[
 {"row":3,"ma_cu":"HS946-NOI","ho_ten":"Em Giả Cơ Hội","ngay_sinh":"2014-05-05","sdt_ph":"0900946001","khoi":"6","co_so":"CS5"}]');
select is((select pg_temp.hs(j, 3, 'message') from kq where k = 'HS2'), 'Trùng mã cũ, đã có hồ sơ', 'Chạy lại: trùng mã cũ');
reset role;
select is(pg_temp.n_st('Em Giả Cơ Hội'), 1, 'Chạy lại không nhân đôi');

select * from finish();
rollback;
