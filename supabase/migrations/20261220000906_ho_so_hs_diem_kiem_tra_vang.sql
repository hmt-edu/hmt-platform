-- Migration 906 (Code A, 20/12/2026, thẻ 10.3): hồ sơ học sinh ở CRM không hiện điểm kiểm tra của em Vắng.
-- Làm gì: app.get_student_record (danh sách bài kiểm tra) và app.student_summary_base (ô điểm gần nhất) chỉ lấy điểm của em Đã làm bài,
--         cùng cách xác định với cổng Giáo viên (app.exam_work_status, mig 905). Phần còn lại của hai hàm chép nguyên bản mig 865.
-- Ai được gọi: như cũ (quyền Học sinh · Xem theo phạm vi). Không đổi quyền, không thêm bảng, cột, chỉ mục.
-- Luật: R-GV-04, R-V2-20.

CREATE OR REPLACE FUNCTION app.get_student_record(p_student_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  s app.student;
begin
  select * into s from app.student where id = p_student_id;
  if s.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy học sinh.');
  end if;
  if v_scope is null
     or (v_scope = 'DUOC_PHAN_CONG' and not exists (select from app.enrollment e2 join app.enrollment_class ec2 on ec2.enrollment_id = e2.id
                                                     where e2.student_id = s.id and ec2.end_date is null and app.is_assigned_to_class(ec2.class_id)))
     or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and not app.in_my_branches(s.branch_id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh này.');
  end if;
  return jsonb_build_object(
    'id', s.id, 'code', s.code, 'legacy_ref', s.legacy_ref, 'full_name', s.full_name, 'birth_date', s.birth_date, 'birth_year', s.birth_year,
    'grade', s.grade, 'school', s.school, 'goal', s.goal, 'gender', s.gender,
    'branch_code', (select b.code from app.branch b where b.id = s.branch_id),
    'status', app.student_status(s.id), 'record_status', s.record_status, 'merged_into_id', s.merged_into_id,
    'created_at', s.created_at, 'updated_at', s.updated_at,
    'parent', (select jsonb_build_object('id', p.id, 'code', p.code, 'full_name', p.full_name, 'phone', case when v_scope = 'DUOC_PHAN_CONG' then null else p.phone end) from app.parent p where p.id = s.parent_id),
    'studying_at', coalesce((select jsonb_agg(distinct eb.code order by eb.code) from app.enrollment e join app.branch eb on eb.id = e.branch_id
                              where e.student_id = s.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')), '[]'::jsonb),
    'enrollments', coalesce((select jsonb_agg(jsonb_build_object(
                     'id', e.id, 'code', e.code, 'subject_code', e.subject_code,
                     'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = e.subject_code),
                     'status_code', e.status_code,
                     'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'ENROLLMENT_STATUS' and ci.code = e.status_code),
                     'class_id', c.id, 'class_code', c.code, 'hours_left', app.enrollment_hours_balance(e.id)) order by e.created_at desc)
                       from app.enrollment e
                       left join lateral (select c2.* from app.enrollment_class ec join app.class c2 on c2.id = ec.class_id
                                           where ec.enrollment_id = e.id and ec.end_date is null limit 1) c on true
                      where e.student_id = s.id), '[]'::jsonb),
    'attendance_summary', coalesce((select jsonb_object_agg(x.status, x.n) from (
                     select coalesce(sa.teacher_status_code, 'CHUA') as status, count(*) as n from app.session_attendance sa
                      where sa.student_id = s.id and sa.is_active group by 1) x), '{}'::jsonb),
    'attendance', coalesce((select jsonb_agg(jsonb_build_object(
                     'session_date', y.session_date, 'start_time', y.start_time, 'class_code', y.class_code, 'session_status', y.session_status, 'status', y.status) order by y.session_date desc, y.start_time desc)
                       from (select cs.session_date, cs.start_time, c.code as class_code, cs.status_code as session_status, sa.teacher_status_code as status
                               from app.session_attendance sa join app.class_session cs on cs.id = sa.session_id join app.class c on c.id = cs.class_id
                              where sa.student_id = s.id and sa.is_active order by cs.session_date desc, cs.start_time desc limit 20) y), '[]'::jsonb), -- allow-number: 20 buổi gần nhất trên hồ sơ
    'exam_scores', coalesce((select jsonb_agg(jsonb_build_object(
                     'session_date', z.session_date, 'class_code', z.class_code, 'total_score', z.total_score, 'max_score', z.max_score) order by z.session_date desc)
                       from (select cs.session_date, c.code as class_code, es.total_score, se.max_score
                               from app.exam_score es join app.session_attendance sa on sa.id = es.attendance_id join app.class_session cs on cs.id = es.session_id
                               join app.class c on c.id = cs.class_id left join app.session_exam se on se.session_id = es.session_id
                              -- Luật R-GV-04: em vắng buổi kiểm tra thì điểm (nếu còn trong dữ liệu) không hiện; thầy cô xác nhận Đã làm bài thì hiện (mig 905).
                              where sa.student_id = s.id and es.graded and sa.is_active and app.exam_work_status(sa.teacher_status_code, es.work_status_code) = 'DA_LAM'
                              order by cs.session_date desc limit 20) z), '[]'::jsonb), -- allow-number: 20 bài kiểm tra gần nhất
    'tests', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'code', t.code, 'status_code', t.status_code, 'scheduled_at', t.scheduled_at, 'score', t.score) order by t.created_at desc)
                         from app.student_test t where t.student_id = s.id), '[]'::jsonb),
    'counts', jsonb_build_object(
      'enrollments', (select count(*) from app.enrollment e where e.student_id = s.id),
      'classes', (select count(*) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.student_id = s.id and ec.end_date is null),
      'tests', (select count(*) from app.student_test t where t.student_id = s.id)));
