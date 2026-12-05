-- C-1205-16 (migration 799): bài LMS có trạng thái NHAP (Lưu nháp, Giao). Luật: R-LMS-01 (Giao: hạn mặc định giờ vào buổi sau, tối thiểu 1 em), Q2, Q10, Q11, Q14.
-- Trường hợp đúng và bị chặn: nháp chỉ cần tiêu đề; Giao kiểm đủ mô tả, hạn, người nhận; bài đang giao không đổi luật cũ; giáo viên khác không giao được; xung đột phiên bản.
-- Dữ liệu giả.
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1')) as v (key, cs) on v.key = u.key;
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
create function pg_temp.past() returns date language sql stable as $$ select (date_trunc('week', current_date) - interval '28 days')::date $$;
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
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSD1C0' || p_n $$;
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

-- ---------- Hồ sơ giả ----------
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1C01', 'Phụ huynh giả GV11', '0900101002', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1C0' || n, (select id from app.parent where code = 'PHD1C01'), 'Em giả GV11 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 6) n$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 3);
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
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
-- Em 1 Có mặt, em 2 Đi muộn, em 3 Vắng có phép ở cả 3 buổi.
select app.set_attendance_teacher(pg_temp.s('p', n), jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(1), 'status_code', 'CO_MAT'),
  jsonb_build_object('student_id', pg_temp.st(2), 'status_code', 'DI_MUON'), jsonb_build_object('student_id', pg_temp.st(3), 'status_code', 'VANG_CO_PHEP')))
  from generate_series(1, 3) n;
-- Điểm tiêu chí buổi 1: em 1 được 3 và 5 (trung bình 4); em 3 (vắng) có điểm 1 nhưng không được tính (R-GV-04); em 2 chưa có điểm (R-GV-02).
select pg_temp.sudo($$insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select s.id, s.branch_id, rc.id, rc.group_code, rc.name, rc.sort_order
    from app.class_session s join app.class c on c.id = s.class_id join lateral app.review_criteria_for_subject(c.subject_code) rc on true
   where s.id = pg_temp.s('p', 1) order by rc.sort_order limit 2 on conflict do nothing$$);
select pg_temp.sudo($$insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select sa.session_id, sa.branch_id, rc.id, sa.id, 'DA_DANH_GIA', case when rc.sort_order = (select min(sort_order) from app.session_review_criterion where session_id = sa.session_id) then 3 else 5 end
    from app.session_attendance sa join app.session_review_criterion rc on rc.session_id = sa.session_id
   where sa.session_id = pg_temp.s('p', 1) and sa.student_id = pg_temp.st(1)$$);
select pg_temp.sudo($$insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select sa.session_id, sa.branch_id, rc.id, sa.id, 'DA_DANH_GIA', 1
    from app.session_attendance sa join app.session_review_criterion rc on rc.session_id = sa.session_id
   where sa.session_id = pg_temp.s('p', 1) and sa.student_id = pg_temp.st(3) limit 1$$);
-- BTVN giao ở buổi 2; buổi 1 không giao (R-V2-35).
select pg_temp.sudo($$insert into app.session_content (session_id, branch_id, homework_text) values (pg_temp.s('p', 2), pg_temp.cs('CS1'), 'Làm bài 1 đến 5 trang 10')$$);
-- Lớp thứ hai ở tương lai; ép buổi 1 sang Done (chỉ để thử: buổi Done không có nhãn dù lần cập nhật cuối nằm trước hạn).
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('f', 'CB', pg_temp.fut(), 2);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');


