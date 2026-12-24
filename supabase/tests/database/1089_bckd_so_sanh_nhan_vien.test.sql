-- Mig 1089: màn «So sánh nhân viên», app.report_staff_compare: 4 mục tiêu theo nhân viên, tỉ lệ tái tục theo người phụ trách phiếu,
-- mục tiêu tỉ lệ có trọng số theo phiếu đến lượt, trạng thái, dòng tổng, quyền. Dữ liệu giả năm 2019 (ngoài mọi dữ liệu giả khác).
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
insert into u (key, role, cs) values ('admin', 'ADMIN', 'CS5'), ('sales1', 'SALES', 'CS1'), ('ke', 'ACCOUNTANT', 'CS1'),
                                     ('o1', 'SALES', 'CS5'), ('o2', 'SALES', 'CS5'), ('o3', 'SALES', 'CS5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1089.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1089.hoamatoan.invalid', pg_temp.cs(u.cs), false from u;
insert into app.user_role (user_id, role_code) select id, role from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
grant execute on all functions in schema pg_temp to public;

create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values ('p'), ('s1'), ('s2'), ('s3'), ('s4'), ('s5'), ('s6'), ('L'),
                           ('t1'), ('t2'), ('t3'), ('t4'), ('t5'), ('t6');
grant select on k to authenticated;
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;

-- ================= Dựng dữ liệu (trigger tắt) =================
-- Phiếu tái tục ở CS5, lớp L, đến hạn tháng 8 và 9 năm 2019 (đều đã đóng):
--   o1: t1 chốt (9), t2 mất (9), t3 dừng học (9, không tính), t4 mất (8); o2: t5 chốt (9); t6 chốt (9), chưa ai phụ trách.
set local session_replication_role = replica;
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.id('p'), 'PH1089', 'Phụ huynh giả', '0900108900', pg_temp.cs('CS5'));
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo)
values (pg_temp.id('L'), 'L1089', pg_temp.cs('CS5'), '2627', 'TOAN', 'K06', 'CB', 'S', 'DA_DUYET', 10, '2019-01-01', 40, false);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select id, 'HS1089' || substr(key, 2), pg_temp.id('p'), 'Em ' || key, 2013, pg_temp.cs('CS5') from k where key ~ '^s[0-9]$';
insert into app.upsale_ticket (id, code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, origin_code,
                               lost_reason_code, expected_end_date, closed_at, owner_id)
select pg_temp.id(v.t), 'TT1089-' || v.t, pg_temp.cs('CS5'), pg_temp.id(v.s), pg_temp.id('p'), pg_temp.id('L'), v.stage, v.sub, 'TAY',
       v.lost, v.d::date, v.d::timestamptz, pg_temp.uid(v.o)
  from (values ('t1', 's1', 'L8', 'L8C', null, '2019-09-10', 'o1'),
               ('t2', 's2', 'L5', 'L5A', 'HOC_PHI', '2019-09-12', 'o1'),
               ('t3', 's3', 'L5', 'L5G', 'DUNG_HOC', '2019-09-14', 'o1'),
               ('t4', 's4', 'L5', 'L5A', 'HOC_PHI', '2019-08-14', 'o1'),
               ('t5', 's5', 'L8', 'L8C', null, '2019-09-15', 'o2'),
               ('t6', 's6', 'L8', 'L8C', null, '2019-09-16', null)) as v(t, s, stage, sub, lost, d, o);
-- Mục tiêu (phần nghìn cho tỉ lệ): o1 80% tháng 9, 60% tháng 8, 2 HS mới và 10 triệu DS mới tháng 9; o2 90% tháng 9; o3 chỉ có 70% tháng 9.
insert into app.sales_target (target_month, branch_id, user_id, kind, value)
values ('2019-09-01', pg_temp.cs('CS5'), pg_temp.uid('o1'), 'TI_LE_TAI_TUC', 800), -- allow-number: dữ liệu giả
       ('2019-08-01', pg_temp.cs('CS5'), pg_temp.uid('o1'), 'TI_LE_TAI_TUC', 600), -- allow-number: dữ liệu giả
       ('2019-09-01', pg_temp.cs('CS5'), pg_temp.uid('o1'), 'HS_MOI', 2), -- allow-number: dữ liệu giả
       ('2019-09-01', pg_temp.cs('CS5'), pg_temp.uid('o1'), 'DS_MOI', 10000000), -- allow-number: dữ liệu giả
       ('2019-09-01', pg_temp.cs('CS5'), pg_temp.uid('o2'), 'TI_LE_TAI_TUC', 900), -- allow-number: dữ liệu giả
       ('2019-09-01', pg_temp.cs('CS5'), pg_temp.uid('o3'), 'TI_LE_TAI_TUC', 700); -- allow-number: dữ liệu giả
