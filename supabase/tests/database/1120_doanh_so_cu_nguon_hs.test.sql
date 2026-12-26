-- Mig 1120 (Chat 18:51 26/12, Tester 18:31): doanh số cũ có «Nguồn HS». Hàm nạp nhận cột nguon tuỳ chọn, khớp danh mục Nguồn; báo cáo theo nguồn
-- dùng nguồn của dòng cũ. Bài so TRƯỚC và SAU (đảo hai bản vá báo cáo trong giao dịch): số tiền, tổng, số học sinh mới không đổi, chỉ đổi nhóm
-- nguồn. Dữ liệu giả, môn Toán (Đại số).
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
create function pg_temp.err(p_sql text) returns text language plpgsql security definer as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.warn(p_res jsonb, p_row integer) returns text language sql as
  $$ select string_agg(w ->> 'code', ',') from jsonb_array_elements(p_res -> 'rows') r, jsonb_array_elements(coalesce(r -> 'warnings', '[]')) w
      where (r ->> 'row')::integer = p_row $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1120.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1120.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

create function pg_temp.r(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_dong_cu', 'LT1120-' || p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS1120-1', 'ngay', '2025-09-10',
    'so_tien_dong', '6000000', 'loai', 'MOI', 'mon', 'DAI') || p_over $$;
create function pg_temp.imp(p_rows jsonb, p_dry boolean) returns jsonb language plpgsql as $$
begin return app.import_legacy_revenue(p_rows, p_dry); end $$;
create function pg_temp.src(p_ref text) returns text language sql stable security definer as
  $$ select coalesce(source_code, '(trống)') from app.legacy_revenue where legacy_ref = p_ref $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, hai học sinh CS5, một học sinh CS4.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1120-1","ho_ten":"Phụ huynh giả","sdt":"0901120001","co_so":"CS5"},
 {"row":3,"ma_cu":"PH1120-2","ho_ten":"Phụ huynh giả hai","sdt":"0901120002","co_so":"CS4"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '2', '1120 nền: phụ huynh nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1120-1","ho_ten":"Em Toán Một","ngay_sinh":"2014-01-01","sdt_ph":"0901120001","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1120-2","ho_ten":"Em Toán Hai","ngay_sinh":"2013-01-01","sdt_ph":"0901120001","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1120-4","ho_ten":"Em Toán Bốn","ngay_sinh":"2013-01-01","sdt_ph":"0901120002","co_so":"CS4"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '3', '1120 nền: học sinh nạp được');

-- ================= Hàm nạp nhận cột nguon =================
create temp table kq1 (j jsonb);
grant all on kq1 to authenticated;
insert into kq1 select pg_temp.imp(jsonb_build_array(
  pg_temp.r(2, '{"nguon":"  facebook   ADS "}'),                                       -- tên, khác hoa thường và khoảng trắng
  pg_temp.r(3, '{"hoc_sinh_ma_cu":"HS1120-2","nguon":"GOOGLE_ADS","so_tien_dong":"5000000"}'), -- mã danh mục
  pg_temp.r(4, '{"hoc_sinh_ma_cu":"HS1120-4","co_so":"CS4","nguon":"Hội thảo Toán lạ","so_tien_dong":"3000000"}'), -- không khớp
  pg_temp.r(5, '{"loai":"TAI_TUC","so_tien_dong":"4000000"}'),                          -- không có cột nguon
  pg_temp.r(6, '{"hoc_sinh_ma_cu":"HS1120-2","nguon":"ban giam doc","so_tien_dong":"2000000","ngay":"2025-09-12"}')), -- không dấu
  false);
select is((select j ->> 'tao' from kq1), '5', 'Nạp 5 dòng có và không có cột nguon');
select is((select j ->> 'loi' from kq1), '0', 'Không dòng nào lỗi: nguồn không khớp không làm hỏng dòng');
select is(pg_temp.src('LT1120-2'), 'FACEBOOK_ADS', 'Khớp theo tên nguồn, không phân biệt hoa thường, khoảng trắng thừa');
select is(pg_temp.src('LT1120-3'), 'GOOGLE_ADS', 'Khớp theo mã danh mục');
select is(pg_temp.src('LT1120-6'), 'BAN_GIAM_DOC', 'Khớp theo tên không dấu');
select is(pg_temp.src('LT1120-5'), '(trống)', 'Không có cột nguon thì nguồn trống');
select is(pg_temp.src('LT1120-4'), '(trống)', 'Nguồn không khớp danh mục: để trống, không tự tạo danh mục');
select is((select pg_temp.warn(j, 4) from kq1), 'NGUON_KHONG_KHOP', 'Nguồn không khớp: dòng có cảnh báo NGUON_KHONG_KHOP');
select is((select pg_temp.warn(j, 2) from kq1), null, 'Nguồn khớp: không cảnh báo');
reset role;
select is((select count(*)::int from app.catalog_item where catalog_code = 'SOURCE' and name ilike '%Hội thảo Toán lạ%'), 0,
  'Không sinh mục danh mục Nguồn mới');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Chạy lại.
select is(pg_temp.imp(jsonb_build_array(pg_temp.r(2, '{"nguon":"Facebook Ads"}')), false) ->> 'giu', '1', 'Chạy lại cùng nguồn: GIU');
select is(pg_temp.imp(jsonb_build_array(pg_temp.r(2)), false) ->> 'giu', '1', 'Chạy lại tệp không có cột nguon: GIU, không xoá nguồn');
select is(pg_temp.src('LT1120-2'), 'FACEBOOK_ADS', 'Tệp không có cột nguon: giữ nguồn đã nạp');
select is(pg_temp.imp(jsonb_build_array(pg_temp.r(2, '{"nguon":"Website"}')), true) ->> 'doi', '1', 'Chạy thử đổi nguồn: báo DOI');
select is(pg_temp.src('LT1120-2'), 'FACEBOOK_ADS', 'Chạy thử: không ghi');
select is(pg_temp.imp(jsonb_build_array(pg_temp.r(2, '{"nguon":"Website"}')), false) ->> 'doi', '1', 'Đổi nguồn: DOI');
select is(pg_temp.src('LT1120-2'), 'WEBSITE', 'Đổi nguồn: đã cập nhật');
select is(pg_temp.imp(jsonb_build_array(pg_temp.r(2, '{"nguon":"Facebook Ads"}')), false) ->> 'doi', '1', 'Trả lại nguồn cũ');
-- Khớp nhiều mục: không đoán.
reset role;
select pg_temp.sudo($$insert into app.catalog_item (catalog_code, code, name, sort_order, parent_id, legacy_ref)
  select 'SOURCE', 'BGD_TRUNG_1120', 'Ban giám đốc', 999, parent_id, null from app.catalog_item where catalog_code = 'SOURCE' and code = 'BAN_GIAM_DOC'$$); -- allow-number: thứ tự giả
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.warn(pg_temp.imp(jsonb_build_array(pg_temp.r(7, '{"nguon":"Ban Giám Đốc"}')), false), 7), 'NGUON_KHONG_KHOP',
  'Tên nguồn khớp nhiều mục danh mục: cảnh báo, để trống');