-- Em thứ tư xếp vào lớp tương lai 'f' để thử hạn mặc định (giờ vào buổi sau).
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.sudo($$select pg_temp.mke('d', 4, true, 10)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('d'), pg_temp.c('f'), pg_temp.fut());
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
create function pg_temp.mk(p_json jsonb) returns uuid language sql volatile as $$ select (app.lms_create_assignment(p_json) ->> 'id')::uuid $$;
grant execute on function pg_temp.mk(jsonb) to public;
create function pg_temp.starts(p_id uuid) returns timestamptz language sql stable as $$ select ((x.session_date + x.start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') from app.class_session x where x.id = p_id $$;
grant execute on function pg_temp.starts(uuid) to public;
create temp table asg (key text primary key, id uuid);
grant all on asg to public;
create function pg_temp.a(p_key text) returns uuid language sql stable as $$ select id from asg where key = p_key $$;
grant execute on function pg_temp.a(text) to public;
create function pg_temp.ver(p_key text) returns integer language sql stable security definer as $$ select version from app.lms_assignment where id = pg_temp.a(p_key) $$;
grant execute on function pg_temp.ver(text) to public;


select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'HOC_TAP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Bài giao ở buổi 3 của lớp p cho cả lớp (3 em: em 1 Có mặt, em 2 Đi muộn, em 3 Vắng có phép ở buổi 3).
insert into asg values ('b', pg_temp.mk(jsonb_build_object('session_id', pg_temp.s('p', 3), 'title', 'Bài chấm', 'description', 'Làm bài 1 đến 5', 'due_at', now() + interval '1 day')));
-- Em 1 đã nộp đúng hạn; em 2 nộp muộn (nộp lại 2 lần); em 3 chưa nộp (vắng buổi giao).
select pg_temp.sudo($$insert into app.lms_submission (assignment_id, student_id, attempt_count, submitted_at, is_late) values
  (pg_temp.a('b'), pg_temp.st(1), 1, now(), false), (pg_temp.a('b'), pg_temp.st(2), 2, now(), true)$$);
select pg_temp.sudo($$insert into app.lms_submission_file (submission_id, page_no, storage_key, byte_size, mime_type)
  select id, 1, 'k/1', 1000, 'image/png' from app.lms_submission where assignment_id = pg_temp.a('b') and student_id = pg_temp.st(1)$$);

create function pg_temp.q(p_sql text) returns text language plpgsql security definer as $$ declare r text; begin execute p_sql into r; return r; end $$;
grant execute on function pg_temp.q(text) to public;

-- ===== Lưu nháp: chỉ cần tiêu đề =====
insert into asg values ('n1', pg_temp.mk(jsonb_build_object('session_id', pg_temp.s('p', 3), 'title', 'Nháp một', 'draft', true)));
select is(pg_temp.q($$select status from app.lms_assignment where title = 'Nháp một'$$), 'NHAP', 'Lưu nháp: bài ở trạng thái NHAP');
select is(pg_temp.q($$select (due_at is null)::text from app.lms_assignment where title = 'Nháp một'$$), 'true', 'Lưu nháp: hạn nộp được để trống');
select is(pg_temp.q($$select description from app.lms_assignment where title = 'Nháp một'$$), '', 'Lưu nháp: mô tả được để trống');
select is(pg_temp.err($$select pg_temp.mk(jsonb_build_object('session_id', pg_temp.s('p', 3), 'title', '', 'draft', true))$$), 'HMT_LMS_THIEU_TIEU_DE', 'Chặn: nháp vẫn cần tiêu đề');
select is(pg_temp.err($$select pg_temp.mk(jsonb_build_object('session_id', pg_temp.s('p', 3), 'title', 'Giao thiếu mô tả', 'due_at', now() + interval '1 day'))$$), 'HMT_LMS_THIEU_MO_TA', 'Không đổi luật cũ: giao thật vẫn bắt buộc mô tả');
select is((select (x ->> 'status') from jsonb_array_elements(app.lms_list_assignments((select class_id from app.class_session where id = pg_temp.s('p', 3))) -> 'rows') x where x ->> 'title' = 'Nháp một'), 'NHAP', 'Danh sách Bài đã giao hiện bài nháp với trạng thái NHAP');

-- ===== Sửa nháp: lỏng; đổi người nhận =====
select app.lms_update_assignment(pg_temp.a('n1'), jsonb_build_object('due_at', (now() - interval '1 day')), pg_temp.ver('n1'));
select is(pg_temp.q($$select (due_at < now())::text from app.lms_assignment where title = 'Nháp một'$$), 'true', 'Sửa nháp: hạn quá khứ vẫn lưu được (kiểm ở bước Giao)');
select app.lms_update_assignment(pg_temp.a('n1'), jsonb_build_object('audience', 'CHON_EM', 'student_ids', jsonb_build_array(pg_temp.st(1))), pg_temp.ver('n1'));
select is(pg_temp.q($$select cardinality(draft_student_ids)::text from app.lms_assignment where title = 'Nháp một'$$), '1', 'Sửa nháp: đổi sang chọn một em thì người nhận nháp là đúng một em (chưa ghi bảng người nhận)');
select is(pg_temp.err($$select app.lms_update_assignment(pg_temp.a('n1'), jsonb_build_object('audience', 'CHON_EM', 'student_ids', jsonb_build_array(pg_temp.st(5))), pg_temp.ver('n1'))$$), 'HMT_LMS_EM_KHONG_TRONG_LOP', 'Chặn: em ngoài lớp không thêm được vào bản nháp');
select app.lms_update_assignment(pg_temp.a('n1'), jsonb_build_object('audience', 'CA_LOP'), pg_temp.ver('n1'));
select is(pg_temp.q($$select (draft_student_ids is null)::text || '/' || (select count(*) from app.lms_assignment_target t join app.lms_assignment a2 on a2.id = t.assignment_id where a2.title = 'Nháp một') from app.lms_assignment where title = 'Nháp một'$$), 'true/0', 'Sửa nháp: về Cả lớp thì bỏ danh sách chọn; bảng người nhận vẫn trống tới lúc Giao');

-- ===== Giao bản nháp (lms_publish_assignment) =====
select is(pg_temp.err($$select app.lms_publish_assignment(pg_temp.a('n1'), pg_temp.ver('n1'))$$), 'HMT_LMS_THIEU_MO_TA', 'Giao nháp: chặn khi chưa có mô tả');
select app.lms_update_assignment(pg_temp.a('n1'), jsonb_build_object('description', 'Làm bài 1 đến 3', 'due_at', null), pg_temp.ver('n1'));
select is(pg_temp.err($$select app.lms_publish_assignment(pg_temp.a('n1'), pg_temp.ver('n1'))$$), 'HMT_LMS_CAN_HAN_NOP', 'Q10: giao nháp không hạn mà lớp hết buổi sau thì bắt buộc nhập hạn');
select app.lms_update_assignment(pg_temp.a('n1'), jsonb_build_object('due_at', (now() - interval '1 day')), pg_temp.ver('n1'));
select is(pg_temp.err($$select app.lms_publish_assignment(pg_temp.a('n1'), pg_temp.ver('n1'))$$), 'HMT_LMS_HAN_TRONG_QUA_KHU', 'Giao nháp: hạn nộp phải sau thời điểm giao');
select app.lms_update_assignment(pg_temp.a('n1'), jsonb_build_object('due_at', (now() + interval '2 days')), pg_temp.ver('n1'));
select is(pg_temp.err($$select app.lms_publish_assignment(pg_temp.a('n1'), 1)$$), 'HMT_XUNG_DOT', 'Giao nháp: phiên bản cũ bị chặn (không ghi đè lặng lẽ)');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select app.lms_publish_assignment(pg_temp.a('n1'), pg_temp.ver('n1'))$$), 'HMT_KHONG_CO_QUYEN', 'R-GV-08 chặn: giáo viên khác không giao được bản nháp');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select app.lms_publish_assignment(pg_temp.a('n1'), pg_temp.ver('n1'));
select is(pg_temp.q($$select status from app.lms_assignment where title = 'Nháp một'$$), 'DANG_GIAO', 'Giao nháp: chuyển NHAP sang DANG_GIAO');
select is(pg_temp.q($$select count(*)::text from app.lms_assignment_target t join app.lms_assignment a on a.id = t.assignment_id where a.title = 'Nháp một'$$), '3', 'Giao nháp: người nhận chụp lại lúc giao');
select is(pg_temp.err($$select app.lms_publish_assignment(pg_temp.a('n1'), pg_temp.ver('n1'))$$), 'HMT_LMS_KHONG_PHAI_NHAP', 'Chặn: bài đang giao không giao lại được');

