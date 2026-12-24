-- Mig 1086 (Q-183): ngưỡng giờ nhắc tái tục theo loại lớp và khối; mặc định lớp riêng 10, lớp chung 15, lớp chung khối cao 20;
-- ghi đè theo cơ sở; Sắp hết giờ, cổng Phụ huynh đọc theo lớp; không hàm nào còn đọc tham số cũ. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.cs(p_code text) returns uuid language sql stable as $$ select id from app.branch where code = p_code $$;
create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values ('p'), ('LR'), ('CB5'), ('CB9'), ('s1'), ('s2'), ('s3'), ('e1'), ('e2'), ('e3');
create function pg_temp.k(p_key text) returns uuid language sql stable as $$ select id from k where key = p_key $$;

-- Mặc định.
select is(app.renew_hours_threshold(pg_temp.cs('CS1'), 'LR', 'K10'), 10::numeric, '1086: lớp riêng 10 giờ (mọi khối)');
select is(app.renew_hours_threshold(pg_temp.cs('CS1'), 'CB', 'K05'), 15::numeric, '1086: lớp chung khối thấp 15 giờ');
select is(app.renew_hours_threshold(pg_temp.cs('CS1'), 'NC', 'K09'), 20::numeric, '1086: lớp chung khối 8–12 là 20 giờ');
select is(app.renew_hours_threshold(pg_temp.cs('CS1'), 'CB', null), 15::numeric, '1086: lớp chưa có khối dùng ngưỡng lớp chung');

-- Ghi đè theo cơ sở: chỉ cơ sở đó đổi.
insert into app.setting_branch (setting_key, branch_id, value) values
  ('renew_hours_group_low', pg_temp.cs('CS2'), '12'),
  ('renew_group_high_grades', pg_temp.cs('CS2'), 'K12, K11');
select is(app.renew_hours_threshold(pg_temp.cs('CS2'), 'CB', 'K05'), 12::numeric, '1086: ghi đè ngưỡng lớp chung theo cơ sở');
select is(app.renew_hours_threshold(pg_temp.cs('CS2'), 'CB', 'K09'), 12::numeric, '1086: cơ sở đổi danh sách khối cao thì khối 9 thành khối thấp');
select is(app.renew_hours_threshold(pg_temp.cs('CS2'), 'CB', 'K11'), 20::numeric, '1086: danh sách khối cao bỏ khoảng trắng');
select is(app.renew_hours_threshold(pg_temp.cs('CS1'), 'CB', 'K05'), 15::numeric, '1086: cơ sở khác giữ giá trị chung');

-- Sắp hết giờ theo lớp: 18 giờ còn, không lịch (không có ngày hết dự kiến), hạn gói còn xa.
--   lớp riêng (10): không gắn; lớp chung khối 5 (15): không gắn; lớp chung khối 9 (20): gắn Sắp hết giờ.
set local session_replication_role = replica;
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.k('p'), 'PH1086', 'Phụ huynh giả 1086', '0900108600', pg_temp.cs('CS1'));
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code, max_students, start_date, total_sessions, is_demo)
values (pg_temp.k('LR'), 'L1086-LR', pg_temp.cs('CS1'), '2627', 'VAN', 'K09', 'LR', null, 'DA_DUYET', 1, current_date, 40, false),
       (pg_temp.k('CB5'), 'L1086-CB5', pg_temp.cs('CS1'), '2627', 'VAN', 'K05', 'CB', 'S', 'DA_DUYET', 10, current_date, 40, false),
       (pg_temp.k('CB9'), 'L1086-CB9', pg_temp.cs('CS1'), '2627', 'VAN', 'K09', 'CB', 'S', 'DA_DUYET', 10, current_date, 40, false);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select pg_temp.k(key), 'HS1086' || key, pg_temp.k('p'), 'Em giả ' || key, 2012, pg_temp.cs('CS1') from k where key like 's%';
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo)
select pg_temp.k('e' || n), 'GD1086' || n, pg_temp.k('s' || n), pg_temp.k('p'), pg_temp.cs('CS1'), 'DANG_HOC', 'OFF', false from generate_series(1, 3) n;
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date) values
  (pg_temp.k('e1'), pg_temp.k('LR'), pg_temp.cs('CS1'), current_date),
  (pg_temp.k('e2'), pg_temp.k('CB5'), pg_temp.cs('CS1'), current_date),
  (pg_temp.k('e3'), pg_temp.k('CB9'), pg_temp.cs('CS1'), current_date);
insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours)
select pg_temp.k('e' || n), pg_temp.cs('CS1'), 'CAP_MUA', 18 from generate_series(1, 3) n;
set local session_replication_role = origin;
insert into app.feature_flag (module_code, branch_id, enabled) values ('SAP_HET_GIO', pg_temp.cs('CS1'), true)
  on conflict do nothing;

create temp table ex as select * from app.expiring_enrollment_rows(null, 'TOAN_HE_THONG') r where r.student_id in (pg_temp.k('s1'), pg_temp.k('s2'), pg_temp.k('s3'));
select is((select status_code from ex where student_id = pg_temp.k('s3')), 'SAP_HET_GIO', '1086: lớp chung khối 9, 18 giờ ≤ 20 thì Sắp hết giờ');
select ok(not exists (select from ex where student_id = pg_temp.k('s1') and status_code = 'SAP_HET_GIO'), '1086: lớp riêng, 18 giờ > 10 thì không');
select ok(not exists (select from ex where student_id = pg_temp.k('s2') and status_code = 'SAP_HET_GIO'), '1086: lớp chung khối 5, 18 giờ > 15 thì không');

-- Cổng Phụ huynh: ngưỡng theo lớp em đang học; em chưa có lớp thì ngưỡng lớp chung của cơ sở.
select is(app.portal_low_hours_threshold_student(pg_temp.k('s1'), pg_temp.cs('CS1')), 10::numeric, '1086: cổng Phụ huynh, em lớp riêng dùng 10');
select is(app.portal_low_hours_threshold_student(pg_temp.k('s3'), pg_temp.cs('CS1')), 20::numeric, '1086: cổng Phụ huynh, em lớp chung khối 9 dùng 20');
select is(app.portal_low_hours_threshold_student(gen_random_uuid(), pg_temp.cs('CS2')), 12::numeric, '1086: em chưa có lớp dùng ngưỡng lớp chung của cơ sở');

-- Không hàm nào còn đọc tham số cũ; hàm trong không cấp cho người dùng.
select ok(not exists (select from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'app' and p.prosrc like '%upsale_hours_left_threshold%' and p.proname <> 'clear_setting_override'),
          '1086: không hàm nghiệp vụ nào đọc upsale_hours_left_threshold');
select ok(not has_function_privilege('authenticated', 'app.renew_hours_threshold(uuid, text, text)', 'execute'), '1086 chặn: người dùng không gọi thẳng hàm ngưỡng');
select ok(not has_function_privilege('authenticated', 'app.renew_setting_raw(text, uuid)', 'execute'), '1086 chặn: người dùng không đọc thẳng tham số qua hàm trong');

select * from finish();
rollback;
