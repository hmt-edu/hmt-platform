-- 12.8 (mig 915): Dashboard Vận hành, khối Quy mô: app.ops_scale, app.ops_pivot. Dữ liệu giả ở hai cơ sở giả riêng (X915, Y915)
-- để số không lẫn với seed. Dữ liệu dựng thẳng bằng quyền chủ, tắt trigger trong lúc dựng (chỉ để có lớp, ghi danh, buổi ở đúng trạng thái).
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;

create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values
  ('X'), ('Y'), ('admin'), ('qlx'), ('khong'), ('t1'), ('t2'), ('cs1'),
  ('L1'), ('L2'), ('L3'), ('L4'), ('L5'), ('LY'),
  ('s1'), ('s2'), ('s3'), ('s4'), ('s5'), ('s6'), ('s7'), ('s8'), ('s9'),
  ('e1'), ('e2'), ('e3'), ('e4'), ('e5'), ('e6'), ('e7'), ('e8'), ('e9'), ('e10');
grant select on k to authenticated;
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;
-- Hôm nay và ngày 1 tháng này theo giờ Việt Nam.
create function pg_temp.today() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;
create function pg_temp.m0() returns date language sql stable as $$ select date_trunc('month', pg_temp.today())::date $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Dựng dữ liệu (trigger tắt) =================
set local session_replication_role = replica;
insert into app.branch (id, code, name, sort_order, is_office)
values (pg_temp.id('X'), 'CS9151', 'Cơ sở X915', 90, false), (pg_temp.id('Y'), 'CS9152', 'Cơ sở Y915', 91, false);

insert into auth.users (id, aud, role, email)
select id, 'authenticated', 'authenticated', key || '@d915.hoamatoan.invalid' from k where key in ('admin', 'qlx', 'khong', 't1', 't2', 'cs1');
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select id, 'Giả ' || key, key || '@d915.hoamatoan.invalid', pg_temp.id('X'), false from k where key in ('admin', 'qlx', 'khong', 't1', 't2', 'cs1');
insert into app.user_role (user_id, role_code)
values (pg_temp.id('admin'), 'ADMIN'), (pg_temp.id('qlx'), 'BRANCH_MANAGER'), (pg_temp.id('t1'), 'TEACHER'), (pg_temp.id('t2'), 'TEACHER');
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id <> pg_temp.id('admin');

