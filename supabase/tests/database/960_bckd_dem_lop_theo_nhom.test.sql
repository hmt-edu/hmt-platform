-- Mig 960 (Q-130): lớp Toán tách Đại + Hình cùng nhóm lớp: số lớp đếm theo nhóm, học sinh không trùng trong nhóm, lấp đầy theo
-- từng lớp. Lớp không có nhóm đếm như cũ. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values ('X'), ('p'), ('G'), ('LD'), ('LH'), ('LA'), ('s1'), ('s2'), ('s3'), ('e1'), ('e2'), ('e3'), ('e4');
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;
create function pg_temp.t() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;

set local session_replication_role = replica;
insert into app.branch (id, code, name, sort_order, is_office) values (pg_temp.id('X'), 'CS9601', 'Cơ sở X960', 96, false);
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.id('p'), 'PH960', 'Phụ huynh giả', '0900000960', pg_temp.id('X'));
insert into app.class_group (id, branch_id, grade_code, display_name) values (pg_temp.id('G'), pg_temp.id('X'), 'K10', '10A1 giả');
-- Nhóm G: LD (Đại) có s1, s2; LH (Hình) có s1. LA (Toán, không nhóm) có s3.
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo, group_id)
values
  (pg_temp.id('LD'), 'L960-D', pg_temp.id('X'), '2627', 'DAI', 'K10', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false, pg_temp.id('G')),
  (pg_temp.id('LH'), 'L960-H', pg_temp.id('X'), '2627', 'HINH', 'K10', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false, pg_temp.id('G')),
  (pg_temp.id('LA'), 'L960-A', pg_temp.id('X'), '2627', 'TOAN', 'K06', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false, null);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select id, 'HS960' || substr(key, 2), pg_temp.id('p'), 'Em ' || key, 2011, pg_temp.id('X') from k where key ~ '^s[0-9]$';
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo)
values
  (pg_temp.id('e1'), 'GD960-1', pg_temp.id('s1'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false),
  (pg_temp.id('e2'), 'GD960-2', pg_temp.id('s1'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false),
  (pg_temp.id('e3'), 'GD960-3', pg_temp.id('s2'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false),
  (pg_temp.id('e4'), 'GD960-4', pg_temp.id('s3'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false);
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason)
values
  (pg_temp.id('e1'), pg_temp.id('LD'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
  (pg_temp.id('e2'), pg_temp.id('LH'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
  (pg_temp.id('e3'), pg_temp.id('LD'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
  (pg_temp.id('e4'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 60, null, null);
set local session_replication_role = origin;

create temp table sc as select app.bckd_e_scale('T1', pg_temp.t(), array[pg_temp.id('X')]) as j;
create temp table m17 as select app.bckd_t1_m17(array[pg_temp.id('X')]) as j;
create temp table hd as select app.bckd_t2_head(array[pg_temp.id('X')]) as j;

select is((select (j ->> 'value')::int from sc), 2, 'Q-130: «Lớp đang chạy» đếm nhóm Đại + Hình là một lớp (nhóm G và lớp LA)');
select is((select (j ->> 'students')::int from sc), 3, 'Q-130: học sinh không trùng trong nhóm (s1 học cả Đại và Hình tính một lần)');
select is((select (j ->> 'avg_size')::numeric from sc), 1.5, 'Q-130: sĩ số trung bình chia theo số lớp đã gộp nhóm');
select is((select (j ->> 'fill_pct')::numeric from sc), app.bckd_pct(4, 30),
          'Q-130: lấp đầy vẫn theo từng lớp Đại, Hình như Sheet (4 chỗ trên 3 lớp × 10)');
select is((select (r ->> 'classes')::int from sc, jsonb_array_elements(j #> '{by_dim,subject}') r where r ->> 'key' = 'DAI'), 1,
          'Theo môn: Đại một lớp (nhóm có mặt ở cả môn Đại và Hình)');
select is((select (r ->> 'classes')::int from sc, jsonb_array_elements(j #> '{by_dim,grade}') r where r ->> 'key' = 'K06'), 1,
          'Lớp không có nhóm đếm như cũ');
select is((select (j ->> 'classes')::int from hd), 2, 'Q-130: thẻ «Lớp đang chạy» T2 đếm theo nhóm');
select is((select (j -> 'by_branch' -> 0 ->> 'total')::int from m17), 2, 'Q-130: M17 tổng lớp đếm theo nhóm');
select is((select (j ->> 'n')::int from m17), (select (j ->> 'value')::int from sc), 'M17: mẫu số bằng «Lớp đang chạy»');

select * from finish();
rollback;