-- Cỡ mẫu tối thiểu 1 để chấm được trạng thái trên vài phiếu giả.
update app.setting_def set value = '1' where key = 'bc_min_sample';
-- Doanh số lịch sử giả tháng 9 (không có nhân viên): vào dòng tổng, không vào dòng nhân viên nào.
insert into app.legacy_revenue (legacy_ref, branch_id, student_id, revenue_on, amount, sale_kind, grade_code)
values ('LR1089-1', pg_temp.cs('CS5'), pg_temp.id('s1'), '2019-09-10', 5000000, 'MOI', 'K06'); -- allow-number: dữ liệu giả
set local session_replication_role = origin;

create function pg_temp.sc(p_tier text, p_from text, p_to text, p_branch text default null) returns jsonb
  language sql as $$ select app.report_staff_compare(p_tier, p_from::date, p_to::date, pg_temp.cs(p_branch)) $$;
create function pg_temp.srow(p jsonb, p_user text) returns jsonb language sql as $$
  select x from jsonb_array_elements(p -> 'staff') x where (x ->> 'key')::uuid = pg_temp.uid(p_user) $$;

-- ================= Hàm trong: tỉ lệ theo người phụ trách =================
create temp table rs as select * from app.bckd_renew_staff('2019-09-01', '2019-09-30', array[pg_temp.cs('CS5')]);
select is((select due from rs where owner_id = pg_temp.uid('o1')), 2::bigint, '1089: đến lượt của người phụ trách bỏ phiếu dừng học');
select is((select chot from rs where owner_id = pg_temp.uid('o1')), 1::bigint, '1089: đã chốt của người phụ trách');
select is((select due from rs where owner_id is null), 1::bigint, '1089: phiếu chưa ai phụ trách gom một dòng riêng');
select is((select target_pct from rs where owner_id = pg_temp.uid('o1')), 80.0, '1089: mục tiêu tỉ lệ một tháng đổi phần nghìn sang %');
select is((select target_pct from app.bckd_renew_staff('2019-08-01', '2019-09-30', array[pg_temp.cs('CS5')]) where owner_id = pg_temp.uid('o1')),
          73.3, '1089: kỳ hai tháng: mục tiêu trung bình có trọng số theo phiếu đến lượt (60% × 1 + 80% × 2) ÷ 3');
select ok((select target_pct is null from rs where owner_id = pg_temp.uid('o3')), '1089 chặn: không có phiếu đến lượt thì không có mục tiêu tỉ lệ (như dòng tổng của mig 1075)');
-- Cùng cách tính với mig 1075 (Chat 12:30): đến lượt cộng các người phụ trách bằng trọng số của bckd_renew_rate_target.
select is((select sum(due) from rs where owner_id in (pg_temp.uid('o1'), pg_temp.uid('o2'), pg_temp.uid('o3'))),
          (select x.due from app.bckd_renew_rate_target('2019-09-01', '2019-09-30', array[pg_temp.cs('CS5')]) x where x.branch_id is null)::numeric,
          '1089: trọng số khớp app.bckd_renew_rate_target (mig 1075)');

-- Mục tiêu tỉ lệ cơ sở của mig 1075 (hàm trong, đọc trước khi đổi vai).
create temp table rt as select x.target_pct from app.bckd_renew_rate_target('2019-09-01', '2019-09-30', array[pg_temp.cs('CS5')]) x where x.branch_id is null;
grant select on rt to authenticated;
-- Hàm tạm tạo sau lệnh cấp quyền đầu bài: cấp lại cho vai đăng nhập.
grant execute on all functions in schema pg_temp to public;

-- ================= Hàm màn =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
create temp table r9 as select pg_temp.sc('T2', '2019-09-01', '2019-09-30', 'CS5') as j;
select is((select (pg_temp.srow(j, 'o1') ->> 'rate')::numeric from r9), 50.0, '1089: tỉ lệ tái tục = đã chốt ÷ đến lượt (1 ÷ 2)');
select is((select pg_temp.srow(j, 'o1') ->> 'rate_status' from r9), 'XAU', '1089: 50% so mục tiêu 80% (62,5% đạt) là xấu');
select is((select pg_temp.srow(j, 'o2') ->> 'rate_status' from r9), 'TOT', '1089: 100% so mục tiêu 90% là tốt');
select is((select (pg_temp.srow(j, 'o1') ->> 'hs_target')::int from r9), 2, '1089: mục tiêu HS mới của nhân viên');
select is((select (pg_temp.srow(j, 'o1') ->> 'new_target')::bigint from r9), 10000000::bigint, '1089: mục tiêu DS mới của nhân viên');
select ok((select pg_temp.srow(j, 'o1') -> 'renew_target' = 'null'::jsonb from r9), '1089: chưa đặt mục tiêu DS tái tục thì null');
select ok((select pg_temp.srow(j, 'o3') -> 'rate' = 'null'::jsonb and pg_temp.srow(j, 'o3') -> 'rate_status' = 'null'::jsonb from r9),
          '1089 chặn: không có phiếu đến lượt thì không có tỉ lệ, không chấm trạng thái');