-- Lớp: L1 Toán K02 CB (tối đa 10, có người chăm sóc), L2 Toán K03 NC (0 = không giới hạn), L3 Đại số K02 lớp riêng (tối đa 1),
-- L4 đã đóng (chỉ lịch sử), L5 lớp mẫu (bỏ), LY ở cơ sở Y.
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, cskh_id, is_demo)
values
  (pg_temp.id('L1'), 'L915-1', pg_temp.id('X'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.m0() - 120, 20, pg_temp.id('cs1'), false),
  (pg_temp.id('L2'), 'L915-2', pg_temp.id('X'), '2627', 'TOAN', 'K03', 'NC', 'A', 'DA_DUYET', 0, pg_temp.m0() - 120, 20, null, false),
  (pg_temp.id('L3'), 'L915-3', pg_temp.id('X'), '2627', 'DAI', 'K02', 'LR', null, 'DA_DUYET', 1, pg_temp.m0() - 120, 20, null, false),
  (pg_temp.id('L4'), 'L915-4', pg_temp.id('X'), '2526', 'TOAN', 'K02', 'CB', 'S', 'DA_DONG', 10, pg_temp.m0() - 300, 20, null, false),
  (pg_temp.id('L5'), 'L915-5', pg_temp.id('X'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.m0() - 120, 20, null, true),
  (pg_temp.id('LY'), 'L915-Y', pg_temp.id('Y'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.m0() - 120, 20, null, false);

insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select id, 'HS915' || substr(key, 2), gen_random_uuid(), 'Em ' || key, 2015, pg_temp.id(case when key = 's8' then 'Y' else 'X' end)
  from k where key ~ '^s[0-9]$';

-- Ghi danh: (khoá, học sinh, tình trạng, hình thức, là mẫu)
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo)
select pg_temp.id(v.e), 'GD915' || v.e, pg_temp.id(v.s), gen_random_uuid(), pg_temp.id(v.b), v.st, v.mode, false
  from (values ('e1', 's1', 'X', 'DANG_HOC', 'OFF'), ('e2', 's2', 'X', 'DANG_HOC', 'ONL'), ('e3', 's1', 'X', 'DANG_HOC', 'OFF'),
               ('e4', 's3', 'X', 'DANG_HOC', 'OFF'), ('e5', 's4', 'X', 'DUNG', 'OFF'), ('e6', 's5', 'X', 'BAO_LUU', 'OFF'),
               ('e7', 's6', 'X', 'DANG_HOC', 'OFF'), ('e8', 's7', 'X', 'DANG_HOC', 'OFF'), ('e9', 's8', 'Y', 'DANG_HOC', 'OFF'),
               ('e10', 's9', 'X', 'HOAN_THANH', 'OFF')) as v (e, s, b, st, mode);

-- Dòng xếp lớp.
--  e1 L1 từ 60 ngày trước tháng; e2 L1 bắt đầu hôm nay (vào mới); e3 L3 (cùng học sinh s1);
--  e4 L1 rồi chuyển sang L2 hôm nay (không tính vào, không tính nghỉ); e5 L1 dừng hôm nay (nghỉ);
--  e6 L1 đang bảo lưu; e7 xếp nhầm (bỏ); e8 lớp mẫu (bỏ); e9 cơ sở Y; e10 lớp đã đóng, kết thúc 100 ngày trước tháng.
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason, created_at)
values
  (pg_temp.id('e1'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.m0() - 60, null, null, now() - interval '60 days'),
  (pg_temp.id('e2'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.today(), null, null, now()),
  (pg_temp.id('e3'), pg_temp.id('L3'), pg_temp.id('X'), pg_temp.m0() - 40, null, null, now() - interval '40 days'),
  (pg_temp.id('e4'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.m0() - 90, pg_temp.today(), 'CHUYEN_LOP', now() - interval '90 days'),
  (pg_temp.id('e4'), pg_temp.id('L2'), pg_temp.id('X'), pg_temp.today(), null, null, now()),
  (pg_temp.id('e5'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.m0() - 90, pg_temp.today(), 'DUNG', now() - interval '90 days'),
  (pg_temp.id('e6'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.m0() - 90, null, null, now() - interval '90 days'),
  (pg_temp.id('e7'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.m0() - 90, pg_temp.m0() - 89, 'NHAP_NHAM', now() - interval '90 days'),
  (pg_temp.id('e8'), pg_temp.id('L5'), pg_temp.id('X'), pg_temp.m0() - 90, null, null, now() - interval '90 days'),
  (pg_temp.id('e9'), pg_temp.id('LY'), pg_temp.id('Y'), pg_temp.m0() - 90, null, null, now() - interval '90 days'),
  (pg_temp.id('e10'), pg_temp.id('L4'), pg_temp.id('X'), pg_temp.m0() - 250, pg_temp.m0() - 100, 'KET_THUC', now() - interval '250 days');

-- e6 bảo lưu từ 10 ngày trước tháng, chưa có ngày về.
insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, months, reason_code, start_date, end_date, status_code)
values (pg_temp.id('e6'), pg_temp.id('s5'), pg_temp.id('X'), 'MOI', 2, 'KHAC', pg_temp.m0() - 10, null, 'DANG_BAO_LUU');

-- Buổi Done của L1: t1 dạy 2 buổi trong 30 ngày gần đây; t2 dạy 3 buổi cách đây 40 đến 42 ngày (ngoài khoảng mặc định).
insert into app.class_session (class_id, branch_id, session_date, start_time, end_time, teacher_id, status_code)
values
  (pg_temp.id('L1'), pg_temp.id('X'), pg_temp.today() - 3, '18:00', '19:30', pg_temp.id('t1'), 'DONE'),
  (pg_temp.id('L1'), pg_temp.id('X'), pg_temp.today() - 10, '18:00', '19:30', pg_temp.id('t1'), 'DONE'),
  (pg_temp.id('L1'), pg_temp.id('X'), pg_temp.today() - 40, '18:00', '19:30', pg_temp.id('t2'), 'DONE'),
  (pg_temp.id('L1'), pg_temp.id('X'), pg_temp.today() - 41, '18:00', '19:30', pg_temp.id('t2'), 'DONE'),
  (pg_temp.id('L1'), pg_temp.id('X'), pg_temp.today() - 42, '18:00', '19:30', pg_temp.id('t2'), 'DONE'),
  (pg_temp.id('L1'), pg_temp.id('X'), pg_temp.today() - 1, '18:00', '19:30', pg_temp.id('t2'), 'HUY_KHONG_PHI');
set local session_replication_role = origin;

create function pg_temp.scale(p_key text) returns jsonb language sql as $$ select app.ops_scale(pg_temp.id(p_key)) $$;
create function pg_temp.pivot(p_row text, p_col text, p_key text) returns jsonb language sql as
  $$ select app.ops_pivot(p_row, p_col, pg_temp.id(p_key)) $$;
create function pg_temp.prow(p jsonb, p_label text) returns jsonb language sql as
  $$ select r from jsonb_array_elements(p -> 'rows') r where r ->> 'label' = p_label $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.id('admin'), 'aal2');

-- ================= ops_scale =================
create temp table sc as select pg_temp.scale('X') as j;
select is((select (j ->> 'students_active')::int from sc), 3,
          'Quy mô: học sinh đang học đếm không trùng (s1 học hai lớp), bỏ dòng xếp nhầm, lớp mẫu, ghi danh bảo lưu, đã dừng');
select is((select (j ->> 'students_on_hold')::int from sc), 1, 'Quy mô: R-BC-02 bảo lưu đếm riêng');
select is((select (j ->> 'classes_running')::int from sc), 3, 'Quy mô: lớp đang chạy = lớp Đã duyệt có học sinh đang học (bỏ lớp đóng, lớp mẫu)');
select is((select (j ->> 'seats')::int from sc), 4, 'Quy mô: 4 chỗ học đang mở');
select is((select (j ->> 'avg_class_size')::numeric from sc), 1.3, 'Quy mô: sĩ số trung bình = chỗ học ÷ lớp');
select is((select (j ->> 'max_seats')::int from sc), 11, 'Lấp đầy: chỉ cộng sĩ số tối đa của lớp có đặt (0 = không giới hạn thì bỏ)');
select is((select (j ->> 'fill_percent')::numeric from sc), 27.3, 'Lấp đầy: chỗ học của lớp có tối đa ÷ tổng tối đa (3 ÷ 11)');
select is((select (j ->> 'new')::int from sc), 1, 'Vào: chỉ dòng lớp đầu tiên của ghi danh (chuyển lớp không tính là vào)');
select is((select (j ->> 'out')::int from sc), 1, 'Nghỉ: dừng hoặc kết thúc trong tháng (chuyển lớp không tính là nghỉ)');
select is((select (j ->> 'net')::int from sc), 0, 'Ròng = vào − nghỉ');
select is((select jsonb_array_length(j -> 'trend') from sc), 12, 'Xu hướng: 12 điểm');
select is((select (j -> 'trend' ->> 11)::int from sc), 3, 'Xu hướng: điểm cuối = học sinh còn chỗ học hôm nay, trừ em bảo lưu');
select is((select (j -> 'trend' ->> 10)::int from sc), 3,
          'Xu hướng: tháng trước tính cả em đã dừng, đã chuyển lớp sau đó (s1, s3, s4), trừ em bảo lưu');
select is((select (j -> 'months' ->> 11) from sc), to_char(pg_temp.m0(), 'YYYY-MM'), 'Xu hướng: điểm cuối là tháng xem');

-- ================= ops_pivot =================
create temp table pv as select pg_temp.pivot('subject', null, 'X') as j;
select is((select jsonb_agg(r ->> 'label') from jsonb_array_elements((select j from pv) -> 'rows') r), '["Toán", "Đại số"]'::jsonb,
          'Bảng chiều: nhãn lấy từ danh mục, xếp theo thứ tự danh mục');
select is((pg_temp.prow((select j from pv), 'Toán') ->> 'students')::int, 3, 'Bảng chiều: hàng Toán 3 học sinh');
select is((pg_temp.prow((select j from pv), 'Toán') ->> 'classes')::int, 2, 'Bảng chiều: hàng Toán 2 lớp');
select is((pg_temp.prow((select j from pv), 'Toán') ->> 'fill_percent')::numeric, 20.0, 'Bảng chiều: lấp đầy hàng Toán (2 ÷ 10, lớp không giới hạn bỏ)');
select is((pg_temp.prow((select j from pv), 'Đại số') ->> 'fill_percent')::numeric, 100.0, 'Bảng chiều: lớp riêng tối đa 1 đủ chỗ');
select is((pg_temp.prow((select j from pv), 'Toán') ->> 'net')::int, 0, 'Bảng chiều: ròng theo hàng');
select is(((select j from pv) -> 'total' ->> 'students')::int, 3, 'Bảng chiều: tổng đếm không trùng học sinh (không cộng các hàng)');
select is(jsonb_array_length(pg_temp.prow((select j from pv), 'Toán') -> 'trend'), 12, 'Bảng chiều: mỗi hàng có xu hướng 12 tháng');

create temp table pm as select pg_temp.pivot('ctype', 'mode', 'X') as j;
select is((select jsonb_agg(c ->> 'label' order by c ->> 'label') from jsonb_array_elements((select j from pm) -> 'columns') c),
          '["Offline", "Online"]'::jsonb, 'Hình thức (theo ghi danh): cột lấy từ danh mục');
select is((select (c ->> 'students')::int from jsonb_array_elements(pg_temp.prow((select j from pm), 'Cơ bản') -> 'cells') c where c ->> 'key' = 'ONL'), 1,
          'Hình thức: ô Cơ bản × Online có 1 học sinh');
select ok((pg_temp.prow((select j from pm), 'Cơ bản') -> 'fill_percent') = 'null'::jsonb
          and ((select j from pm) -> 'total' -> 'fill_percent') = 'null'::jsonb,
          'Hình thức: chia theo hình thức thì không có % lấp đầy (hình thức thuộc ghi danh, không thuộc lớp)');

create temp table pt as select pg_temp.pivot('teacher', null, 'X') as j;
select is((pg_temp.prow((select j from pt), 'Giả t1') ->> 'students')::int, 2, 'Giáo viên chính: người dạy nhiều buổi Done nhất trong 30 ngày (t1)');
select is((pg_temp.prow((select j from pt), 'Chưa có') ->> 'classes')::int, 2, 'Giáo viên chính: lớp không có buổi Done trong khoảng là «Chưa có»');
select ok(pg_temp.prow((select j from pt), 'Giả t2') is null, 'Giáo viên chính: buổi ngoài khoảng và buổi huỷ không tính');

create temp table pc as select pg_temp.pivot('cskh', null, 'X') as j;
select is((pg_temp.prow((select j from pc), 'Giả cs1') ->> 'classes')::int, 1, 'Chiều Người chăm sóc lớp');
select is((select count(*)::int from jsonb_array_elements((select j from pg_temp.pivot('level', null, 'X') j) -> 'rows') r
            where r ->> 'label' = 'Chưa có'), 1, 'Chiều Trình độ: lớp riêng không có trình độ thành «Chưa có»');
select is((select jsonb_agg(r ->> 'label') from jsonb_array_elements((select j from pg_temp.pivot('branch', null, null) j) -> 'rows') r
            where r ->> 'label' like 'Cơ sở %915'), '["Cơ sở X915", "Cơ sở Y915"]'::jsonb, 'Admin: không chọn cơ sở thì thấy mọi cơ sở');

-- ================= Luật bị chặn =================
select is(pg_temp.err($$select app.ops_pivot('ten_cot; drop table x', null, null)$$), 'HMT_CHIEU_BAO_CAO_SAI',
          'Chặn: chiều ngoài danh sách cố định (không SQL động)');
select is(pg_temp.err($$select app.ops_pivot('subject', 'subject', null)$$), 'HMT_CHIEU_BAO_CAO_SAI', 'Chặn: hàng và cột trùng chiều');

select pg_temp.claims(pg_temp.id('qlx'), 'aal2');
select is((select (app.ops_scale() ->> 'students_active')::int), 3, 'Phạm vi: Trưởng cơ sở không chọn cơ sở thì chỉ thấy cơ sở mình');
select is(pg_temp.err($$select app.ops_scale(pg_temp.id('Y'))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn quyền: Trưởng cơ sở xem cơ sở khác');
select is(pg_temp.err($$select app.ops_pivot('subject', null, pg_temp.id('Y'))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn quyền: bảng chiều cơ sở khác');

select pg_temp.claims(pg_temp.id('khong'), 'aal2');
select is(pg_temp.err($$select app.ops_scale()$$), 'HMT_KHONG_CO_QUYEN', 'Chặn quyền: không có Báo cáo · Xem');
select is(pg_temp.err($$select * from app.ops_seat_rows(null, current_date)$$), '42501', 'Chặn: hàm con không cấp cho người dùng');
reset role;

-- ================= Tham số =================
update app.setting_def set value = '60' where key = 'ops_main_teacher_days';
set local role authenticated;
select pg_temp.claims(pg_temp.id('admin'), 'aal2');
select is((pg_temp.prow(pg_temp.pivot('teacher', null, 'X'), 'Giả t2') ->> 'students')::int, 2,
          'Tham số ops_main_teacher_days: tăng lên 60 ngày thì t2 (3 buổi) thành giáo viên chính');
reset role;

select * from finish();
rollback;