select is(pg_temp.src('LT1120-7'), '(trống)', 'Khớp nhiều mục: nguồn trống');

-- ================= Báo cáo: TRƯỚC và SAU =================
reset role;
create temp table bc (pha text, q text, v jsonb);
create temp table calls (label text, q text);
insert into calls
select format('sales_breakdown %s %s', t, coalesce(b, 'all')),
       format('select app.report_sales_breakdown(%L, %L::date, %L::date, %L::uuid, %L)', t, '2025-09-01', '2025-09-30', pg_temp.cs(b), 'prev')
  from (values ('T1', null::text), ('T2', 'CS5'), ('T2', 'CS4')) v(t, b);
insert into calls
select format('business %s %s %s', s, t, coalesce(b, 'all')),
       format('select app.report_business(%L, %L, %L::date, %L::date, %L::uuid, %L, %L)', t, s, '2025-09-01', '2025-09-30', pg_temp.cs(b), 'prev', false)
  from (values ('T1', null::text), ('T2', 'CS5'), ('T2', 'CS4')) v(t, b) cross join unnest(array['KET_QUA', 'TUYEN_SINH']) s;
grant all on bc, calls to authenticated;
create function pg_temp.chay(p_pha text) returns void language plpgsql as $$
declare c record; v jsonb;
begin
  for c in select * from calls loop
    execute c.q into v;
    insert into bc values (p_pha, c.label, v);
  end loop;
end $$;
-- Đảo hai bản vá báo cáo (thân trước mig 1120).
create function pg_temp.dao() returns void language plpgsql security definer as $$
begin
  execute replace(pg_get_functiondef('app.bckd_orders(date,date,uuid[])'::regprocedure),
    'null::uuid, lr.source_code, lr.amount', 'null::uuid, null::text, lr.amount');
  execute replace(pg_get_functiondef('app.bckd_sale_new_students(date,date,uuid[])'::regprocedure),
    '1, null, e.source_code, null, null, lr.grade_code', '1, null, null, null, null, lr.grade_code');
end $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select pg_temp.chay('sau');
reset role;
select pg_temp.dao();
select ok(position('null::uuid, null::text, lr.amount' in pg_get_functiondef('app.bckd_orders(date,date,uuid[])'::regprocedure)) > 0,
  'Đảo được bản vá bckd_orders (bài so có nghĩa)');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select pg_temp.chay('truoc');
reset role;

create function pg_temp.bc(p_pha text, p_q text) returns jsonb language sql stable as $$ select v from bc where pha = p_pha and q = p_q $$;
create function pg_temp.item(p jsonb, p_dim text, p_key text) returns jsonb language sql as
  $$ select x from jsonb_array_elements(p -> 'dims' -> p_dim) x where (x ->> 'key') is not distinct from p_key $$;
