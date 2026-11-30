-- Migration 766 (Code A, 30/11/2026, thẻ A-30-98, Chat cấp số 22:50): đầu trang Chi tiết lớp cổng Giáo viên (khung GV2-05_chi_tiet_lop) cần
-- nhãn trạng thái lớp và ngày khai giảng. Thêm hai khoá 'start_date', 'state' vào phần 'class' của app.teacher_class_overview.
-- 'state' cùng công thức với app.teacher_my_classes (mig 745/761). Thân hàm lấy từ pg_get_functiondef trên DB đủ migration, chỉ thêm hai khoá.
-- Quyền, chữ ký, grant giữ nguyên (R-GV-08, R-GV-13).

CREATE OR REPLACE FUNCTION app.teacher_class_overview(p_class_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c app.class;
  v_hours integer;
  v_result jsonb;
begin
  select * into c from app.class where id = p_class_id;
  -- Luật R-GV-08: chỉ lớp được phân công cho người gọi (lớp không tồn tại cũng trả cùng một lỗi, không lộ lớp của người khác).
  if c.id is null or app.permission_scope('CLASS', 'XEM') is null or not app.is_assigned_to_class(c.id) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp này hoặc lớp không tồn tại.');
  end if;
  v_hours := app.get_setting_int('teacher_session_complete_hours', c.branch_id)::integer;
  select jsonb_build_object(
    'class', jsonb_build_object(
      'id', c.id, 'code', c.code, 'total_sessions', c.total_sessions, 'curriculum_ref', c.curriculum_ref,
      -- 766: ngày khai giảng và trạng thái lớp, cùng công thức với danh sách lớp (app.teacher_my_classes).
      'start_date', c.start_date,
      'state', case when c.status_code = 'DA_DONG' then 'DA_KET_THUC'
                    when c.start_date > (now() at time zone 'Asia/Ho_Chi_Minh')::date then 'CHUA_KHAI_GIANG' else 'DANG_HOC' end,
      'grade_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'GRADE' and ci.code = c.grade_code),
      'branch_name', (select b.name from app.branch b where b.id = c.branch_id),
      'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
      'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.class_type_code),
      'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = c.level_code)),
    -- Luật R-GV-13: chỉ tên giáo viên, trợ giảng, phòng; không có thông tin phụ huynh.
    'slots', coalesce((select jsonb_agg(jsonb_build_object(
                'weekday', sl.weekday, 'start_time', sl.start_time, 'end_time', sl.end_time,
                'room_name', (select r.name from app.room r where r.id = sl.room_id),
                'teacher_name', app.staff_display_name(sl.teacher_id), 'assistant_name', app.staff_display_name(sl.assistant_id))
                order by sl.weekday, sl.start_time)
                from app.class_slot sl where sl.class_id = c.id and sl.is_active), '[]'::jsonb),
    -- Luật R-GV-13: học sinh chỉ gồm tên, mã, điểm danh, điểm tiêu chí.
    'students', coalesce((select jsonb_agg(jsonb_build_object(
                'student_id', st.id, 'student_code', st.code, 'full_name', st.full_name,
                'attendance_marked', (select count(*) from app.session_attendance sa
                                       where sa.class_id = c.id and sa.student_id = st.id and sa.is_active and sa.teacher_status_code is not null),
                'attendance_present', (select count(*) from app.session_attendance sa
                                        where sa.class_id = c.id and sa.student_id = st.id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')),
                -- Luật R-GV-02, R-GV-03, R-GV-04: chỉ điểm Đã đánh giá, tiêu chí đang bật, em có mặt; không làm tròn.
                'avg_score', (select avg(sc.score)::numeric
                                from app.session_review_score sc
                                join app.session_review_criterion rc on rc.id = sc.session_criterion_id
                                join app.session_attendance sa on sa.id = sc.attendance_id
                               where sa.class_id = c.id and sa.student_id = st.id and rc.enabled and sc.state = 'DA_DANH_GIA'
                                 and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')))
                order by st.full_name, st.id)
                from (select distinct e.student_id from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                       where ec.class_id = c.id and ec.end_date is null) x
                join app.student st on st.id = x.student_id), '[]'::jsonb),
    'sessions', coalesce((select jsonb_agg(jsonb_build_object(
                'id', y.id, 'session_no', y.session_no, 'session_date', y.session_date, 'start_time', y.start_time, 'end_time', y.end_time,
                'status_code', y.status_code, 'type_code', y.type_code,
                'type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = y.type_code),
                'deadline_at', y.deadline_at,
                -- Buổi DONE: null (không dùng updated_at). Chỉ buổi chưa Done mà quá hạn mới có nhãn.
                'timeliness', case when y.status_code in ('NHAP', 'DA_CHOT') and y.deadline_at < now() then 'TRE_HAN' else null end,
                'homework_text', (select sc2.homework_text from app.session_content sc2 where sc2.session_id = y.id))
                order by y.session_date desc, y.start_time desc)
                from (select s.*, app.session_ends_at(s.id) + make_interval(hours => v_hours) as deadline_at
                        from app.class_session s where s.class_id = c.id and s.status_code <> 'DA_THAY'
                       order by s.session_date desc, s.start_time desc limit 100) y), '[]'::jsonb)) -- allow-number: tối đa 100 buổi hiện trên màn lớp (như hồ sơ lớp)
    into v_result;
  return v_result;
end;
$function$;
