-- Mig 1073: app.bckd_e_fill đọc ngưỡng vắng, đầy một lần mỗi cơ sở. Kết quả phải y hệt bản mig 918 (chép vào pg_temp để so).
-- Dữ liệu: seed của CI không có lớp đã duyệt, nên bài tạo lớp giả ở CS1, CS2, CS5 (sĩ số tối đa 0, 2, 50; chưa có học sinh).
-- Thử giá trị ghi đè theo cơ sở và ngưỡng ở mức sàn.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- Bản mig 918 (mốc so).
create function pg_temp.fill_cu(p_branches uuid[], p_day date)
returns table (branch_id uuid, class_id uuid, class_code text, grade_code text, students bigint, max_students integer, fill_pct numeric, bucket text)
language sql
stable


as $$
  with act as materialized (select a.class_id, count(distinct a.student_id) as n from app.bckd_e_active(p_branches, array[p_day]) a group by a.class_id)
  select c.branch_id, c.id, c.code, c.grade_code, coalesce(a.n, 0), c.max_students,
         case when c.max_students > 0 then app.bckd_pct(coalesce(a.n, 0), c.max_students) end,
         case when c.max_students <= 0 then 'CHUA_DAT'
              when app.bckd_pct(coalesce(a.n, 0), c.max_students) < app.get_setting_int('bc_fill_low_pct', c.branch_id) then 'VANG'
              when app.bckd_pct(coalesce(a.n, 0), c.max_students) > app.get_setting_int('bc_fill_high_pct', c.branch_id) then 'DAY'
              else 'VUA' end
    from app.class c
    left join act a on a.class_id = c.id
   where c.status_code = 'DA_DUYET' and not c.is_demo and c.class_type_code <> 'LR'
     and (p_branches is null or c.branch_id = any (p_branches));
$$;

-- Lớp giả: sĩ số tối đa 0 (CHUA_DAT) và hai mức khác, để thử các nhánh xếp nhóm.
insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, max_students, start_date, total_sessions, status_code)
select 'LOP1073-' || b.code || '-' || m.n, b.id, '2627', 'TOAN', 'K08', 'CB', 'A', m.n, current_date - 60, 40, 'DA_DUYET' -- allow-number: dữ liệu giả
  from app.branch b cross join (values (0), (2), (50)) as m(n) -- allow-number: sĩ số tối đa giả
 where b.code in ('CS1', 'CS2', 'CS5');

create temp table b as select array(select id from app.branch order by code) as a;
create temp table d as
  select (g + interval '1 month - 1 day')::date as d from generate_series(date '2026-01-01', date '2026-12-01', interval '1 month') g
  union all select (now() at time zone 'Asia/Ho_Chi_Minh')::date;

-- Số ngày mà bản mới khác bản cũ (cả phạm vi và mọi cơ sở).
create function pg_temp.khac() returns bigint language sql stable as $$
  select count(*) from d
   where (select coalesce(jsonb_agg(to_jsonb(f) order by f.class_id), '[]') from app.bckd_e_fill((select a from b), d.d) f)
         is distinct from (select coalesce(jsonb_agg(to_jsonb(f) order by f.class_id), '[]') from pg_temp.fill_cu((select a from b), d.d) f)
      or (select coalesce(jsonb_agg(to_jsonb(f) order by f.class_id), '[]') from app.bckd_e_fill(null, d.d) f)
         is distinct from (select coalesce(jsonb_agg(to_jsonb(f) order by f.class_id), '[]') from pg_temp.fill_cu(null, d.d) f) $$;

select is(pg_temp.khac(), 0::bigint, 'Mig 1073: lấp đầy từng lớp y hệt bản cũ ở 13 ngày (tham số mặc định)');
select ok((select count(*) from app.bckd_e_fill(null, (now() at time zone 'Asia/Ho_Chi_Minh')::date)) > 0,
          'Dữ liệu: seed có lớp để so (không so trên tập rỗng)');

-- Giá trị ghi đè theo cơ sở: ngưỡng của cơ sở đầu tiên khác ngưỡng chung.
insert into app.setting_branch (setting_key, branch_id, value)
select 'bc_fill_low_pct', (select a[1] from b), '99' -- allow-number: ngưỡng vắng rất cao để ép lớp của cơ sở này vào VANG
on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true;
select is(pg_temp.khac(), 0::bigint, 'Mig 1073: y hệt bản cũ khi một cơ sở ghi đè ngưỡng vắng');

-- Ngưỡng đầy chung ở mức sàn: lớp có học sinh ở cơ sở khác vào DAY.
update app.setting_def set value = '0' where key = 'bc_fill_high_pct'; -- allow-number: mức sàn của tham số
select is(pg_temp.khac(), 0::bigint, 'Mig 1073: y hệt bản cũ khi ngưỡng đầy ở mức sàn');

select ok(not has_function_privilege('authenticated', 'app.bckd_e_fill(uuid[], date)', 'execute'),
          'Mig 1073: authenticated không gọi thẳng được hàm con');

select * from finish();
rollback;
