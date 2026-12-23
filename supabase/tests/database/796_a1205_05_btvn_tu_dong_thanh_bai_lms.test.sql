-- A-1205-05 (migration 796): BTVN ghi ở Nội dung buổi tự thành bài LMS. Luật Chat chốt 05/12: (1) công tắc HOC_TAP của cơ sở; (2) đã có em nộp thì sửa BTVN
-- không đổi bài LMS; (3) xoá BTVN khi đã có em nộp thì giữ bài; (4) buổi cuối không có buổi sau thì không tự tạo; (5) học sinh chỉ thấy từ giờ vào buổi;
-- (6) buổi đã có bài giao tay thì không tạo trùng. R-V2-35: BTVN trống = không giao. Dữ liệu giả; kiểm trực tiếp qua trigger của session_content.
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
create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sid(p_code text) returns uuid language sql stable security definer as $$ select id from app.student where code = p_code $$;
create function pg_temp.cid(p_code text) returns uuid language sql stable security definer as $$ select id from app.class where code = p_code $$;
create function pg_temp.sess(p_class text, p_no integer) returns uuid language sql stable security definer as $$
  select id from app.class_session where class_id = pg_temp.cid(p_class) and session_no = p_no $$;
-- BTVN của buổi: tạo dòng nội dung nếu chưa có, ngược lại sửa ô BTVN (cả hai đường đều kích trigger).
create function pg_temp.hw(p_class text, p_no integer, p_text text) returns void language plpgsql security definer as $$
begin
  insert into app.session_content (session_id, branch_id, homework_text)
  select s.id, s.branch_id, p_text from app.class_session s where s.id = pg_temp.sess(p_class, p_no)
  on conflict (session_id) do update set homework_text = excluded.homework_text;
end $$;
create function pg_temp.auto(p_class text, p_no integer) returns app.lms_assignment language sql stable security definer as $$
  select a from app.lms_assignment a where a.session_id = pg_temp.sess(p_class, p_no) and a.origin = 'TU_BTVN_BUOI' $$;
create function pg_temp.autocount(p_class text, p_no integer) returns integer language sql stable security definer as $$
  select count(*)::int from app.lms_assignment a where a.session_id = pg_temp.sess(p_class, p_no) and a.origin = 'TU_BTVN_BUOI' $$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Dữ liệu giả ----------
insert into app.parent (code, full_name, phone, branch_id) values ('PH995101', 'Phụ huynh giả BTVN', '0990000951', (select id from app.branch where code = 'CS1'));
insert into app.student (code, parent_id, full_name, birth_year, branch_id)
select c, (select id from app.parent where code = 'PH995101'), 'Em giả BTVN ' || c, 2012, (select id from app.branch where code = 'CS1') from unnest(array['HS995101', 'HS995102']) c;
insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
select c, id, '2627', 'TOAN', 'K08', 'CB', 'A', current_date, 3 from app.branch, unnest(array['LOPBT1', 'LOPBT2']) c where code = 'CS1';
-- Mỗi lớp 3 buổi ở tương lai (mỗi tuần một buổi, 18:00).
insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, status_code, type_code)
select pg_temp.cid(c), (select id from app.branch where code = 'CS1'), n, current_date + n * 7, '18:00', '19:30', 'NHAP', 'CHINH'
  from unnest(array['LOPBT1', 'LOPBT2']) c, generate_series(1, 3) n;