select ok((select pg_temp.srow(j, 'sales1') is null from r9), '1089 chặn: nhân viên cơ sở khác không vào bảng');
-- Dòng tổng: cả cơ sở, kể cả phiếu chưa ai phụ trách và doanh số không có nhân viên.
select is((select (j -> 'total' ->> 'rate_due')::int from r9), 4, '1089: dòng tổng đến lượt gồm cả phiếu chưa ai phụ trách');
select is((select (j -> 'total' ->> 'rate')::numeric from r9), 75.0, '1089: dòng tổng tỉ lệ 3 ÷ 4');
select is((select (j -> 'total' ->> 'rate_target')::numeric from r9),
          (select target_pct from rt),
          '1089: mục tiêu tỉ lệ dòng tổng lấy app.bckd_renew_rate_target');
select is((select (j -> 'total' ->> 'new')::bigint from r9),
          (select (app.report_sales_breakdown('T2', '2019-09-01', '2019-09-30', pg_temp.cs('CS5')) -> 'totals' ->> 'new')::bigint),
          '1089: DS mới dòng tổng khớp màn Doanh số, HS mới (mig 1076)');
select is((select (j -> 'total' ->> 'hs')::int from r9),
          (select (app.report_sales_breakdown('T2', '2019-09-01', '2019-09-30', pg_temp.cs('CS5')) -> 'totals' ->> 'hs')::int),
          '1089: HS mới dòng tổng khớp màn Doanh số, HS mới');
select is((select (j -> 'total' ->> 'hs_target')::int from r9), 2, '1089: mục tiêu dòng tổng cộng mọi nhân viên');
select is((select (j -> 'meta' ->> 'days_total')::int from r9), 30, '1089: meta có số ngày của kỳ');
-- Tổng quan công ty: chạy được, phạm vi gồm CS5 nên có dòng o1.
select ok((select pg_temp.srow(pg_temp.sc('T1', '2019-09-01', '2019-09-30'), 'o1') is not null), '1089: Tổng quan công ty có dòng nhân viên');

-- Quyền và lỗi đầu vào.
select is(pg_temp.err($$select pg_temp.sc('T2', '2019-09-30', '2019-09-01', 'CS5')$$), 'HMT_BAO_CAO_KHOANG_NGAY_SAI', '1089 chặn: ngày đến trước ngày từ');
select is(pg_temp.err($$select pg_temp.sc('T2', '2019-09-01', '2019-09-30')$$), 'HMT_BAO_CAO_THIEU_CO_SO', '1089 chặn: Chi tiết cơ sở không chọn cơ sở');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select pg_temp.sc('T2', '2019-09-01', '2019-09-30', 'CS1')$$), 'KHONG_LOI', '1089: nhân viên tuyển sinh xem cơ sở của mình');
select is(pg_temp.err($$select pg_temp.sc('T2', '2019-09-01', '2019-09-30', 'CS5')$$), 'HMT_KHONG_CO_QUYEN', '1089 chặn: nhân viên xem cơ sở khác');
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select is(pg_temp.err($$select pg_temp.sc('T2', '2019-09-01', '2019-09-30', 'CS1')$$), 'HMT_KHONG_CO_QUYEN', '1089 chặn: Kế toán không có quyền Báo cáo Kinh doanh');
reset role;
select ok(not has_function_privilege('authenticated', 'app.bckd_renew_staff(date, date, uuid[])', 'execute'), '1089 chặn: hàm trong không cấp cho người dùng');
select ok(not has_function_privilege('authenticated', 'app.bckd_staff_compare_body(date, date, uuid[])', 'execute'), '1089 chặn: thân hàm không cấp cho người dùng');
select ok(has_function_privilege('authenticated', 'app.report_staff_compare(text, date, date, uuid)', 'execute'), '1089: hàm màn cấp cho người đăng nhập');

select * from finish();
rollback;