end;
$function$;

CREATE OR REPLACE FUNCTION app.student_summary_base(p_student_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  s app.student;
  v_class app.class;
  v_care boolean;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  select * into s from app.student where id = p_student_id;
  if s.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy học sinh.');
  end if;
  if v_scope is null
     or (v_scope = 'DUOC_PHAN_CONG' and not app.student_assigned_to_me(s.id))
     or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and not app.in_my_branches(s.branch_id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh này.');
  end if;
  v_care := v_scope <> 'DUOC_PHAN_CONG';
  -- Lớp đang học: lớp của ghi danh còn hiệu lực, vào gần nhất.
  select c.* into v_class
    from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null join app.class c on c.id = ec.class_id
   where e.student_id = s.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
   order by ec.start_date desc, c.code limit 1;
  return jsonb_build_object(
    'branch_id', s.branch_id,
    'upsale_id', app.record_upsale(array[s.id]),
    'class', case when v_class.id is not null then jsonb_build_object('id', v_class.id, 'code', v_class.code,
               'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = v_class.subject_catalog and ci.code = v_class.subject_code)) end,
    'next_session', (select jsonb_build_object('session_date', cs.session_date, 'start_time', cs.start_time, 'branch_code', b.code)
                       from app.class_session cs join app.class c on c.id = cs.class_id join app.branch b on b.id = c.branch_id
                      where cs.class_id = v_class.id and cs.session_date >= v_today and cs.status_code = 'NHAP'
                      order by cs.session_date, cs.start_time limit 1),
    'hours_left', (select sum(app.enrollment_hours_balance(e.id)) from app.enrollment e
                    where e.student_id = s.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')),
    'expiring', exists (select from app.record_expiring(array[s.id])),
    'attendance', app.student_attendance_summary(s.id, s.branch_id),
    'last_score', (select jsonb_build_object('score', es.total_score, 'max_score', se.max_score, 'session_date', cs.session_date)
                     from app.exam_score es join app.session_attendance sa on sa.id = es.attendance_id
                     join app.class_session cs on cs.id = es.session_id left join app.session_exam se on se.session_id = es.session_id
                    -- Luật R-GV-04: điểm gần nhất chỉ lấy bài của buổi em Đã làm bài (mig 905).
                    where sa.student_id = s.id and es.graded and sa.is_active and app.exam_work_status(sa.teacher_status_code, es.work_status_code) = 'DA_LAM'
                    order by cs.session_date desc, cs.start_time desc limit 1),
    'care_staff', case when v_care and v_class.cskh_id is not null then
        jsonb_build_object('name', app.staff_display_name(v_class.cskh_id), 'branch_code', (select b.code from app.branch b where b.id = v_class.branch_id)) end,
    'tickets', case when v_care then app.record_ticket_counts(null, s.id) end,
    'last_contact', app.record_last_contact('STUDENT', array[s.id]),
    'missing_review', app.record_missing_review(array[s.id], s.branch_id),
    'days_since_created', v_today - (s.created_at at time zone 'Asia/Ho_Chi_Minh')::date,
    'contact_visible', v_care and app.can_see_note_target('STUDENT', s.id),
    'stale_days', app.get_setting_int('contact_stale_days', s.branch_id),
    'absence_limit', app.get_setting_int('absence_streak_sessions', s.branch_id));
end;
$function$;
