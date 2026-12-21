-- Mig 923 (Code B): «Số lớp cần chú ý» (M17) chỉ đếm lớp đang chạy, cùng mẫu số thẻ «Lớp đang chạy» (QUY_MO_LOP).
-- Dữ liệu giả ở một cơ sở giả riêng (CS9231 = X). Dựng thẳng bằng quyền chủ, tắt trigger lúc dựng.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values ('X'), ('p'), ('LA'), ('LB'), ('LD'), ('LC'), ('s1'), ('s2'), ('s3'), ('e1'), ('e2'), ('e3');
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;
create function pg_temp.t() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;

set local session_replication_role = replica;
insert into app.branch (id, code, name, sort_order, is_office) values (pg_temp.id('X'), 'CS9231', 'Cơ sở X923', 92, false);
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.id('p'), 'PH923', 'Phụ huynh giả', '0900000923', pg_temp.id('X'));
-- LA: Đã duyệt, có em đang học (đang chạy). LB: Đã duyệt, chưa có em (KHÔNG đang chạy). LD: lớp mẫu có em (bỏ).
-- LC: Đã duyệt, em đã rời lớp (end_date quá khứ, không còn ai: KHÔNG đang chạy).
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo)
values
  (pg_temp.id('LA'), 'L923-A', pg_temp.id('X'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false),
  (pg_temp.id('LB'), 'L923-B', pg_temp.id('X'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false),
  (pg_temp.id('LD'), 'L923-D', pg_temp.id('X'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, true),
  (pg_temp.id('LC'), 'L923-C', pg_temp.id('X'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select id, 'HS923' || substr(key, 2), pg_temp.id('p'), 'Em ' || key, 2015, pg_temp.id('X') from k where key ~ '^s[0-9]$';
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo)
values (pg_temp.id('e1'), 'GD923-1', pg_temp.id('s1'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false),
       (pg_temp.id('e2'), 'GD923-2', pg_temp.id('s2'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false),
       (pg_temp.id('e3'), 'GD923-3', pg_temp.id('s3'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false);
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason)
values (pg_temp.id('e1'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
       (pg_temp.id('e2'), pg_temp.id('LD'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
       (pg_temp.id('e3'), pg_temp.id('LC'), pg_temp.id('X'), pg_temp.t() - 60, pg_temp.t() - 5, 'CHUYEN_LOP'),
       (pg_temp.id('e3'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 5, null, null);
set local session_replication_role = origin;

create temp table m17 as select app.bckd_t1_m17(array[pg_temp.id('X')]) as j;
create temp table sc as select app.bckd_e_scale('T1', pg_temp.t(), array[pg_temp.id('X')]) as j;

select is((select (j -> 'by_branch' -> 0 ->> 'total')::int from m17), 1,
          'Lớp cần chú ý: chỉ đếm lớp đang chạy (LA); bỏ lớp chưa có em (LB), lớp em đã rời hết (LC), lớp mẫu (LD)');
select is((select (j ->> 'n')::int from m17), (select (j ->> 'value')::int from sc),
          'Lớp cần chú ý: mẫu số bằng số «Lớp đang chạy» của Quy mô lớp');
select ok((select (j -> 'by_branch' -> 0 ->> 'value')::int <= 1 from m17), 'Lớp cần chú ý: số lớp xấu không quá số lớp đang chạy');
select ok(not has_function_privilege('authenticated', 'app.bckd_t1_m17(uuid[])', 'execute'),
          'Chặn: hàm lớp cần chú ý không cấp cho người dùng');
select ok(not has_function_privilege('anon', 'app.bckd_t1_m17(uuid[])', 'execute'), 'Chặn: người chưa đăng nhập không gọi được');

select * from finish();
rollback;
