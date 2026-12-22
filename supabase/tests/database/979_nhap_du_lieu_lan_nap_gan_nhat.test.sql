-- Migration 979 (QT-L5): lần nạp gần nhất theo loại. Ca đúng và ca bị chặn.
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
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sales1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.last(p_kind text) returns jsonb language sql as $$
  select e from jsonb_array_elements(app.list_import_last()) e where e ->> 'kind' = p_kind $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email, encrypted_password) select id, 'authenticated', 'authenticated', key || '@n979.hoamatoan.invalid', 'băm-giả' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select id, 'Giả ' || key, key || '@n979.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales1', 'SALES')) v(k, role) on v.k = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Khung chung (app.tg_fill_standard_columns) ép created_at = now() khi tạo: trong một giao dịch mọi dòng cùng giờ, lần «mới nhất» thành ngẫu nhiên.
-- Tắt trigger khi dựng (replica) để giữ created_at đặt rõ ở dưới; thật thì mỗi lần nạp một giao dịch nên giờ khác nhau.
set local session_replication_role = replica;
-- Hai lần nạp Phụ huynh (lần sau mới hơn), một lần Lớp.
insert into app.import_log (kind, importer_id, file_name, rows_total, imported_count, duplicate_count, error_count, created_at)
values ('PHU_HUYNH', pg_temp.uid('admin'), 'cu.csv', 10, 8, 1, 1, now() - interval '2 days'),
       ('PHU_HUYNH', pg_temp.uid('admin'), 'moi.csv', 20, 18, 2, 0, now() - interval '1 hour'),
       ('LOP', pg_temp.uid('admin'), 'lop.csv', 5, 5, 0, 0, now() - interval '3 hours');
-- Nạp cả bộ: một lần (run) Học sinh ghi hai lô, mỗi lô một dòng import_log cùng run_id (Tester 21:47).
insert into app.import_run (id, importer_id, file_name, totals)
values ('97900000-0000-4000-8000-000000000001', pg_temp.uid('admin'), 'bo.xlsx', '{"HOC_SINH": 80}');
insert into app.import_log (kind, importer_id, file_name, rows_total, imported_count, duplicate_count, error_count, created_at, run_id)
values ('HOC_SINH', pg_temp.uid('admin'), 'bo.xlsx', 50, 48, 1, 1, now() - interval '20 minutes', '97900000-0000-4000-8000-000000000001'),
       ('HOC_SINH', pg_temp.uid('admin'), 'bo.xlsx', 30, 29, 0, 1, now() - interval '10 minutes', '97900000-0000-4000-8000-000000000001'),
       ('HOC_SINH', pg_temp.uid('admin'), 'cu.csv', 7, 7, 0, 0, now() - interval '5 days', null);

set local session_replication_role = origin;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((pg_temp.last('PHU_HUYNH') ->> 'rows_total')::int, 20, 'Lần nạp gần nhất: lấy lần mới nhất của loại');
select is((pg_temp.last('PHU_HUYNH') ->> 'imported_count')::int, 18, 'Lần nạp gần nhất: số dòng đã nạp của lần mới nhất');
select is(pg_temp.last('PHU_HUYNH') ->> 'importer_name', 'Giả admin', 'Lần nạp gần nhất: tên người nạp');
select is((pg_temp.last('LOP') ->> 'rows_total')::int, 5, 'Lần nạp gần nhất: mỗi loại một dòng riêng');
select ok(not (pg_temp.last('PHU_HUYNH') ? 'file_name'), 'Lần nạp gần nhất: không trả tên tệp');
select is((pg_temp.last('HOC_SINH') ->> 'rows_total')::int, 80, 'Nạp cả bộ hai lô: cộng tổng dòng của mọi lô cùng lần');
select is((pg_temp.last('HOC_SINH') ->> 'imported_count')::int, 77, 'Nạp cả bộ hai lô: cộng số dòng đã nạp');
select is((pg_temp.last('HOC_SINH') ->> 'error_count')::int, 2, 'Nạp cả bộ hai lô: cộng số dòng lỗi');

-- Bị chặn: không có quyền nạp dữ liệu.
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err('select app.list_import_last()'), 'HMT_KHONG_CO_QUYEN', 'Lần nạp gần nhất bị chặn: Sale không xem được');
reset role;
set local role anon;
select is(pg_temp.err('select app.list_import_last()'), '42501', 'Lần nạp gần nhất bị chặn: người chưa đăng nhập không gọi được');
reset role;

select * from finish();
rollback;
