-- CHUNG-11 Tìm toàn hệ thống (mig 1050): dòng phụ của Lớp, Đơn hàng, Phiếu thu là tên trạng thái trong danh mục, không phải mã; SĐT gõ có dấu cách vẫn tìm ra. Dữ liệu giả.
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@tk.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@tk.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
  select 'LOPTIM1050', b.id, '2627', 'TOAN', 'K09', 'CB', 'A', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 10 from app.branch b where b.code = 'CS5'$$);
select pg_temp.sudo($$update app.class set status_code = 'DA_DUYET' where code = 'LOPTIM1050'$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHTK1050', 'Phụ huynh Tìm Số 1050', '0900105001', (select id from app.branch where code = 'CS5'))$$);
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Lớp đã duyệt: dòng phụ là tên trong danh mục CLASS_STATUS, không phải «DA_DUYET».
select is((select subtitle from app.search_records('loptimsomig') where entity_type = 'CLASS'),
          (select name from app.catalog_item where catalog_code = 'CLASS_STATUS' and code = 'DA_DUYET'),
          'Tìm kiếm: lớp hiện tên trạng thái trong danh mục');
select isnt((select subtitle from app.search_records('loptimsomig') where entity_type = 'CLASS'), 'DA_DUYET',
            'Tìm kiếm: lớp không hiện mã trạng thái «DA_DUYET»');

-- Đơn hàng, phiếu thu: thân hàm lấy tên từ danh mục ORDER_STATUS, RECEIPT_STATUS, không trả thẳng mã.
select ok(pg_get_functiondef('app.search_records(text)'::regprocedure) like '%''ORDER_STATUS''%'
          and pg_get_functiondef('app.search_records(text)'::regprocedure) not like '%p.full_name, d.status_code, d.code%',
          'Tìm kiếm: đơn hàng hiện tên trạng thái trong danh mục ORDER_STATUS');
select ok(pg_get_functiondef('app.search_records(text)'::regprocedure) like '%''RECEIPT_STATUS''%'
          and pg_get_functiondef('app.search_records(text)'::regprocedure) not like '%p.full_name, r.status_code, r.code%',
          'Tìm kiếm: phiếu thu hiện tên trạng thái trong danh mục RECEIPT_STATUS');

-- Chat 15:12: gõ SĐT có dấu cách, chấm, gạch vẫn ra phụ huynh (như danh sách Học sinh, mig 1007).
select is((select title from app.search_records('0900 105 001') where entity_type = 'PARENT'), 'Phụ huynh Tìm Số 1050',
          'Tìm kiếm: SĐT có dấu cách vẫn ra phụ huynh');
select is((select title from app.search_records('0900.105.001') where entity_type = 'PARENT'), 'Phụ huynh Tìm Số 1050',
          'Tìm kiếm: SĐT có dấu chấm vẫn ra phụ huynh');
select is((select title from app.search_records('0900105001') where entity_type = 'PARENT'), 'Phụ huynh Tìm Số 1050',
          'Tìm kiếm: SĐT viết liền vẫn ra phụ huynh');
select is((select title from app.search_records('+84 900 105 001') where entity_type = 'PARENT'), 'Phụ huynh Tìm Số 1050',
          'Tìm kiếm: SĐT viết +84 có dấu cách vẫn ra phụ huynh');
-- Ra soát: dãy số không phải SĐT («2026 2027») không bị dính thành một số.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHTK1050B', 'Phụ huynh Năm 2026 2027', '0900105002', (select id from app.branch where code = 'CS5'))$$);
select is((select title from app.search_records('2026 2027') where entity_type = 'PARENT'), 'Phụ huynh Năm 2026 2027',
          'Tìm kiếm: dãy số không phải SĐT vẫn tìm theo chữ như cũ');
-- Chữ không phải số điện thoại vẫn tìm như cũ (bỏ dấu, giữ dấu cách).
select is((select title from app.search_records('phu huynh tim so 1050') where entity_type = 'PARENT'), 'Phụ huynh Tìm Số 1050',
          'Tìm kiếm: chữ thường vẫn tìm không dấu như cũ');

-- Mig 1012 vẫn giữ: lớp khớp qua app.search_match_class_ids (R-GV-13).
select ok(pg_get_functiondef('app.search_records(text)'::regprocedure) like '%app.search_match_class_ids(v_q)%',
          'Tìm kiếm: giữ phần vá R-GV-13 của mig 1012');

select * from finish();
rollback;
