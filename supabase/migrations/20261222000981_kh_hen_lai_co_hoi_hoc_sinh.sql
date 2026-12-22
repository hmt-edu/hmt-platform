-- Mig 981 (Chat 21:20 22/12, Soi UX Khách hàng dòng 6, 11).
-- (1) Danh mục CONTACT_RESULT: thuộc tính extra.requires_next («bắt buộc hẹn lại»), bật sẵn cho HEN_GOI_LAI (Hẹn gọi lại).
--     app.log_contact chặn khi kết quả có cờ mà không có giờ hẹn lần sau (HMT_CAN_HEN_LAN_SAU); có giờ thì tự tạo lịch hẹn (R-CRM-42, như cũ).
--     Không viết cứng mã kết quả trong hàm: đọc cờ ở danh mục, Admin bật/tắt cho kết quả khác được.
-- (2) app.get_student_record: thêm số cơ hội gắn em (người xem thấy được) và id cơ hội gần nhất, cho ô đếm «Cơ hội» trên hồ sơ học sinh.
--     «Điểm gần nhất» lấy cả điểm phiếu test: giao diện dùng mảng tests đã có sẵn trong bản ghi, không đổi hàm tóm tắt.
-- Không thêm chỉ mục: cơ hội nối em qua prospect_student (mig 043 bỏ cột opportunity.student_id); prospect_student(student_id) đã có chỉ mục
-- prospect_student_student_idx; catalog_item tra theo khoá chính.

select set_config('hmt.migration', 'on', false);
update app.catalog_item set extra = extra || '{"requires_next": true}'::jsonb
 where catalog_code = 'CONTACT_RESULT' and code = 'HEN_GOI_LAI';
select set_config('hmt.migration', '', false);

