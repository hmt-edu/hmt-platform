commit 2e8c9490746b788363d6a2d3b3985f2e6ced22ca
Author: caotruong276 <297587566+caotruong276@users.noreply.github.com>
Date:   Tue Dec 22 17:59:01 2026 +0700

    WIP 963 sửa

diff --git a/supabase/migrations/20261222000963_tai_tuc_toan_theo_em.sql b/supabase/migrations/20261222000963_tai_tuc_toan_theo_em.sql
index 543ce1d7..119163e2 100644
--- a/supabase/migrations/20261222000963_tai_tuc_toan_theo_em.sql
+++ b/supabase/migrations/20261222000963_tai_tuc_toan_theo_em.sql
@@ -24,9 +24,9 @@ comment on column app.upsale_ticket.unit_code is 'Q-133: LOP = phiếu theo (em,
 -- Luật R-GD-13 sửa theo Q-133: tối đa một phiếu đang mở mỗi (em, lớp) với phiếu LOP; mỗi em với phiếu TOAN_CHUNG.
 drop index app.upsale_ticket_open_uq;
 create unique index upsale_ticket_open_uq on app.upsale_ticket (student_id, class_id)
-  where unit_code = 'LOP' and stage_code not in ('L5', 'L8');
+  where unit_code = 'LOP' and closed_at is null;
 create unique index upsale_ticket_math_open_uq on app.upsale_ticket (student_id)
