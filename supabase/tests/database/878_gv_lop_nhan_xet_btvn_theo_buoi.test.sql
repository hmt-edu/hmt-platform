-- Migration 878 (thẻ C-1512-HAM-BUOI): tab Nhận xét và BTVN của Lớp chi tiết theo buổi. Phần dựng chép từ bài 830. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
create function pg_temp.rev_avg(p uuid) returns numeric language sql security definer as $$ select app.review_average(p) $$;
create function pg_temp.rc_count(p text, p_like text default null) returns integer language sql security definer as $$ select count(*)::int from app.review_criteria_for_subject(p) where p_like is null or code like p_like $$;

-- Migration 577: hàm trợ giúp không cấp cho authenticated; bài kiểm gọi qua hàm bọc chạy bằng quyền chủ (pg_temp).
create function pg_temp.session_pending_reason(p uuid) returns text language sql security definer as $$ select app.session_pending_reason(p) $$;
grant execute on function pg_temp.session_pending_reason(uuid) to public;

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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('noone');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('noone', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Q-198: đặt rõ nhánh Bật (không dựa vào mặc định): Done cần nhận xét, điểm.
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'session_done_requires_review'$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
-- Thứ Hai 4 tuần trước (buổi quá khứ để Done được) và thứ Hai 2 tuần sau (buổi tương lai).
-- Thứ Hai đầu tiên của tháng trước (ba buổi hằng tuần và buổi +21 ngày đều nằm trong tháng trước, đã qua).
create function pg_temp.past() returns date language sql stable as $$
  select (date_trunc('week', (date_trunc('month', current_date) - interval '1 month')::date + 6))::date $$;
create function pg_temp.pm() returns date language sql stable as $$ select (date_trunc('month', current_date) - interval '1 month')::date $$;
create function pg_temp.fut() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.mkclass(p_key text, p_type text, p_first date, p_total integer, p_teacher text default 'gv1') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', p_type, 'level_code', case when p_type = 'LR' then null else 'A' end, 'max_students', 0, 'start_date', p_first,
    'total_sessions', p_total,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
-- Buổi thứ n (theo ngày) của lớp.
create function pg_temp.s(p_key text, p_n integer) returns uuid language sql stable security definer as $$
  select id from app.class_session where class_id = pg_temp.c(p_key) and session_no = p_n and status_code not in ('HUY_KHONG_PHI', 'DA_THAY') $$;
create temp table en (key text primary key, id uuid);
grant all on en to public;
create function pg_temp.e(p_key text) returns uuid language sql stable as $$ select id from en where key = p_key $$;
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSC3005' || p_n $$;
-- Ghi danh giả; p_old = true thì lùi ngày tạo 60 ngày (tắt tạm trigger điền cột chuẩn) để vào được danh sách buổi quá khứ (R-GIO-02).
create function pg_temp.mke(p_key text, p_n integer, p_old boolean, p_hours numeric) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDC' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  if p_old then
    alter table app.enrollment disable trigger enrollment_fill_standard;
    update app.enrollment set created_at = now() - interval '60 days' where id = v_id;
    alter table app.enrollment enable trigger enrollment_fill_standard;
  end if;
  insert into en values (p_key, v_id);
  if p_hours <> 0 then
    perform app.add_opening_hours(v_id, p_hours, 'DOT-D1C');
  end if;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHC3008', 'Phụ huynh giả theo buổi', '0900738002', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSC3005' || n, (select id from app.parent where code = 'PHC3008'), 'Em giả theo buổi ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 3) n$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
-- Lớp p: gv1 dạy 4 buổi (ba em); lớp q: gv2 dạy một buổi, không em nào (buổi chưa có buổi kế).
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 4);
select pg_temp.mkclass('q', 'CB', pg_temp.past() + 21, 1, 'gv2');
select pg_temp.sudo($$select pg_temp.mke('a', 1, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('b', 2, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('c', 3, true, 10)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('a'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('b'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('c'), pg_temp.c('p'), pg_temp.past());
select app.close_session(pg_temp.s('p', 1));
select app.close_session(pg_temp.s('p', 2));
select app.close_session(pg_temp.s('p', 3));
select app.close_session(pg_temp.s('p', 4));
select app.close_session(pg_temp.s('q', 1));

reset role;
-- Điểm danh giả: buổi 1 em 1, 2 có mặt, em 3 vắng; buổi 2 em 1, 2 có mặt, em 3 vắng; buổi 3 chưa ai được điểm danh.
update app.session_attendance sa set teacher_status_code = case when sa.student_id = pg_temp.st(3) then 'VANG_KHONG_PHEP' else 'CO_MAT' end, teacher_marked_at = now()
  from app.class_session s where s.id = sa.session_id and s.class_id = pg_temp.c('p') and s.session_no in (1, 2) and sa.is_active;
-- Nhận xét: mở tiêu chí buổi 1, 2 rồi ghi điểm thẳng (buổi 1: em 1, 2 điểm 4 cả 9 tiêu chí; buổi 2: chỉ em 1 điểm 2, em 2 còn trống).
create function pg_temp.openrev(p uuid) returns void language plpgsql security definer as $$
begin
  perform set_config('request.jwt.claims', (app.custom_access_token_hook(jsonb_build_object('user_id', pg_temp.uid('gv1'),
    'claims', jsonb_build_object('sub', pg_temp.uid('gv1'), 'role', 'authenticated', 'aal', 'aal1'))) -> 'claims')::text, true);
  perform app.open_session_review(p);
end $$;
grant execute on function pg_temp.openrev(uuid) to public;
select pg_temp.openrev(pg_temp.s('p', 1));
select pg_temp.openrev(pg_temp.s('p', 2));
create function pg_temp.mkscore(p_session uuid, p_student uuid, p_score integer) returns void language sql security definer as $$
  insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select rc.session_id, rc.branch_id, rc.id, sa.id, 'DA_DANH_GIA', p_score
    from app.session_review_criterion rc join app.session_attendance sa on sa.session_id = rc.session_id and sa.student_id = p_student and sa.is_active
   where rc.session_id = p_session and rc.enabled $$;
grant execute on function pg_temp.mkscore(uuid, uuid, integer) to public;
select pg_temp.mkscore(pg_temp.s('p', 1), pg_temp.st(1), 4);
select pg_temp.mkscore(pg_temp.s('p', 1), pg_temp.st(2), 4);
select pg_temp.mkscore(pg_temp.s('p', 2), pg_temp.st(1), 2);
-- BTVN: buổi 1 giao, em 1 Đã chấm 8,5, em 2 KHÔNG LÀM (không điểm); buổi 2 giao, chưa kết quả nào; buổi 3 không giao; lớp q giao, chưa có buổi kế.
insert into app.session_content (session_id, branch_id, homework_mode, homework_text) values
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), 'GIAO', 'Bài tập giả buổi 1'),
  (pg_temp.s('p', 2), pg_temp.cs('CS1'), 'GIAO', 'Bài tập giả buổi 2'),
  (pg_temp.s('p', 3), pg_temp.cs('CS1'), 'KHONG_GIAO', null),
  (pg_temp.s('q', 1), pg_temp.cs('CS1'), 'GIAO', 'Bài tập giả lớp q');
insert into app.homework_result (session_id, branch_id, student_id, status_code, score) values
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.st(1), 'DA_CHAM', 8.5),
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.st(2), 'KHONG_LAM', null),
  -- Mig 882: em 3 VẮNG buổi 1 nhưng được chấm bù 9; «đã nộp» không được vượt tổng.
  (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.st(3), 'DA_CHAM', 9);