-- ===== Luật cũ của bài đang giao không đổi =====
select is(pg_temp.err($$select app.lms_update_assignment(pg_temp.a('n1'), jsonb_build_object('due_at', (now() - interval '1 day')), pg_temp.ver('n1'))$$), 'HMT_LMS_HAN_TRONG_QUA_KHU', 'Không đổi luật cũ: bài đang giao vẫn không đặt hạn quá khứ');
select is(pg_temp.err($$select app.lms_update_assignment(pg_temp.a('n1'), jsonb_build_object('audience', 'CHON_EM'), pg_temp.ver('n1'))$$), null, 'Bài đang giao: gửi audience không làm hỏng (người nhận không đổi)');
select is(pg_temp.q($$select audience from app.lms_assignment where title = 'Nháp một'$$), 'CA_LOP', 'Bài đang giao: không đổi đối tượng sau khi giao');

-- ===== Gỡ bản nháp =====
insert into asg values ('n2', pg_temp.mk(jsonb_build_object('session_id', pg_temp.s('p', 3), 'title', 'Nháp hai', 'draft', true)));
select app.lms_withdraw_assignment(pg_temp.a('n2'), pg_temp.ver('n2'));
select is(pg_temp.q($$select status from app.lms_assignment where title = 'Nháp hai'$$), 'DA_GO', 'Gỡ bản nháp: đổi sang DA_GO (không xoá cứng)');
select is(has_function_privilege('anon', 'app.lms_publish_assignment(uuid, integer)', 'execute'), false, 'Người chưa đăng nhập không gọi được hàm giao nháp');

select * from finish();
rollback;
