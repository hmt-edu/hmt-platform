-- Mig 1076 (Chat 09:39 24/12, BC-4, BC-7, BC-8): app.report_sales_breakdown, doanh số và học sinh mới theo nguồn, kênh, chiến dịch,
-- nhân viên, khối, loại đơn; nhóm «Chưa ghi»; mỗi chiều cộng bằng tổng; kỳ so sánh; tham số số tháng của biểu đồ theo nguồn.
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
create function pg_temp.err(p_sql text) returns text language plpgsql security definer as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable as $$ select id from app.branch where code = p_code $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid(), role text not null, cs text not null);
insert into u (key, role, cs) values ('admin', 'ADMIN', 'CS5'), ('sales1', 'SALES', 'CS1'), ('ke', 'ACCOUNTANT', 'CS1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1076.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1076.hoamatoan.invalid', pg_temp.cs(u.cs), false from u;
insert into app.user_role (user_id, role_code) select id, role from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
grant execute on all functions in schema pg_temp to public;

-- Nền: một phụ huynh, hai học sinh giả ở CS5 (nạp như mig 934).
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1076-1","ho_ten":"Phụ huynh giả","sdt":"0900107601","co_so":"CS5"}]'::jsonb,
                                     true, 'ph.csv') ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1076-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900107601","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1076-2","ho_ten":"Em Giả Hai","ngay_sinh":"2012-01-01","sdt_ph":"0900107601","khoi":"8","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');
reset role;

-- Doanh số lịch sử giả, năm 2019 (ngoài mọi dữ liệu giả khác): tháng 9 là kỳ xem, tháng 8 là kỳ so sánh (kỳ trước).
-- Em 1: hai dòng Mới (một học sinh mới); em 2: một dòng Tái tục tháng 9 và một dòng Mới tháng 8 (không có khối).
insert into app.legacy_revenue (legacy_ref, branch_id, student_id, revenue_on, amount, sale_kind, grade_code)
select v.ref, pg_temp.cs('CS5'), (select s.id from app.student s where s.legacy_ref = v.hs), v.d::date, v.amt, v.kind, v.grade
  from (values ('LR1076-1', 'HS1076-1', '2019-09-10', 6000000, 'MOI', 'K06'), -- allow-number: dữ liệu giả
               ('LR1076-2', 'HS1076-1', '2019-09-11', 2000000, 'MOI', 'K06'), -- allow-number: dữ liệu giả
               ('LR1076-3', 'HS1076-2', '2019-09-12', 3000000, 'TAI_TUC', 'K08'), -- allow-number: dữ liệu giả
               ('LR1076-4', 'HS1076-2', '2019-08-15', 1000000, 'MOI', null)) as v(ref, hs, d, amt, kind, grade); -- allow-number: dữ liệu giả
select is((select count(*)::int from app.legacy_revenue where legacy_ref like 'LR1076-%'), 4, 'Có 4 dòng doanh số lịch sử giả');

create function pg_temp.sb(p_tier text, p_from text, p_to text, p_branch text default null, p_cmp text default 'prev') returns jsonb
  language sql as $$ select app.report_sales_breakdown(p_tier, p_from::date, p_to::date, pg_temp.cs(p_branch), p_cmp) $$;
create function pg_temp.item(p jsonb, p_dim text, p_key text) returns jsonb language sql as $$
  select x from jsonb_array_elements(p -> 'dims' -> p_dim) x where (x ->> 'key') is not distinct from p_key $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
create temp table r9 as select pg_temp.sb('T2', '2019-09-01', '2019-09-30', 'CS5') as j;

-- ================= Tổng và kỳ so sánh =================
select is((select j -> 'totals' from r9),
          '{"new":8000000,"renew":3000000,"renew_out":0,"hs":1,"cmp_new":1000000,"cmp_renew":0,"cmp_renew_out":0,"cmp_hs":1}'::jsonb,
          'Tổng kỳ: DS Mới, DS Tái tục, HS mới (một em hai dòng Mới chỉ đếm một), và số kỳ trước');
select is((select j -> 'meta' ->> 'cmp_from' from r9), '2019-08-01', 'Kỳ so sánh là tháng trước');

-- ================= Nhóm «Chưa ghi» =================
select is((select pg_temp.item(j, 'staff', null) from r9),
          '{"key":null,"name":null,"unset":true,"new":8000000,"renew":3000000,"renew_out":0,"hs":1,"cmp_new":1000000,"cmp_renew":0,"cmp_renew_out":0,"cmp_hs":1}'::jsonb,
          'Doanh số lịch sử không có nhân viên: vào nhóm «Chưa ghi» của chiều nhân viên');
select is((select jsonb_array_length(j -> 'dims' -> 'source') from r9), 1, 'Chiều nguồn: chỉ một nhóm «Chưa ghi» khi không có đơn hệ thống');
select ok((select (pg_temp.item(j, 'source', null) ->> 'unset')::boolean from r9), 'Chiều nguồn: nhóm trống có unset = true');
select ok((select (pg_temp.item(j, 'channel', null) ->> 'new')::bigint = 8000000 and (pg_temp.item(j, 'campaign', null) ->> 'hs')::int = 1 from r9), -- allow-number: dữ liệu giả
          'Chiều kênh, chiến dịch: doanh số lịch sử vào «Chưa ghi»');