-- app.log_contact: chép nguyên bản 694 (bản mới nhất), chỉ thêm luật «bắt buộc hẹn lại».
create or replace function app.log_contact(
  p_entity_type text, p_entity_id uuid, p_channel_code text, p_result_code text, p_body text,
  p_next_at timestamptz default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_note uuid;
begin
  -- Luật R-CRM-43: chỉ hồ sơ phụ huynh, học sinh.
  if p_entity_type is null or p_entity_type not in ('PARENT', 'STUDENT') then
    perform app.raise_error('HMT_LOAI_BAN_GHI_SAI', 'Chỉ ghi nhận liên hệ trên hồ sơ phụ huynh, học sinh.');
  end if;
  if p_channel_code is null or p_result_code is null or btrim(coalesce(p_body, '')) = '' then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn kênh, kết quả và nhập nội dung liên hệ.');
  end if;
  perform app.assert_catalog_code_active('CONTACT_CHANNEL', p_channel_code);
  perform app.assert_catalog_code_active('CONTACT_RESULT', p_result_code);
  -- Luật (mig 981, Soi UX KH dòng 6): kết quả có cờ «bắt buộc hẹn lại» (danh mục CONTACT_RESULT, extra.requires_next; bật sẵn
  -- cho «Hẹn gọi lại») thì phải có giờ hẹn lần sau; khi có, hàm tự tạo lịch hẹn như R-CRM-42 bên dưới.
  if p_next_at is null and exists (select from app.catalog_item ci
                                    where ci.catalog_code = 'CONTACT_RESULT' and ci.code = p_result_code
                                      and coalesce((ci.extra ->> 'requires_next')::boolean, false)) then
    perform app.raise_error('HMT_CAN_HEN_LAN_SAU', 'Kết quả này cần hẹn lần sau: chọn ngày và giờ gọi lại.');
  end if;
  -- Quyền: dùng lại luật thêm ghi chú.
  v_note := app.add_note(p_entity_type, p_entity_id, p_body);
  -- Luật: hồ sơ đã gộp chỉ xem.
  if exists (select from app.parent where p_entity_type = 'PARENT' and id = p_entity_id and record_status = 'DA_GOP')
     or exists (select from app.student where p_entity_type = 'STUDENT' and id = p_entity_id and record_status = 'DA_GOP') then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Hồ sơ này đã gộp vào bản khác, không ghi nhận liên hệ được.');
  end if;
  update app.note set contact_channel_code = p_channel_code, contact_result_code = p_result_code where id = v_note;
  -- Luật R-CRM-42: hẹn lần sau là lịch hẹn gắn chính hồ sơ này, người ghi phụ trách. Kênh «Khác» hẹn bằng Gọi điện.
  if p_next_at is not null then
    if p_next_at <= now() then
      perform app.raise_error('HMT_HEN_LAN_SAU_QUA_KHU', 'Hẹn lần sau phải sau thời điểm hiện tại.');
    end if;
    perform app.create_appointment(
      null, case when p_channel_code in ('ZALO', 'GAP_TRUC_TIEP') then p_channel_code else 'GOI_DIEN' end, p_next_at,
      'Liên hệ lại', null, auth.uid(), null,
      case when p_entity_type = 'PARENT' then p_entity_id end,
      case when p_entity_type = 'STUDENT' then p_entity_id end);
  end if;
  return v_note;
end;
$$;

-- app.get_student_record: chép nguyên bản 950 (bản mới nhất), chỉ thêm counts.opportunities và last_opportunity_id.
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
    'grade', app.student_grade(s.birth_year, s.branch_id), 'school', s.school, 'goal', s.goal, 'gender', s.gender,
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
      'tests', (select count(*) from app.student_test t where t.student_id = s.id),
      -- Mig 981 (Soi UX KH dòng 11): số cơ hội gắn em mà người xem thấy được.
      -- Cơ hội gắn em qua danh sách em của cơ hội (app.prospect_student).
      'opportunities', (select count(distinct o.id) from app.prospect_student ps join app.opportunity o on o.id = ps.opportunity_id
                         where ps.student_id = s.id and app.can_see_note_target('OPPORTUNITY', o.id))),
    -- Mig 981: cơ hội gần nhất người xem thấy được, để ô đếm «Cơ hội» mở thẳng.
    'last_opportunity_id', (select o.id from app.prospect_student ps join app.opportunity o on o.id = ps.opportunity_id
                             where ps.student_id = s.id and app.can_see_note_target('OPPORTUNITY', o.id)
                             order by o.created_at desc limit 1));
end;
$function$;

-- app.student_summary_base: chép nguyên bản 906 (bản mới nhất), chỉ đổi last_score (thêm điểm phiếu test và nguồn).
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
    -- Mig 981 (Soi UX KH dòng 11): điểm gần nhất lấy cả bài kiểm tra trong lớp (R-GV-04: chỉ bài em Đã làm, mig 905) và điểm phiếu
    -- test đầu vào; ghi nguồn (EXAM: Bài kiểm tra, TEST: Bài test) để giao diện ghi nhãn. Bài trong lớp dùng giờ buổi (giờ Việt Nam).
    'last_score', (select jsonb_build_object('score', x.score, 'max_score', x.max_score, 'session_date', x.at::date, 'source', x.source)
                     from (select es.total_score as score, se.max_score,
                                  (cs.session_date + cs.start_time) as at, 'EXAM'::text as source
                             from app.exam_score es join app.session_attendance sa on sa.id = es.attendance_id
                             join app.class_session cs on cs.id = es.session_id left join app.session_exam se on se.session_id = es.session_id
                            where sa.student_id = s.id and es.graded and sa.is_active and app.exam_work_status(sa.teacher_status_code, es.work_status_code) = 'DA_LAM'
                           union all
                           select t.score, null::numeric, (t.scheduled_at at time zone 'Asia/Ho_Chi_Minh'), 'TEST'
                             from app.student_test t
                            where t.student_id = s.id and t.score is not null and t.scheduled_at is not null) x
                    order by x.at desc limit 1),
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
