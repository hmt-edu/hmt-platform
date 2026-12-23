-- Mig 892 (Code A, việc 6.7, Chat duyệt 21:53 17/12/2026): khoá `graded` = số em có trạng thái CHỐT BTVN, để HIỂN THỊ «Đã chấm n/N».
-- QUAN TRỌNG, đừng nhầm lại: `done` = số em có MỘT trạng thái bất kỳ (kể cả «Nộp sau» đặt sẵn cho em vắng hôm nay): đó là ĐIỀU KIỆN HOÀN TẤT BUỔI
-- (anh Trường chốt 00:17 16/12), KHÔNG đổi. `graded` = số em có trạng thái chốt (Đã chấm, Làm chưa xong, Không làm, Không áp dụng; «Nộp sau» và chưa
-- chọn là CHƯA): chỉ để hiển thị, một nguồn từ máy chủ cho đầu màn Chấm BTVN, Danh sách Lịch dạy, Tổng quan buổi.
-- Chỉ thêm khoá jsonb vào bốn hàm (bản trước): app.homework_progress, app.homework_grading_sheet (20261216000888), app.session_progress
-- (20261130000732), app.session_overview_base (20261214000873). Không đổi quyền, luật, bảng, chỉ mục.

-- app.homework_progress: bản trước 20261216000888; thêm khoá graded.
create or replace function app.homework_progress(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_prev app.class_session;
  v_hw text;
  v_present integer;
  v_done integer;
  v_graded integer;
  v_missing jsonb;
begin
  v_prev := app.previous_session(p_session_id);
  -- Luật R-V2-35: buổi đầu lớp, buổi trước không giao thì bỏ qua bước này.
  if v_prev.id is null then
    return jsonb_build_object('state', 'DAU_LOP', 'present', 0, 'done', 0, 'graded', 0, 'missing', '[]'::jsonb, 'prev_session_id', null, 'prev_session_no', null);
  end if;
  select homework_text into v_hw from app.session_content where session_id = v_prev.id;
  if v_hw is null then
    return jsonb_build_object('state', 'KHONG_GIAO', 'present', 0, 'done', 0, 'graded', 0, 'missing', '[]'::jsonb, 'prev_session_id', v_prev.id, 'prev_session_no', v_prev.session_no);
  end if;
  -- Luật «đủ» (anh chốt 00:17): mỗi em cả lớp có MỘT trạng thái bất kỳ; chỉ em chưa có trạng thái (kể cả đặt sẵn) mới tính thiếu.
  select count(*), count(*) filter (where r.has_result or r.default_status is not null),
         -- `graded` (mig 892): trạng thái chốt, chỉ để hiển thị; «Nộp sau» đặt sẵn và chưa chọn là chưa.
         count(*) filter (where r.default_status = 'KHONG_AP_DUNG'
                             or exists (select from app.homework_result hr where hr.session_id = v_prev.id and hr.student_id = r.student_id
                                           and hr.status_code in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM', 'KHONG_AP_DUNG'))),
         coalesce((select jsonb_agg(m.full_name) from (
                     select x.full_name from app.homework_roster(p_session_id, v_prev.id) x
                      where not x.has_result and x.default_status is null order by x.full_name limit 10) m), '[]'::jsonb) -- allow-number: tối đa 10 tên em còn thiếu hiện trên màn
    into v_present, v_done, v_graded, v_missing
    from app.homework_roster(p_session_id, v_prev.id) r;
  return jsonb_build_object('state', 'CAN_CHAM', 'present', v_present, 'done', v_done, 'graded', v_graded, 'missing', v_missing, 'prev_session_id', v_prev.id, 'prev_session_no', v_prev.session_no);
end;
$$;

-- app.homework_grading_sheet: bản trước 20261216000888; thêm khoá graded.
create or replace function app.homework_grading_sheet(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  c app.class;
  v_hw jsonb;
  v_prev app.class_session;
  v_text text;
  v_students jsonb;
  v_class jsonb;
  v_absent jsonb;
  v_late jsonb;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  select * into c from app.class where id = s.class_id;
  v_hw := app.homework_progress(s.id);
  if (v_hw ->> 'state') = 'CAN_CHAM' then
    select * into v_prev from app.class_session where id = (v_hw ->> 'prev_session_id')::uuid;
    select homework_text into v_text from app.session_content where session_id = v_prev.id;
    -- Mig 888: cả lớp, em vắng hôm nay có cờ và trạng thái đặt sẵn Nộp sau.
    select coalesce(jsonb_agg(jsonb_build_object(
             'student_id', r.student_id, 'full_name', r.full_name, 'attendance_code', r.attendance_code,
             'attendance_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'ATTENDANCE_STATUS' and ci.code = r.attendance_code),
             'absent_at_assignment', r.absent_at_assignment, 'absent_today', r.absent_today, 'default_status', r.default_status,
             'result', (select jsonb_build_object('status_code', hr.status_code, 'score', hr.score, 'note', hr.note, 'version', hr.version)
                          from app.homework_result hr where hr.session_id = v_prev.id and hr.student_id = r.student_id))
           order by r.full_name), '[]'::jsonb)
      into v_class
      from app.homework_roster(s.id, v_prev.id) r;
    -- Như mig 805: em có mặt hôm nay.
    select coalesce(jsonb_agg(x order by x ->> 'full_name'), '[]'::jsonb)
      into v_students
      from jsonb_array_elements(v_class) x
     where x ->> 'attendance_code' in ('CO_MAT', 'DI_MUON');
    -- Như mig 805: em vắng hôm nay mà có mặt buổi giao bài.
    select coalesce(jsonb_agg(jsonb_build_object('student_id', x -> 'student_id', 'full_name', x -> 'full_name',
                                                 'attendance_code', x -> 'attendance_code', 'attendance_name', x -> 'attendance_name')
                    order by x ->> 'full_name'), '[]'::jsonb)
      into v_absent
      from jsonb_array_elements(v_class) x
     where (x ->> 'absent_today')::boolean and not (x ->> 'absent_at_assignment')::boolean;
  else
    v_students := '[]'::jsonb;
    v_class := '[]'::jsonb;
    v_absent := '[]'::jsonb;
  end if;
  v_late := app.homework_late_items(s.id);
  return jsonb_build_object(
    'state', v_hw ->> 'state',
    'session', jsonb_build_object('session_id', s.id, 'status_code', s.status_code, 'session_no', s.session_no, 'session_date', s.session_date,
                                  'start_time', s.start_time, 'end_time', s.end_time, 'class_code', c.code,
                                  'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code)),
    'prev', case when v_prev.id is null then null
                 else jsonb_build_object('session_id', v_prev.id, 'session_no', v_prev.session_no, 'session_date', v_prev.session_date, 'homework_text', v_text) end,
    'students', v_students, 'class_students', v_class, 'absent_now', v_absent, 'late', v_late,
    'present', (v_hw ->> 'present')::integer, 'done', (v_hw ->> 'done')::integer, 'graded', (v_hw ->> 'graded')::integer);
end;
$$;

-- app.session_progress: bản trước 20261130000732; thêm khoá homework_graded.
create or replace function app.session_progress(p_session app.class_session)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_exam boolean := app.session_is_exam(p_session);
  v_att_total integer;
  v_att_done integer;
  v_present integer;
  v_reviewed integer;
  v_exported integer;
  v_mismatch integer;
  v_hw jsonb;
  v_report app.session_class_report;
begin
  select count(*),
         count(*) filter (where a.teacher_status_code is not null),
         count(*) filter (where a.present),
         count(*) filter (where a.present and a.reviewed),
         count(*) filter (where a.present and a.exported),
         count(*) filter (where a.teacher_status_code is not null and a.ops_status_code is not null
                            and a.ops_status_code <> a.teacher_status_code)
    into v_att_total, v_att_done, v_present, v_reviewed, v_exported, v_mismatch
    from (
      select sa.teacher_status_code, sa.ops_status_code,
             sa.teacher_status_code in ('CO_MAT', 'DI_MUON') as present,
             -- Luật R-V2-20: buổi kiểm tra đủ khi em đã được chấm điểm.
             -- Luật R-V2-19, R-GV-04: buổi thường đủ khi có tiêu chí đang bật và không còn ô Chưa đánh giá.
             case when v_exam then exists (select from app.exam_score es where es.attendance_id = sa.id and es.graded)
                  else exists (select from app.session_review_criterion rc where rc.session_id = sa.session_id and rc.enabled)
                       and not exists (select from app.session_review_criterion rc
                                        where rc.session_id = sa.session_id and rc.enabled
                                          and not exists (select from app.session_review_score sc
                                                           where sc.attendance_id = sa.id and sc.session_criterion_id = rc.id
                                                             and sc.state <> 'CHUA_DANH_GIA')) end as reviewed,
             -- Luật R-V2-38: một cờ Đã xuất cho mỗi em mỗi buổi.
             coalesce((select r.exported from app.session_student_review r where r.attendance_id = sa.id), false) as exported
        from app.session_attendance sa
       where sa.session_id = p_session.id and sa.is_active
    ) a;
  -- Luật R-GV-10, R-GV-11, R-V2-35: chấm BTVN buổi trước chỉ khi buổi trước có giao.
  v_hw := app.homework_progress(p_session.id);
  -- Luật «Báo cáo lớp» (BA Cổng GV 7.5, C-30-05): cờ mức buổi. Hạn gửi tính ở session_labels: hàm này còn được trigger ghi giờ gọi
  -- dưới vai không đọc được tham số.
  select * into v_report from app.session_class_report r where r.session_id = p_session.id;
  return jsonb_build_object(
    'attendance_done', v_att_done, 'attendance_total', v_att_total,
    'content_done', v_exam or app.session_has_content(p_session.id),
    'review_done', v_reviewed, 'review_total', v_present, 'is_exam', v_exam,
    'homework_state', v_hw ->> 'state',
    'homework_done', case when v_hw ->> 'state' = 'CAN_CHAM' then (v_hw ->> 'done')::integer else 0 end,
    'homework_total', case when v_hw ->> 'state' = 'CAN_CHAM' then (v_hw ->> 'present')::integer else 0 end,
    'homework_graded', case when v_hw ->> 'state' = 'CAN_CHAM' then (v_hw ->> 'graded')::integer else 0 end,
    'exported_done', v_exported, 'exported_total', v_present,
    'class_report_exported_at', v_report.last_exported_at,
    'class_report_exported_by_name', case when v_report.id is not null then app.staff_display_name(v_report.last_exported_by) end,
    'mismatch', v_mismatch);
end;
$$;

-- app.session_overview_base: bản trước 20261214000873; thêm khoá homework_graded.
create or replace function app.session_overview_base(p_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s app.class_session;
  c app.class;
  v_total integer;
  v_marked integer;
  v_homework text;
  v_lines jsonb;
  v_scored integer;
  v_exam jsonb;
  v_present integer;
  v_graded integer;
  v_missing jsonb;
  v_hw jsonb;
  v_mode text;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  select * into c from app.class where id = s.class_id;
  select count(*), count(teacher_status_code) into v_total, v_marked
    from app.session_attendance where session_id = s.id and is_active;
  select coalesce(jsonb_agg(l.line_text order by l.sort_order), '[]'::jsonb) into v_lines
    from app.session_content_line l where l.session_id = s.id and l.is_active;
  select homework_text, homework_mode into v_homework, v_mode from app.session_content where session_id = s.id;
  -- Buổi Kiểm tra: phạm vi kiến thức, điểm tối đa, cách nhập điểm do vận hành đặt (set_exam_config); giáo viên chỉ xem. Chưa đặt thì null.
  select jsonb_build_object('scope_text', e.scope_text, 'max_score', e.max_score, 'entry_mode', e.entry_mode,
                            'max_memory', e.max_memory, 'max_understand', e.max_understand, 'max_apply', e.max_apply)
    into v_exam from app.session_exam e where e.session_id = s.id;
  -- Số ô nhận xét đã chấm: màn GV-06 báo "sửa nội dung sau khi đã chấm" (điểm 9 tiêu chí không đổi khi sửa dòng nội dung, Q-245).
  select count(*) into v_scored from app.session_review_score where session_id = s.id and state <> 'CHUA_DANH_GIA';
  -- Bước chấm của GV-04 (R-GV-04, R-V2-20): em có mặt (Có mặt, Đi muộn) đã chấm đủ. Buổi thường: mọi tiêu chí đang bật đều có điểm hoặc trạng thái khác "Chưa đánh giá".
  -- Buổi Kiểm tra: đã chấm điểm. Kèm tên tối đa 10 em còn thiếu (giáo viên được thấy tên em trong lớp mình, R-GV-13).
  with present as (
    select sa.id, st.full_name,
           case when app.session_is_exam(s) then exists (select from app.exam_score es where es.attendance_id = sa.id and es.graded)
                else exists (select from app.session_review_criterion rc where rc.session_id = sa.session_id and rc.enabled)
                     and not exists (select from app.session_review_criterion rc
                                      where rc.session_id = sa.session_id and rc.enabled
                                        and not exists (select from app.session_review_score sc
                                                         where sc.attendance_id = sa.id and sc.session_criterion_id = rc.id and sc.state <> 'CHUA_DANH_GIA')) end as complete
      from app.session_attendance sa join app.student st on st.id = sa.student_id
     where sa.session_id = s.id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
  )
  select count(*), count(*) filter (where complete),
         coalesce((select jsonb_agg(m.full_name) from (select full_name from present where not complete order by full_name limit 10) m), '[]'::jsonb) -- allow-number: tối đa 10 tên em còn thiếu hiện trên màn
    into v_present, v_graded, v_missing from present;
  -- Bước chấm BTVN buổi trước (GV-04, GV-08, R-V2-35, R-GV-11): tiến độ do app.homework_progress tính (DAU_LOP, KHONG_GIAO: bỏ qua, không chặn).
  v_hw := app.homework_progress(s.id);
  return jsonb_build_object(
    'session_id', s.id, 'status_code', s.status_code, 'type_code', s.type_code, 'review_form', s.review_form,
    'type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = s.type_code),
    'class_code', c.code,
    'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
    'session_no', s.session_no, 'session_date', s.session_date, 'start_time', s.start_time, 'end_time', s.end_time,
    'attendance_total', v_total, 'attendance_marked', v_marked,
    'content_lines', jsonb_array_length(v_lines), 'has_content', app.session_has_content(s.id),
    'lines', v_lines, 'homework_text', v_homework, 'homework_mode', v_mode,
    -- Nhận xét chung cả lớp (BA 7.2), null = chưa viết.
    'class_comment', (select sc.class_comment from app.session_content sc where sc.session_id = s.id), 'review_scored', v_scored, 'exam', v_exam,
    'grading_present', v_present, 'grading_done', v_graded, 'grading_missing', v_missing, 'prev_homework_state', v_hw ->> 'state', 'homework_present', (v_hw ->> 'present')::integer, 'homework_done', (v_hw ->> 'done')::integer, 'homework_graded', (v_hw ->> 'graded')::integer,
    'homework_missing', v_hw -> 'missing', 'prev_session_no', (v_hw ->> 'prev_session_no')::integer,
    -- Số phiên bản để chặn ghi đè (Q-243): giao diện gửi lại giá trị này khi lưu; 0 = chưa có nội dung nào.
    'content_version', coalesce((select sc.version from app.session_content sc where sc.session_id = s.id), 0),
    'deadline_at', app.session_ends_at(s.id) + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', s.branch_id)::integer),
    'pending_reason', case when s.status_code = 'DONE' then null else app.session_pending_reason(s.id) end,
    -- Dấu Đúng hạn/Trễ hạn do hệ thống đóng lúc Done (R-GV-05); buổi chưa Done hoặc Done trước khi có cột thì null.
    'completion', case when s.completion_stamped_at is null then null
                       else jsonb_build_object('late', s.completion_late, 'late_hours', s.completion_late_hours, 'stamped_at', s.completion_stamped_at) end);
end;
$function$;