-- ================= Khối =================
select is((select (pg_temp.item(j, 'grade', 'K06') ->> 'new')::bigint from r9), 8000000::bigint, 'Khối của dòng lịch sử: K06 có DS Mới của em 1'); -- allow-number: dữ liệu giả
select is((select (pg_temp.item(j, 'grade', 'K06') ->> 'hs')::int from r9), 1, 'Khối K06: một học sinh mới');
select is((select (pg_temp.item(j, 'grade', 'K08') ->> 'renew')::bigint from r9), 3000000::bigint, 'Khối K08: DS Tái tục của em 2'); -- allow-number: dữ liệu giả
select is((select (pg_temp.item(j, 'grade', null) ->> 'cmp_new')::bigint from r9), 1000000::bigint, -- allow-number: dữ liệu giả
          'Kỳ so sánh: dòng không có khối vào «Chưa ghi» của chiều khối');
select is((select (pg_temp.item(j, 'grade', null) ->> 'new')::bigint from r9), 0::bigint, 'Nhóm có ở kỳ so sánh mà không có ở kỳ này: số kỳ này là 0');

-- ================= Loại đơn =================
select is((select (pg_temp.item(j, 'kind', 'MOI') ->> 'new')::bigint from r9), 8000000::bigint, 'Loại đơn Mới'); -- allow-number: dữ liệu giả
select is((select (pg_temp.item(j, 'kind', 'TAI_TUC') ->> 'renew')::bigint from r9), 3000000::bigint, 'Loại đơn Tái tục'); -- allow-number: dữ liệu giả

-- ================= Biểu đồ theo nguồn: số tháng theo tham số =================
select is((select jsonb_array_length(j -> 'source_months') from r9), app.get_setting_int('bc_source_trend_months'),
          'Số tháng của biểu đồ theo nguồn = tham số bc_source_trend_months');
select is((select j -> 'source_months' -> -1 from r9), '{"month":"2019-09-01","items":[{"key":null,"unset":true,"value":8000000}]}'::jsonb,
          'Tháng cuối là tháng của ngày cuối kỳ, chỉ đơn Mới');
reset role;
update app.setting_def set value = '3' where key = 'bc_source_trend_months';
set local role authenticated;
select is(jsonb_array_length(pg_temp.sb('T2', '2019-09-01', '2019-09-30', 'CS5') -> 'source_months'), 3, 'Đổi tham số thành 3 thì biểu đồ còn 3 tháng'); -- allow-number: giá trị tham số thử
select is(pg_temp.sb('T2', '2019-09-01', '2019-09-30', 'CS5') -> 'source_months' -> 0 ->> 'month', '2019-07-01', 'Ba tháng tính lùi từ tháng 9');

-- ================= Mỗi chiều cộng bằng tổng, tổng khớp thẻ Doanh số, HS mới (dữ liệu giả của seed, cả hệ thống) =================
create temp table rt as select pg_temp.sb('T1', '2019-01-01', ((now() at time zone 'Asia/Ho_Chi_Minh')::date + 31)::text) as j; -- allow-number: một tháng sau hôm nay
create function pg_temp.dim_sum(p_dim text, p_col text) returns bigint language sql as $$
  select coalesce(sum((x ->> p_col)::bigint), 0)::bigint from rt, jsonb_array_elements(rt.j -> 'dims' -> p_dim) x $$;
grant execute on all functions in schema pg_temp to public;
select is((select count(*)::int from unnest(array['source', 'channel', 'campaign', 'staff', 'grade', 'kind']) d, unnest(array['new', 'renew', 'renew_out', 'hs']) c
            where pg_temp.dim_sum(d, c) <> (select (rt.j -> 'totals' ->> c)::bigint from rt)), 0,
          'Mọi chiều (nguồn, kênh, chiến dịch, nhân viên, khối, loại đơn) cộng lại bằng đúng tổng DS Mới, Tái tục, Tái tục ngoài, HS mới');
select is((select count(*)::int from unnest(array['source', 'channel', 'campaign', 'staff', 'grade', 'kind']) d, unnest(array['cmp_new', 'cmp_hs']) c
            where pg_temp.dim_sum(d, c) <> (select (rt.j -> 'totals' ->> c)::bigint from rt)), 0, 'Kỳ so sánh: mọi chiều cũng cộng bằng tổng');