create function pg_temp.rv(p uuid) returns jsonb language sql stable as $$ select app.teacher_class_review_by_session(p) $$;
create function pg_temp.hw(p uuid) returns jsonb language sql stable as $$ select app.teacher_class_homework_by_session(p) $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- ================= Nhận xét theo buổi =================
select is(jsonb_array_length(pg_temp.rv(pg_temp.c('p')) -> 'rows'), 4, '878 nhận xét: bốn buổi');
select is(pg_temp.rv(pg_temp.c('p')) -> 'rows' -> 0 ->> 'session_no', '4', '878 nhận xét: mới nhất trước');
select is((pg_temp.rv(pg_temp.c('p')) -> 'rows' -> 3 ->> 'reviewed')::int, 2, '878 nhận xét: buổi 1 đã nhận xét 2');
select is((pg_temp.rv(pg_temp.c('p')) -> 'rows' -> 3 ->> 'total')::int, 2, '878 nhận xét: buổi 1 / 2 em có mặt (em vắng không tính)');
select is((pg_temp.rv(pg_temp.c('p')) -> 'rows' -> 2 ->> 'reviewed')::int, 1, '878 nhận xét: buổi 2 mới đủ 1 trên 2 em');
select is((pg_temp.rv(pg_temp.c('p')) -> 'rows' -> 1 ->> 'total')::int, 0, '878 nhận xét: buổi 3 chưa điểm danh, y = 0');
select is(pg_temp.rv(pg_temp.c('p')) -> 'rows' -> 3 ->> 'THAI_DO', '4.00', '878 nhận xét: điểm nhóm Thái độ buổi 1');
select is(pg_temp.rv(pg_temp.c('p')) -> 'rows' -> 2 ->> 'VAN_DUNG', '2.00', '878 nhận xét: điểm nhóm Kỹ năng buổi 2');
select is(pg_temp.rv(pg_temp.c('p')) -> 'rows' -> 1 -> 'THAI_DO', 'null'::jsonb, '878 nhận xét: buổi chưa chấm là null, không phải 0');
select is(pg_temp.rv(pg_temp.c('p')) -> 'summary' ->> 'review_avg', '3.33', '878 nhận xét: điểm trung bình lớp (27 ô: 18 ô điểm 4 và 9 ô điểm 2)');
select is((pg_temp.rv(pg_temp.c('p')) -> 'summary' ->> 'sessions_reviewed')::int, 1, '878 nhận xét: buổi đủ 1');
select is((pg_temp.rv(pg_temp.c('p')) -> 'summary' ->> 'sessions_total')::int, 2, '878 nhận xét: trên 2 buổi có em có mặt');
select is((pg_temp.rv(pg_temp.c('p')) -> 'summary' ->> 'students_declining')::int, 1, '878 nhận xét: em 1 điểm giảm (4 → 2), cùng công thức student_stats');
select is((pg_temp.rv(pg_temp.c('p')) ->> 'total')::int, 4, '878 nhận xét: tổng số buổi cho phân trang');
select is(jsonb_array_length(app.teacher_class_review_by_session(pg_temp.c('p'), 1, 2) -> 'rows'), 1, '878 nhận xét: phân trang ở DB');
select is(app.teacher_class_review_by_session(pg_temp.c('p'), 1, 2) -> 'rows' -> 0 ->> 'session_no', '2', '878 nhận xét: trang 3 là buổi 2');
select is((app.teacher_class_review_by_session(pg_temp.c('p'), 1, 2) -> 'summary' ->> 'sessions_total')::int, 2, '878 nhận xét: số cả lớp không theo trang');
select ok(pg_temp.rv(pg_temp.c('p'))::text !~ '0900738002|phone|tuition', '878 nhận xét: R-GV-13 không SĐT, học phí');