-- Mỗi ghi danh chỉ mở ở một lớp (enrollment_class_open_uq): mỗi em một ghi danh cho mỗi lớp.
insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, delivery_mode_code, status_code, purchased_hours, gifted_hours)
select 'GDBT' || right(st.code, 1) || c, st.id, st.parent_id, st.branch_id, 'TOAN', 'OFF', 'DANG_HOC', 24, 0
  from app.student st, unnest(array['A', 'B']) c where st.code in ('HS995101', 'HS995102');
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
select e.id, pg_temp.cid(case right(e.code, 1) when 'A' then 'LOPBT1' else 'LOPBT2' end), e.branch_id, current_date from app.enrollment e where e.code like 'GDBT%';
-- Tài khoản học sinh HS99510 để thử cổng học tập.
insert into auth.users (id, aud, role, email) values ('00000000-0000-4000-8000-000000000951', 'authenticated', 'authenticated', 'hsbt01@bt.hoamatoan.invalid');
insert into app.user_account (id, display_name, login_name, branch_id, student_code, must_change_password)
values ('00000000-0000-4000-8000-000000000951', 'Giả hsbt01', 'hsbt01@bt.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), 'HS995101', false);
insert into app.user_role (user_id, role_code) values ('00000000-0000-4000-8000-000000000951', 'STUDENT');

-- ===== Điểm 1: cơ sở chưa bật Học tập thì không tự tạo =====
update app.feature_flag set enabled = false where module_code = 'HOC_TAP' and branch_id = (select id from app.branch where code = 'CS1');
select pg_temp.hw('LOPBT1', 1, 'Làm bài 1 đến 5');
select is(pg_temp.autocount('LOPBT1', 1), 0, 'Điểm 1: cơ sở tắt Học tập thì BTVN không thành bài LMS');
insert into app.feature_flag (module_code, branch_id, enabled) select 'HOC_TAP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true;

-- ===== Tạo mới (đúng) =====
select pg_temp.hw('LOPBT1', 1, 'Làm bài 1 đến 6');
select is(pg_temp.autocount('LOPBT1', 1), 1, 'Bật Học tập: lưu BTVN thì tạo đúng 1 bài LMS tự tạo');
select is((pg_temp.auto('LOPBT1', 1)).description, 'Làm bài 1 đến 6', 'Bài tự tạo lấy nội dung từ BTVN');
select is((pg_temp.auto('LOPBT1', 1)).title, 'BTVN buổi 1', 'Tiêu đề «BTVN buổi n»');
select is((pg_temp.auto('LOPBT1', 1)).due_at, app.session_starts_at(pg_temp.sess('LOPBT1', 2)), 'R-LMS-01: hạn mặc định là giờ vào buổi sau');
select is((pg_temp.auto('LOPBT1', 1)).visible_from, app.session_starts_at(pg_temp.sess('LOPBT1', 1)), 'Điểm 5: học sinh thấy từ giờ vào buổi giao');
select is((select count(*)::int from app.lms_assignment_target t where t.assignment_id = (pg_temp.auto('LOPBT1', 1)).id), 2, 'Cả lớp: 2 em đang học nhận bài');
select is(((pg_temp.auto('LOPBT1', 1)).allow_resubmit, (pg_temp.auto('LOPBT1', 1)).allow_late)::text, '(t,f)', 'Q4: mặc định Cho nộp lại bật, Nhận muộn tắt');

-- ===== Sửa BTVN khi chưa em nào nộp: cập nhật nội dung, giữ hạn =====
update app.lms_assignment set due_at = due_at + interval '1 day' where id = (pg_temp.auto('LOPBT1', 1)).id;
select pg_temp.hw('LOPBT1', 1, 'Làm bài 1 đến 8');
select is((pg_temp.auto('LOPBT1', 1)).description, 'Làm bài 1 đến 8', 'Sửa BTVN (chưa ai nộp): nội dung bài LMS đổi theo');
select is((pg_temp.auto('LOPBT1', 1)).due_at, app.session_starts_at(pg_temp.sess('LOPBT1', 2)) + interval '1 day', 'Hạn giáo viên đã đổi ở GV-17 được giữ, không bị ghi đè');
select is(pg_temp.autocount('LOPBT1', 1), 1, 'Lưu lại BTVN không sinh bài thứ hai');

-- ===== BTVN trống (R-V2-35): gỡ bài khi chưa ai nộp; có lại thì bật lại =====
select pg_temp.hw('LOPBT1', 1, null);
select is((pg_temp.auto('LOPBT1', 1)).status, 'DA_GO', 'R-V2-35: BTVN trống, chưa ai nộp thì gỡ bài tự tạo');
select pg_temp.hw('LOPBT1', 1, 'Làm lại bài 2');
select is((pg_temp.auto('LOPBT1', 1)).status, 'DANG_GIAO', 'Ghi lại BTVN thì bật lại đúng bài cũ');
select is(pg_temp.autocount('LOPBT1', 1), 1, 'Bật lại không tạo bài mới');

-- ===== Điểm 5: cổng học sinh ẩn bài trước giờ vào buổi =====
select pg_temp.claims('00000000-0000-4000-8000-000000000951');
select is((app.portal_assignments(pg_temp.sid('HS995101'), 'CAN_LAM') ->> 'total')::int, 0, 'Điểm 5: trước giờ vào buổi, học sinh KHÔNG thấy bài trong danh sách');
select is((app.portal_assignments(pg_temp.sid('HS995101'), 'CAN_LAM') -> 'counts' ->> 'CAN_LAM')::int, 0, 'Điểm 5: số đếm «Cần làm» cũng không tính bài chưa hiện');
select is(pg_temp.err($$select app.portal_assignment(pg_temp.sid('HS995101'), (pg_temp.auto('LOPBT1', 1)).id)$$), 'HMT_KHONG_CO_QUYEN', 'Điểm 5: mở thẳng chi tiết bài chưa hiện bị chặn');
update app.lms_assignment set visible_from = now() - interval '1 minute' where id = (pg_temp.auto('LOPBT1', 1)).id;
select is((app.portal_assignments(pg_temp.sid('HS995101'), 'CAN_LAM') ->> 'total')::int, 1, 'Tới giờ vào buổi: học sinh thấy bài');
select is((app.portal_assignment(pg_temp.sid('HS995101'), (pg_temp.auto('LOPBT1', 1)).id) -> 'assignment' ->> 'title'), 'BTVN buổi 1', 'Tới giờ: mở được chi tiết bài');

-- ===== Điểm 2, 3: đã có em nộp thì giữ nguyên =====
insert into app.lms_submission (assignment_id, student_id, attempt_count, submitted_at)
values ((pg_temp.auto('LOPBT1', 1)).id, pg_temp.sid('HS995101'), 1, now());
select pg_temp.hw('LOPBT1', 1, 'Nội dung mới sau khi có em nộp');
select is((pg_temp.auto('LOPBT1', 1)).description, 'Làm lại bài 2', 'Điểm 2: đã có em nộp, sửa BTVN không đổi nội dung bài LMS');
select pg_temp.hw('LOPBT1', 1, null);
select is((pg_temp.auto('LOPBT1', 1)).status, 'DANG_GIAO', 'Điểm 3: xoá BTVN khi đã có em nộp thì giữ bài LMS');

-- ===== Điểm 4: buổi cuối không có buổi sau thì không tự tạo =====
select pg_temp.hw('LOPBT1', 3, 'Bài về nhà buổi cuối');
select is(pg_temp.autocount('LOPBT1', 3), 0, 'Điểm 4: buổi cuối không có buổi sau thì không tự tạo bài (nhắc giáo viên vào GV-17)');

-- ===== Điểm 6: đã có bài giao tay thì không tạo trùng =====
insert into app.lms_assignment (class_id, session_id, branch_id, title, description, due_at, audience, origin)
select s.class_id, s.id, s.branch_id, 'Bài giao tay', 'Mô tả tay', now() + interval '3 days', 'CA_LOP', 'GIAO_RIENG' from app.class_session s where s.id = pg_temp.sess('LOPBT2', 1);
select pg_temp.hw('LOPBT2', 1, 'BTVN của buổi đã có bài giao tay');
select is(pg_temp.autocount('LOPBT2', 1), 0, 'Điểm 6: buổi đã có bài giao tay thì không tạo bài tự động trùng');

-- ===== Buổi đã huỷ không tạo =====
update app.class_session set status_code = 'HUY_KHONG_PHI' where id = pg_temp.sess('LOPBT2', 2);
select pg_temp.hw('LOPBT2', 2, 'BTVN buổi huỷ');
select is(pg_temp.autocount('LOPBT2', 2), 0, 'Buổi đã huỷ thì không tự tạo bài');


-- ===== Chú thích cho GV-06: app.session_btvn_lms_state (Trưởng cơ sở CS1 xem được mọi buổi của cơ sở) =====
insert into auth.users (id, aud, role, email) values ('00000000-0000-4000-8000-000000000952', 'authenticated', 'authenticated', 'bmbt@bt.hoamatoan.invalid');
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
values ('00000000-0000-4000-8000-000000000952', 'Giả bmbt', 'bmbt@bt.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false);
insert into app.user_role (user_id, role_code) values ('00000000-0000-4000-8000-000000000952', 'BRANCH_MANAGER');
select pg_temp.claims('00000000-0000-4000-8000-000000000952');
update app.feature_flag set enabled = true where module_code = 'HOC_TAP' and branch_id = (select id from app.branch where code = 'CS1');
select is(app.session_btvn_lms_state(pg_temp.sess('LOPBT1', 1)) ->> 'state', 'DA_CO_EM_NOP', 'Chú thích: bài đã có em nộp');
select is(app.session_btvn_lms_state(pg_temp.sess('LOPBT1', 3)) ->> 'state', 'KHONG_CO_BUOI_SAU', 'Chú thích: buổi cuối nhắc vào GV-17 chọn hạn');
select is(app.session_btvn_lms_state(pg_temp.sess('LOPBT2', 1)) ->> 'state', 'GIAO_TAY', 'Chú thích: buổi đã có bài giao tay');
select is(app.session_btvn_lms_state(pg_temp.sess('LOPBT1', 2)) ->> 'state', 'SAN_SANG', 'Chú thích: buổi có buổi sau, chưa có bài: sẽ tự tạo khi lưu');
update app.feature_flag set enabled = false where module_code = 'HOC_TAP' and branch_id = (select id from app.branch where code = 'CS1');
select is(app.session_btvn_lms_state(pg_temp.sess('LOPBT1', 1)) ->> 'state', 'TAT', 'Chú thích: cơ sở tắt Học tập thì không có chú thích');
select is(has_function_privilege('anon', 'app.session_btvn_lms_state(uuid)', 'execute'), false, 'Người chưa đăng nhập không đọc được trạng thái BTVN-LMS');

-- ===== Quyền gọi =====
select is(has_function_privilege('authenticated', 'app.sync_btvn_to_lms(uuid)', 'execute'), false, 'Hàm đồng bộ không mở cho người dùng gọi thẳng');
select is(has_function_privilege('anon', 'app.sync_btvn_to_lms(uuid)', 'execute'), false, 'Người chưa đăng nhập không gọi được hàm đồng bộ');

select * from finish();
rollback;