create function pg_temp.tong(p jsonb, p_dim text, p_col text) returns bigint language sql as
  $$ select coalesce(sum((x ->> p_col)::bigint), 0)::bigint from jsonb_array_elements(p -> 'dims' -> p_dim) x $$;

select is((select count(*)::int from bc where pha = 'sau'), (select count(*)::int from bc where pha = 'truoc'), 'Hai pha cùng số lời gọi');
-- Số tiền, tổng, số học sinh mới, mọi chiều trừ nguồn: không đổi.
select is(pg_temp.bc('sau', c.label) -> 'totals', pg_temp.bc('truoc', c.label) -> 'totals', 'Tổng không đổi: ' || c.label)
  from calls c where c.label like 'sales_breakdown%';
select is((pg_temp.bc('sau', c.label) -> 'dims') - 'source', (pg_temp.bc('truoc', c.label) -> 'dims') - 'source',
          'Các chiều khác nguồn không đổi: ' || c.label)
  from calls c where c.label like 'sales_breakdown%';
select is(pg_temp.tong(pg_temp.bc('sau', c.label), 'source', col), pg_temp.tong(pg_temp.bc('truoc', c.label), 'source', col),
          format('Chiều nguồn cộng lại vẫn bằng tổng (%s): %s', col, c.label))
  from calls c cross join unnest(array['new', 'renew', 'renew_out', 'hs']) col where c.label like 'sales_breakdown%';
select is(jsonb_path_query_array(pg_temp.bc('sau', c.label), '$.metrics.*.value'),
          jsonb_path_query_array(pg_temp.bc('truoc', c.label), '$.metrics.*.value'), 'Chỉ số không đổi: ' || c.label)
  from calls c where c.label like 'business%';
select ok(jsonb_array_length(jsonb_path_query_array(pg_temp.bc('sau', 'business KET_QUA T2 CS5'), '$.metrics.*.value ? (@.type() == "number" && @ != 0)')) > 0,
  'Có chỉ số khác 0 ở kỳ thử (so không rỗng)');

-- Nhóm nguồn: SAU có Facebook Ads, Google Ads, Ban Giám Đốc của dòng cũ; TRƯỚC tất cả ở «Chưa ghi».
create temp table cs5 as select pg_temp.bc('sau', 'sales_breakdown T2 CS5') s, pg_temp.bc('truoc', 'sales_breakdown T2 CS5') t;
select is((select pg_temp.item(s, 'source', 'FACEBOOK_ADS') ->> 'new' from cs5), '6000000', 'Sau: Facebook Ads có doanh số mới của dòng cũ');
select is((select pg_temp.item(s, 'source', 'FACEBOOK_ADS') ->> 'hs' from cs5), '1', 'Sau: Facebook Ads có 1 học sinh mới');
select is((select pg_temp.item(s, 'source', 'FACEBOOK_ADS') ->> 'name' from cs5), 'Facebook Ads', 'Sau: tên nguồn theo danh mục');
select is((select (pg_temp.item(s, 'source', 'GOOGLE_ADS') ->> 'new')::bigint + (pg_temp.item(s, 'source', 'BAN_GIAM_DOC') ->> 'new')::bigint from cs5),
  7000000::bigint, 'Sau: Google Ads, Ban Giám Đốc có doanh số mới của dòng cũ (HS1120-2 hai dòng)');
select is((select pg_temp.item(t, 'source', 'FACEBOOK_ADS') from cs5), null, 'Trước: không có nhóm Facebook Ads (dòng cũ không có nguồn)');
select is((select pg_temp.item(s, 'source', null) ->> 'renew' from cs5), (select pg_temp.item(t, 'source', null) ->> 'renew' from cs5),
  'Dòng tái tục không có cột nguon vẫn ở «Chưa ghi»');
select is((select pg_temp.item(pg_temp.bc('sau', 'sales_breakdown T2 CS4'), 'source', null) ->> 'new'),
          (select pg_temp.item(pg_temp.bc('truoc', 'sales_breakdown T2 CS4'), 'source', null) ->> 'new'),
  'CS4: dòng có nguồn không khớp vẫn ở «Chưa ghi»');
-- Biểu đồ doanh số tuyển mới theo nguồn (source_months) cũng nhận nguồn.
select ok((select s -> 'source_months' from cs5)::text like '%FACEBOOK_ADS%', 'Biểu đồ theo nguồn từng tháng có Facebook Ads của dòng cũ');

-- Quyền: không đổi.
select ok(not has_function_privilege('authenticated', 'app.import_legacy_revenue_one(jsonb, boolean)', 'execute'), 'Hàm nạp một dòng không cấp cho người dùng');
select ok(not has_function_privilege('authenticated', 'app.bckd_orders(date, date, uuid[])', 'execute'), 'Hàm con báo cáo không cấp cho người dùng');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is(pg_temp.err($$select pg_temp.imp(jsonb_build_array(pg_temp.r(9, '{"nguon":"Website"}')), false)$$), 'HMT_KHONG_CO_QUYEN',
  'Chặn: không phải Quản trị thì không nạp được (cả khi có cột nguon)');

select * from finish();
rollback;