-- ================= BTVN theo buổi =================
select is(pg_temp.hw(pg_temp.c('p')) -> 'rows' -> 3 ->> 'state', 'DA_CHAM', '878 BTVN: buổi 1 mọi em có mặt đã có trạng thái → Đã chấm');
select is((pg_temp.hw(pg_temp.c('p')) -> 'rows' -> 3 ->> 'submitted')::int, 2, '878 BTVN: «Không làm» không tính là đã nộp (R-GV-12); em vắng chấm bù có tính (mig 882)');
select is((pg_temp.hw(pg_temp.c('p')) -> 'rows' -> 3 ->> 'total')::int, 3, '882 BTVN: y là em có mặt cộng em vắng đã có kết quả, nên «đã nộp» không vượt tổng');
select ok((select bool_and((r ->> 'submitted')::int <= (r ->> 'total')::int) from jsonb_array_elements(pg_temp.hw(pg_temp.c('p')) -> 'rows') r), '882 BTVN: mọi buổi đã nộp không hơn tổng (lỗi «8 / 7»)');
select is(pg_temp.hw(pg_temp.c('p')) -> 'rows' -> 3 ->> 'avg_score', '8.75', '878 BTVN: điểm TB không kéo «Không làm» về 0 (R-GV-12); gồm điểm em vắng chấm bù');
select is(pg_temp.hw(pg_temp.c('p')) -> 'rows' -> 3 ->> 'homework_text', 'Bài tập giả buổi 1', '878 BTVN: có nội dung BTVN');
select is(pg_temp.hw(pg_temp.c('p')) -> 'rows' -> 2 ->> 'state', 'CHUA_CHAM_XONG', '878 BTVN: buổi 2 giao, buổi kế đã tới mà chưa chấm → Chưa chấm xong');
select is(pg_temp.hw(pg_temp.c('p')) -> 'rows' -> 2 -> 'avg_score', 'null'::jsonb, '878 BTVN: chưa chấm thì điểm TB là null');
select is(pg_temp.hw(pg_temp.c('p')) -> 'rows' -> 1 ->> 'state', 'KHONG_GIAO', '878 BTVN: buổi chọn Không giao (R-V2-35)');
select is(pg_temp.hw(pg_temp.c('p')) -> 'rows' -> 0 ->> 'state', 'CHUA_CHON', '878 BTVN: buổi chưa có dòng nội dung là Chưa chọn, KHÔNG phải Không giao (mig 873)');
select is(pg_temp.hw(pg_temp.c('p')) -> 'summary' ->> 'completion_rate', '66.7', '878 BTVN: tỉ lệ hoàn thành 2 nộp / 3 em đã có trạng thái (mig 882)');
select is(pg_temp.hw(pg_temp.c('p')) -> 'summary' ->> 'avg_score', '8.75', '878 BTVN: điểm BTVN trung bình lớp, không có «Không làm»');
select is((pg_temp.hw(pg_temp.c('p')) -> 'summary' ->> 'sessions_ungraded')::int, 1, '878 BTVN: một buổi chưa chấm xong');
select is((pg_temp.hw(pg_temp.c('p')) -> 'summary' ->> 'max_score')::numeric, app.get_setting_numeric('homework_max_score'), '878 BTVN: thang theo tham số (mig 875)');
select is(jsonb_array_length(app.teacher_class_homework_by_session(pg_temp.c('p'), 2) -> 'rows'), 2, '878 BTVN: giới hạn số buổi');
select is((pg_temp.hw(pg_temp.c('p')) ->> 'total')::int, 4, '878 BTVN: tổng số buổi');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.hw(pg_temp.c('q')) -> 'rows' -> 0 ->> 'state', 'CHO_BUOI_SAU', '878 BTVN: giao mà chưa có buổi kế → Chờ buổi sau');

-- ================= Quyền =================
select is(pg_temp.err($$select pg_temp.rv(pg_temp.c('p'))$$), 'HMT_KHONG_CO_QUYEN', '878: chặn giáo viên khác lớp (nhận xét)');
select is(pg_temp.err($$select pg_temp.hw(pg_temp.c('p'))$$), 'HMT_KHONG_CO_QUYEN', '878: chặn giáo viên khác lớp (BTVN)');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.err($$select pg_temp.rv(pg_temp.c('p'))$$), 'HMT_KHONG_CO_QUYEN', '878: chặn quản lý cơ sở khác (nhận xét)');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select pg_temp.hw(pg_temp.c('p'))$$), 'HMT_KHONG_CO_QUYEN', '878: chặn người không có quyền Lớp · Xem (BTVN)');
reset role;
set local role anon;
select is(pg_temp.err($$select app.teacher_class_review_by_session(gen_random_uuid())$$), '42501', '878: chưa đăng nhập (nhận xét)');
select is(pg_temp.err($$select app.teacher_class_homework_by_session(gen_random_uuid())$$), '42501', '878: chưa đăng nhập (BTVN)');

select * from finish();
rollback;