-  where unit_code = 'TOAN_CHUNG' and stage_code not in ('L5', 'L8');
+  where unit_code = 'TOAN_CHUNG' and closed_at is null;
 
 create table app.upsale_ticket_class (
   id uuid primary key default gen_random_uuid(),
@@ -754,4 +754,7 @@ revoke all on function app.bckd_e_tickets(uuid[]), app.bckd_e_ticket_classes(uui
   app.create_upsale_math_ticket(app.student, app.class, text), app.is_math_group_class(text, text)
   from public, anon, authenticated;
 
+-- Dọn dữ liệu theo cơ sở (mig 852): bảng mới có branch_id phải được phân loại; xoá cùng phiếu tái tục (pha 1).
+insert into app.purge_scope (table_name, action, phase) values ('app.upsale_ticket_class'::regclass, 'XOA', 1);
+
 select set_config('hmt.migration', '', false);
diff --git a/supabase/tests/database/929_bckd_hieu_nang_tai_tuc_lop.test.sql b/supabase/tests/database/929_bckd_hieu_nang_tai_tuc_lop.test.sql
index 13d4cda2..56d89f36 100644
--- a/supabase/tests/database/929_bckd_hieu_nang_tai_tuc_lop.test.sql
+++ b/supabase/tests/database/929_bckd_hieu_nang_tai_tuc_lop.test.sql
@@ -248,10 +248,11 @@ select set_eq('select * from app.bckd_e_active(null, array[pg_temp.t()])', 'sele
               'Em đang học hôm nay, mọi cơ sở: như mig 918');
 
 -- ================= Phiếu tái tục =================
+-- Mig 963 thêm cột partial: so các cột cũ (dữ liệu thử không có phiếu Toán theo em nên kết quả cũ giữ nguyên).
 select ok((select count(*) from app.bckd_e_tickets(pg_temp.br())) > 0, 'Dữ liệu thử có phiếu tái tục');
-select set_eq('select * from app.bckd_e_tickets(pg_temp.br())', 'select * from pg_temp.old_bckd_e_tickets(pg_temp.br())',
+select set_eq('select ticket_id, branch_id, class_id, student_id, grade_code, substage_code, due_month, expected_end_date, outcome, end_date, revenue from app.bckd_e_tickets(pg_temp.br())', 'select * from pg_temp.old_bckd_e_tickets(pg_temp.br())',
               'Phiếu kèm kết cục và tiền: tham số quá hạn đọc một lần mỗi cơ sở, kết quả như mig 918');
-select set_eq('select * from app.bckd_e_tickets(null)', 'select * from pg_temp.old_bckd_e_tickets(null)',
+select set_eq('select ticket_id, branch_id, class_id, student_id, grade_code, substage_code, due_month, expected_end_date, outcome, end_date, revenue from app.bckd_e_tickets(null)', 'select * from pg_temp.old_bckd_e_tickets(null)',
               'Phiếu kèm kết cục và tiền, mọi cơ sở: như mig 918');
 
 -- ================= Ứng viên tái tục =================
diff --git a/supabase/tests/database/963_tai_tuc_toan_theo_em.test.sql b/supabase/tests/database/963_tai_tuc_toan_theo_em.test.sql
index 919c157d..a9b69414 100644
--- a/supabase/tests/database/963_tai_tuc_toan_theo_em.test.sql
+++ b/supabase/tests/database/963_tai_tuc_toan_theo_em.test.sql
@@ -58,15 +58,15 @@ insert into app.sales_order (id, code, branch_id, parent_id, priced_on, status_c
 select t.id, 'DH963' || substr(t.key, 2), pg_temp.id('X'), pg_temp.id('p'), pg_temp.t(), 'DA_DUYET', t.id, 1000000
   from k t where t.key ~ '^t(0[1-8]|11)$';
 insert into app.sales_order_line (order_id, branch_id, line_no, student_id, package_code, package_name, package_type_code, quantity, unit_code,
-                                  unit_price, gross_amount, line_total, subject_code)
-select t.id, pg_temp.id('X'), m.n, pg_temp.id('s' || substr(t.key, 2)), 'GOI', 'Gói giả', 'LC', 1, 'GIO', 0, 0, 0, m.subj
+                                  unit_price, gross_amount, line_total, subject_code, opening_amount)
+select t.id, pg_temp.id('X'), m.n, pg_temp.id('s' || substr(t.key, 2)), 'GOI', 'Gói giả', 'LC', 1, 'GIO', 0, 0, 0, m.subj, 0
   from k t
   join (values (1, 'DAI'), (2, 'HINH')) m (n, subj) on true
  where (t.key ~ '^t0[1-7]$') or (t.key = 't08' and m.subj = 'DAI');
 -- s11: phiếu Toán L8 nhưng đơn chỉ có dòng Văn (Chat 17:09: không chốt phiếu Toán).
 insert into app.sales_order_line (order_id, branch_id, line_no, student_id, package_code, package_name, package_type_code, quantity, unit_code,
-                                  unit_price, gross_amount, line_total, subject_code)
-values (pg_temp.id('t11'), pg_temp.id('X'), 1, pg_temp.id('s11'), 'GOI', 'Gói giả', 'KHOA', 1, 'GIO', 0, 0, 0, 'VAN');
+                                  unit_price, gross_amount, line_total, subject_code, opening_amount)
+values (pg_temp.id('t11'), pg_temp.id('X'), 1, pg_temp.id('s11'), 'GOI', 'Gói giả', 'KHOA', 1, 'GIO', 0, 0, 0, 'VAN', 0);
 set local session_replication_role = origin;
 
 create temp table tk as select * from app.bckd_e_tickets(array[pg_temp.id('X')]);
diff --git a/supabase/tests/database/967_tai_tuc_toan_theo_em_b.test.sql b/supabase/tests/database/967_tai_tuc_toan_theo_em_b.test.sql
index 43a78694..6fbc5ca2 100644
--- a/supabase/tests/database/967_tai_tuc_toan_theo_em_b.test.sql
+++ b/supabase/tests/database/967_tai_tuc_toan_theo_em_b.test.sql
@@ -48,8 +48,8 @@ select t.id, pg_temp.id('X'), c.id, 3, pg_temp.t() from k t, k c where t.key in
 insert into app.sales_order (id, code, branch_id, parent_id, priced_on, status_code, renewal_ticket_id, total_amount)
 values (pg_temp.id('t1'), 'DH9671', pg_temp.id('X'), pg_temp.id('p'), pg_temp.t(), 'DA_DUYET', pg_temp.id('t1'), 1000000);
 insert into app.sales_order_line (order_id, branch_id, line_no, student_id, package_code, package_name, package_type_code, quantity, unit_code,
-                                  unit_price, gross_amount, line_total, subject_code)
-values (pg_temp.id('t1'), pg_temp.id('X'), 1, pg_temp.id('s1'), 'GOI', 'Gói giả', 'KR', 1, 'GIO', 0, 0, 0, 'TOAN');
+                                  unit_price, gross_amount, line_total, subject_code, opening_amount)
+values (pg_temp.id('t1'), pg_temp.id('X'), 1, pg_temp.id('s1'), 'GOI', 'Gói giả', 'KR', 1, 'GIO', 0, 0, 0, 'TOAN', 0);
 -- Chuyên cần s2: Đại có mặt 1 buổi, Hình vắng 1 buổi → gộp 50%.
 insert into app.class_session (id, class_id, branch_id, session_date, start_time, end_time, status_code)
 values (pg_temp.id('ss1'), pg_temp.id('LD'), pg_temp.id('X'), pg_temp.t() - 3, '18:00', '19:30', 'DONE'),
