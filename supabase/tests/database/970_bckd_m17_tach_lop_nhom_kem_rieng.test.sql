-- Mig 970 (Soi UX báo cáo Lô 2 dòng 3): «Số lớp cần chú ý» (M17) tách lớp nhóm và kèm riêng, cùng mẫu số với «Lớp đang chạy».
-- Cơ sở giả: nhóm Đại + Hình (một lớp), lớp Toán không nhóm, lớp kèm riêng có học sinh, lớp Đã duyệt chưa có học sinh. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values ('X'), ('p'), ('G'), ('LD'), ('LH'), ('LA'), ('LP'), ('LE'), ('s1'), ('s2'), ('s3'), ('s4'),
                           ('e1'), ('e2'), ('e3'), ('e4'), ('e5');
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;
create function pg_temp.t() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;

set local session_replication_role = replica;
insert into app.branch (id, code, name, sort_order, is_office) values (pg_temp.id('X'), 'CS9701', 'Cơ sở X970', 97, false);
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.id('p'), 'PH970', 'Phụ huynh giả', '0900000970', pg_temp.id('X'));
insert into app.class_group (id, branch_id, grade_code, display_name) values (pg_temp.id('G'), pg_temp.id('X'), 'K10', '10A1 giả');
-- G = LD (Đại) + LH (Hình); LA Toán không nhóm; LP kèm riêng (LR); LE Đã duyệt nhưng chưa có em nào.
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo, group_id)
values
  (pg_temp.id('LD'), 'L970-D', pg_temp.id('X'), '2627', 'DAI', 'K10', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false, pg_temp.id('G')),
  (pg_temp.id('LH'), 'L970-H', pg_temp.id('X'), '2627', 'HINH', 'K10', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false, pg_temp.id('G')),
  (pg_temp.id('LA'), 'L970-A', pg_temp.id('X'), '2627', 'TOAN', 'K06', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false, null),
  (pg_temp.id('LP'), 'L970-P', pg_temp.id('X'), '2627', 'TOAN', 'K08', 'LR', null, 'DA_DUYET', 1, pg_temp.t() - 200, 40, false, null),
  (pg_temp.id('LE'), 'L970-E', pg_temp.id('X'), '2627', 'TOAN', 'K07', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false, null);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select id, 'HS970' || substr(key, 2), pg_temp.id('p'), 'Em ' || key, 2011, pg_temp.id('X') from k where key ~ '^s[0-9]$';
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo)
select id, 'GD970-' || substr(key, 2), pg_temp.id(case key when 'e1' then 's1' when 'e2' then 's1' when 'e3' then 's2' when 'e4' then 's3' else 's4' end),
       pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false
  from k where key ~ '^e[0-9]$';
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason)
values
  (pg_temp.id('e1'), pg_temp.id('LD'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
  (pg_temp.id('e2'), pg_temp.id('LH'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
  (pg_temp.id('e3'), pg_temp.id('LD'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
  (pg_temp.id('e4'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
  (pg_temp.id('e5'), pg_temp.id('LP'), pg_temp.id('X'), pg_temp.t() - 60, null, null);
set local session_replication_role = origin;

create temp table sc as select app.bckd_e_scale('T1', pg_temp.t(), array[pg_temp.id('X')]) as j;
create temp table m17 as select app.bckd_t1_m17(array[pg_temp.id('X')]) -> 'by_branch' -> 0 as j;

-- ================= Luật: cùng mẫu số với «Lớp đang chạy» =================
select is((select (j ->> 'group_total')::int from m17), (select (j ->> 'group_classes')::int from sc),
          'Số lớp nhóm của M17 bằng số lớp nhóm của «Lớp đang chạy»');
select is((select (j ->> 'private_total')::int from m17), (select (j ->> 'private_classes')::int from sc),
          'Số lớp kèm riêng của M17 bằng số kèm riêng của «Lớp đang chạy»');
select is((select (j ->> 'group_total')::int from m17), 2, 'Nhóm Đại + Hình là MỘT lớp nhóm (mig 960), cộng lớp Toán không nhóm');
select is((select (j ->> 'private_total')::int from m17), 1, 'Lớp kèm riêng tách riêng khỏi lớp nhóm');
select is((select (j ->> 'total')::int from m17), 3, 'Tổng giữ nghĩa cũ (lớp nhóm + kèm riêng)');
select is((select (j ->> 'total')::int from m17), (select (j ->> 'group_total')::int + (j ->> 'private_total')::int from m17),
          'Tổng = lớp nhóm + kèm riêng');

-- ================= Luật: chặn lớp chưa có học sinh =================
select ok((select (j ->> 'total')::int from m17) < 4, 'Chặn: lớp Đã duyệt chưa có học sinh không vào mẫu số');

-- ================= Luật: lớp cần chú ý theo từng loại =================
-- Lấp đầy LD 2/10, LH 1/10, LA 1/10 dưới ngưỡng thấp mặc định nên VANG; kèm riêng không xét lấp đầy.
select is((select (j ->> 'group_bad')::int from m17), 2, 'Lớp nhóm cần chú ý đếm theo đơn vị lớp (nhóm có một lớp xấu là một lớp)');
select is((select (j ->> 'private_bad')::int from m17), 0, 'Kèm riêng không bị đếm vì lấp đầy');
select is((select (j ->> 'value')::int from m17), (select (j ->> 'group_bad')::int + (j ->> 'private_bad')::int from m17),
          'Số lớp cần chú ý = lớp nhóm + kèm riêng cần chú ý');

-- ================= Quyền =================
select ok(not has_function_privilege('authenticated', 'app.bckd_t1_m17(uuid[])', 'execute'),
          'Chặn: người dùng không gọi thẳng hàm M17');

select * from finish();
rollback;
