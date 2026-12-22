-- Mig 954 (Chat 15:47 22/12): đánh dấu is_demo cho học sinh do tài khoản thử tạo trên cơ sở thật, cùng ghi danh, đơn, phiếu thu của các em.
-- Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values ('s1'), ('s2'), ('s3'), ('e1'), ('e3'), ('o1'), ('o2'), ('l1'), ('l2'), ('l3'), ('r1'), ('r2');
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from k where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable as $$ select id from app.branch where code = p_code $$;

set local session_replication_role = replica;
-- Ba học sinh CS1 cùng một phụ huynh giả: s1 mã hệ thống (thử), s2 cùng dạng mã nhưng có mã cũ (dòng nạp), s3 học sinh khác.
insert into app.parent (id, code, full_name, phone, branch_id)
values ('00000000-0000-4954-8000-000000000001', 'PH954-1', 'Phụ huynh giả 954', '0900954001', pg_temp.cs('CS1'));
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id, legacy_ref) values
  (pg_temp.id('s1'), 'HS954-THU', '00000000-0000-4954-8000-000000000001', 'Em giả một', 2014, pg_temp.cs('CS1'), null),
  (pg_temp.id('s2'), 'HS954-NAP', '00000000-0000-4954-8000-000000000001', 'Em giả hai', 2014, pg_temp.cs('CS1'), 'MA-CU-954'),
  (pg_temp.id('s3'), 'HS954-KHAC', '00000000-0000-4954-8000-000000000001', 'Em giả ba', 2014, pg_temp.cs('CS1'), null);
-- o1 chỉ có dòng của s1; o2 có dòng của s1 và s3.
-- Đơn đầu kỳ (không cần gắn cơ hội; luật đánh dấu như đơn thường).
insert into app.sales_order (id, code, branch_id, parent_id, priced_on, is_opening) values
  (pg_temp.id('o1'), 'DH954-1', pg_temp.cs('CS1'), '00000000-0000-4954-8000-000000000001', current_date, true),
  (pg_temp.id('o2'), 'DH954-2', pg_temp.cs('CS1'), '00000000-0000-4954-8000-000000000001', current_date, true);
insert into app.sales_order_line (id, order_id, branch_id, line_no, student_id, package_code, package_name, package_type_code, quantity, unit_code,
                                  unit_price, gross_amount, line_total, opening_amount) values
  (pg_temp.id('l1'), pg_temp.id('o1'), pg_temp.cs('CS1'), 1, pg_temp.id('s1'), 'GOI', 'Gói giả', 'KHOA', 1, 'GIO', 0, 0, 0, 1000),
  (pg_temp.id('l2'), pg_temp.id('o2'), pg_temp.cs('CS1'), 1, pg_temp.id('s1'), 'GOI', 'Gói giả', 'KHOA', 1, 'GIO', 0, 0, 0, 1000),
  (pg_temp.id('l3'), pg_temp.id('o2'), pg_temp.cs('CS1'), 2, pg_temp.id('s3'), 'GOI', 'Gói giả', 'KHOA', 1, 'GIO', 0, 0, 0, 1000);
insert into app.receipt (id, code, branch_id, collect_branch_id, parent_id, order_id, amount, payment_method_code) values
  (pg_temp.id('r1'), 'PT954-1', pg_temp.cs('CS1'), pg_temp.cs('CS1'), '00000000-0000-4954-8000-000000000001', pg_temp.id('o1'), 1000, 'TIEN_MAT'),
  (pg_temp.id('r2'), 'PT954-2', pg_temp.cs('CS1'), pg_temp.cs('CS1'), '00000000-0000-4954-8000-000000000001', pg_temp.id('o2'), 1000, 'TIEN_MAT');
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo, order_line_id) values
  (pg_temp.id('e1'), 'GD954-1', pg_temp.id('s1'), '00000000-0000-4954-8000-000000000001', pg_temp.cs('CS1'), 'DANG_HOC', 'OFF', false, pg_temp.id('l1')),
  (pg_temp.id('e3'), 'GD954-3', pg_temp.id('s3'), '00000000-0000-4954-8000-000000000001', pg_temp.cs('CS1'), 'DANG_HOC', 'OFF', false, pg_temp.id('l3'));
set local session_replication_role = origin;

-- ================= Luật: đúng cơ sở =================
select is(app.mark_demo_students('CS4', array['HS954-THU']), '{"orders": 0, "students": 0, "enrollments": 0}'::jsonb,
          'Chặn: sai cơ sở thì không đánh dấu gì');
select ok(not (select is_demo from app.student where id = pg_temp.id('s1')), 'Chặn: sai cơ sở, học sinh giữ nguyên');

-- ================= Luật: chỉ học sinh không có mã cũ =================
select is(app.mark_demo_students('CS1', array['HS954-THU', 'HS954-NAP']), '{"orders": 1, "students": 1, "enrollments": 1}'::jsonb,
          'Chỉ học sinh không có mã cũ được đánh dấu (dòng nạp bỏ qua)');
select ok((select is_demo from app.student where id = pg_temp.id('s1')), 'Học sinh thử có dấu mẫu');
select ok(not (select is_demo from app.student where id = pg_temp.id('s2')), 'Chặn: học sinh có mã cũ giữ nguyên');

-- ================= Luật: ghi danh, đơn, phiếu thu của các em =================
select ok((select is_demo from app.enrollment where id = pg_temp.id('e1')), 'Ghi danh của học sinh thử có dấu mẫu (học sinh đang học đọc dấu này)');
select ok((select is_demo from app.sales_order where id = pg_temp.id('o1')), 'Đơn chỉ gồm dòng của học sinh thử có dấu mẫu');
select ok((select is_demo from app.receipt where id = pg_temp.id('r1')), 'Phiếu thu của đơn đó có dấu mẫu');
select ok(not (select is_demo from app.sales_order where id = pg_temp.id('o2')), 'Chặn: đơn có dòng của học sinh khác giữ nguyên');
select ok(not (select is_demo from app.receipt where id = pg_temp.id('r2')), 'Chặn: phiếu thu của đơn đó giữ nguyên');
select ok(not (select is_demo from app.enrollment where id = pg_temp.id('e3')), 'Chặn: ghi danh của học sinh khác giữ nguyên');
select ok(not (select is_demo from app.student where id = pg_temp.id('s3')), 'Chặn: học sinh khác giữ nguyên');

-- ================= Chạy lại, quyền =================
select is(app.mark_demo_students('CS1', array['HS954-THU']), '{"orders": 1, "students": 1, "enrollments": 1}'::jsonb,
          'Chạy lại không lỗi, không đổi gì');
select ok(not has_function_privilege('authenticated', 'app.mark_demo_students(text, text[])', 'execute'),
          'Hàm đánh dấu không cấp cho người đăng nhập');

select * from finish();
rollback;