reset role;
select is((select jsonb_build_object('new', sum(k.rev_new), 'renew', sum(k.rev_renew), 'renew_out', sum(k.rev_out), 'hs', sum(k.hs_new))
             from rt, app.bckd_kq_raw('2019-01-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date + 31, -- allow-number: một tháng sau hôm nay
                                      array(select (b #>> '{}')::uuid from jsonb_array_elements(rt.j -> 'meta' -> 'branches') b)) k),
          (select (rt.j -> 'totals') - 'cmp_new' - 'cmp_renew' - 'cmp_renew_out' - 'cmp_hs' from rt),
          'Tổng khớp thẻ Doanh số, HS mới (app.bckd_kq_raw) cùng kỳ, cùng cơ sở');
select ok((select jsonb_typeof(j -> 'source_close') = 'array' and jsonb_typeof(j -> 'staff_test') = 'array' from rt),
          'Có bảng «Nguồn nào ra tiền» và tỉ lệ chốt sau test theo nhân viên');
select is((select coalesce(sum((x ->> 'tested')::int), 0)::int from rt, jsonb_array_elements(rt.j -> 'staff_test') x)
            <= (select count(*)::int from rt, app.bckd_tested('2019-01-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date + 31, -- allow-number: một tháng sau hôm nay
                                                              array(select (b #>> '{}')::uuid from jsonb_array_elements(rt.j -> 'meta' -> 'branches') b))),
          true, 'HS đã test theo nhân viên không vượt số HS đã test của chỉ số 7');

-- ================= Cơ hội đang giữ (Chat 10:39, Q-148) =================
select is((select coalesce(sum((x ->> 'open')::int), 0)::int from rt, jsonb_array_elements(rt.j -> 'staff_open') x),
          (select count(*)::int from app.opportunity o
            where o.record_status = 'DANG_DUNG' and o.care_status = 'active' and o.stage_code <> 'L8' and not o.is_demo
              and o.branch_id in (select (b #>> '{}')::uuid from rt, jsonb_array_elements(rt.j -> 'meta' -> 'branches') b)),
          'Cơ hội đang giữ: đếm cơ hội đang chăm sóc, chưa ở L8, của các cơ sở trong báo cáo');
create temp table mat as
  with x as (update app.opportunity set care_status = 'lost'
              where id = (select o.id from app.opportunity o where o.care_status = 'active' and o.stage_code <> 'L8'
                            and o.record_status = 'DANG_DUNG' and not o.is_demo
                            and o.branch_id in (select (b #>> '{}')::uuid from rt, jsonb_array_elements(rt.j -> 'meta' -> 'branches') b)
                          order by o.id limit 1)
             returning id)
  select count(*)::int as n from x;
select is((select coalesce(sum((x ->> 'open')::int), 0)::int
             from jsonb_array_elements(app.report_sales_breakdown('T1', '2019-01-01', '2019-01-31') -> 'staff_open') x),
          (select coalesce(sum((x ->> 'open')::int), 0)::int from rt, jsonb_array_elements(rt.j -> 'staff_open') x) - (select n from mat),
          'Cơ hội chuyển sang mất (care_status lost) thì không còn tính là đang giữ');

-- ================= Quyền và lỗi đầu vào =================
select ok(has_function_privilege('authenticated', 'app.report_sales_breakdown(text, date, date, uuid, text)', 'execute'), 'Hàm màn cấp cho người dùng');
select ok(not has_function_privilege('authenticated', 'app.bckd_sale_dims(date, date, uuid[])', 'execute'), 'Chặn: hàm con theo chiều không cấp cho người dùng');
select ok(not has_function_privilege('anon', 'app.report_sales_breakdown(text, date, date, uuid, text)', 'execute'), 'Chặn: khách chưa đăng nhập');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select pg_temp.sb('T2', '2019-09-01', '2019-09-30', 'CS1')$$), 'KHONG_LOI', 'Nhân viên tuyển sinh xem Chi tiết cơ sở của mình');
select is(pg_temp.err($$select pg_temp.sb('T2', '2019-09-01', '2019-09-30', 'CS5')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: nhân viên xem Chi tiết cơ sở khác');
select is(pg_temp.err($$select pg_temp.sb('T1', '2019-09-01', '2019-09-30')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: nhân viên xem Tổng quan công ty');
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select is(pg_temp.err($$select pg_temp.sb('T2', '2019-09-01', '2019-09-30', 'CS1')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: Kế toán không có quyền Báo cáo Kinh doanh');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err($$select pg_temp.sb('T2', '2019-09-01', '2019-09-30')$$), 'HMT_BAO_CAO_THIEU_CO_SO', 'Chặn: Chi tiết cơ sở không chọn cơ sở');
select is(pg_temp.err($$select pg_temp.sb('T2', '2019-09-30', '2019-09-01', 'CS5')$$), 'HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Chặn: ngày đến trước ngày từ');
select is(pg_temp.err($$select pg_temp.sb('T2', '2019-09-01', '2019-09-30', 'CS5', 'xyz')$$), 'HMT_BAO_CAO_SO_SANH_SAI', 'Chặn: kiểu so sánh lạ');
select is(pg_temp.sb('T2', '2019-09-01', '2019-09-30', 'CS5', 'yoy') -> 'meta' ->> 'cmp_from', '2018-09-01', 'So cùng kỳ năm trước');

select * from finish();
rollback;
