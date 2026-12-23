-- Mig 1020 (Chat 07:57, Soi UX Đào tạo vòng 2 dòng 133, 142): lớp nạp học dở tính «Đang học»; ngày vào lớp trước buổi đầu tiên lớp có
-- trên hệ thống không gây cờ «Lệch lịch». Chạy bằng quyền chủ (gọi thẳng hàm nội bộ). Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
select set_config('hmt.migration', 'on', true);

-- Lớp CS1 Đã duyệt (Toán): A nạp không buổi, khai giảng 100 ngày trước; B khai giảng sau 10 ngày; C nạp, khai giảng 100 ngày trước,
-- buổi sinh từ ngày mai; D lớp mới khai giảng 5 ngày trước, buổi đầu đúng ngày khai giảng (chưa Done); E có 5 buổi đã học ở hệ thống cũ.
insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions, status_code, legacy_sessions_done)
select v.code, b.id, '2627', 'TOAN', 'K09', 'CB', 'A', current_date + v.d, 10, 'DA_DUYET', v.done
  from app.branch b, (values ('X1020A', -100, 0), ('X1020B', 10, 0), ('X1020C', -100, 0), ('X1020D', -5, 0), ('X1020E', 10, 5)) v (code, d, done)
 where b.code = 'CS1';
create function pg_temp.c(p_code text) returns uuid language sql stable as $$ select id from app.class where code = p_code $$;
insert into app.class_session (class_id, branch_id, session_date, start_time, end_time)
select c.id, c.branch_id, v.d, '18:00', '19:30'
  from app.class c join (values ('X1020C', current_date + 1), ('X1020C', current_date + 8), ('X1020D', current_date - 5), ('X1020D', current_date + 2)) v (code, d)
    on v.code = c.code;

select is(app.class_operating_status(pg_temp.c('X1020A')), 'DANG_HOC', '1020: lớp nạp không buổi, đã qua ngày khai giảng: Đang học');
select is(app.class_operating_status(pg_temp.c('X1020B')), 'CHUA_KHAI_GIANG', '1020: chưa tới ngày khai giảng: Chưa khai giảng');
select is(app.class_operating_status(pg_temp.c('X1020C')), 'DANG_HOC', '1020: lớp nạp chỉ có buổi sinh sau ngày khai giảng: Đang học');
select is(app.class_operating_status(pg_temp.c('X1020D')), 'CHUA_KHAI_GIANG', '1020 chặn: lớp mới có buổi đúng ngày khai giảng, chưa Done: vẫn Chưa khai giảng');
select is(app.class_operating_status(pg_temp.c('X1020E')), 'DANG_HOC', '1020: lớp có buổi đã học ở hệ thống cũ: Đang học');

-- Lệch lịch: lớp C có buổi từ ngày mai. Em 1 vào lớp 100 ngày trước (dữ liệu nạp); em 2 vào lớp ngày mai + 3 (không có buổi ngày đó).
insert into app.parent (code, full_name, phone, branch_id) values ('PH1020', 'Phụ huynh giả 1020', '0900102001', (select id from app.branch where code = 'CS1'));
insert into app.student (code, parent_id, full_name, birth_year, branch_id)
select s.code, p.id, s.name, 2012, p.branch_id from app.parent p, (values ('HS1020A', 'Em giả A'), ('HS1020B', 'Em giả B')) s (code, name) where p.code = 'PH1020';
insert into app.enrollment (code, student_id, parent_id, branch_id, status_code)
select 'GD1020' || right(s.code, 1), s.id, s.parent_id, s.branch_id, 'DANG_HOC' from app.student s where s.code like 'HS1020_';
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
select e.id, pg_temp.c('X1020C'), e.branch_id, case when e.code = 'GD1020A' then current_date - 100 else current_date + 4 end
  from app.enrollment e where e.code like 'GD1020_';
create function pg_temp.off(p_enr text) returns boolean language sql stable as $$
  select ec.schedule_off_at is not null and ec.schedule_off_resolved_at is null
    from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.code = p_enr $$;
select app.refresh_schedule_flags(pg_temp.c('X1020C'));
select is(pg_temp.off('GD1020A'), false, '1020: ngày vào lớp trước ngày hệ thống sinh buổi cho lớp (dữ liệu nạp): không lệch lịch');
select is(pg_temp.off('GD1020B'), true, '1020 chặn: ngày vào lớp từ khi lớp đã có lịch mà không có buổi đúng ngày: vẫn lệch lịch');

-- Cờ cũ đang bật (đặt trước mig 1020) được gỡ: TU_HET.
update app.enrollment_class set schedule_off_at = now(), schedule_off_reason = 'DOI_BUOI'
 where enrollment_id = (select id from app.enrollment where code = 'GD1020A');
select app.refresh_schedule_flags(pg_temp.c('X1020C'));
select is((select ec.schedule_off_resolve_kind from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.code = 'GD1020A'),
          'TU_HET', '1020: cờ lệch lịch cũ của dòng vào lớp trước buổi đầu được gỡ (TU_HET)');

-- Hàm nội bộ không cấp cho người dùng.
select ok(not has_function_privilege('authenticated', 'app.class_operating_status(uuid)', 'execute'), '1020 chặn: người dùng không gọi thẳng class_operating_status');
select ok(not has_function_privilege('authenticated', 'app.refresh_schedule_flags(uuid)', 'execute'), '1020 chặn: người dùng không gọi thẳng refresh_schedule_flags');

select * from finish();
rollback;
