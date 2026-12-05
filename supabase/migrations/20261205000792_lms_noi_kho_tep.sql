-- Migration 792 (C-1205-06, VỪA): nối kho tệp cho LMS. (1) app.lms_grading_sheet (GV-18) trả thêm mã tệp, lần nộp, cờ ảnh thu nhỏ cho từng trang bài nộp;
-- (2) app.portal_assignment (HT-03) trả tệp đề từ sổ tệp (id, dung lượng, loại, cờ ảnh thu nhỏ) thay cho tên tệp ở bảng cũ không có chỗ ghi.
-- Không đổi quyền: giáo viên vẫn qua lms_assert_assignment, học sinh qua portal_require_student; mở tệp do file-view kiểm (file_authorize_view, mig 665, 782).
-- Luật: R-LMS-04, R-GV-13 (học sinh chỉ thấy bài giao cho mình). Chữ ký hai hàm không đổi.
select set_config('hmt.migration', 'on', false);

create or replace function app.lms_grading_sheet(p_assignment_id uuid, p_student_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  a app.lms_assignment;
  st app.student;
  m app.lms_submission;
  hr app.homework_result;
  v_absent boolean;
  v_allowed text[];
  v_default text;
begin
  a := app.lms_assert_assignment(p_assignment_id, 'XEM');
  select * into st from app.student where id = p_student_id;
  if st.id is null or not exists (select from app.lms_assignment_target t where t.assignment_id = a.id and t.student_id = st.id) then
    perform app.raise_error('HMT_LMS_EM_KHONG_NHAN_BAI', 'Em này không nhận bài giao này.');
  end if;
  select * into m from app.lms_submission where assignment_id = a.id and student_id = st.id;
  select * into hr from app.homework_result where session_id = a.session_id and student_id = st.id;
  v_absent := app.lms_student_absent(a.session_id, st.id);
  if m.submitted_at is not null then
    v_allowed := array['DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM', 'NOP_SAU', 'KHONG_AP_DUNG'];
    v_default := null;
  elsif v_absent then
    v_allowed := array['KHONG_AP_DUNG', 'NOP_SAU', 'KHONG_LAM'];
    v_default := 'KHONG_AP_DUNG';
  else
    v_allowed := array['NOP_SAU', 'KHONG_LAM'];
    v_default := null;
  end if;
  return jsonb_build_object(
    'assignment', jsonb_build_object('id', a.id, 'title', a.title, 'description', a.description, 'due_at', a.due_at, 'status', a.status),
    'student', jsonb_build_object('id', st.id, 'code', st.code, 'full_name', st.full_name, 'absent_at_session', v_absent),
    'submission', case when m.id is null then null else jsonb_build_object(
      'attempt_count', m.attempt_count, 'submitted_at', m.submitted_at, 'is_late', m.is_late, 'graded_at', m.graded_at,
      -- Mig 792: thêm lần nộp (attempt), mã tệp ở kho (file_id, để mở qua file-view) và cờ có ảnh thu nhỏ; kèm cờ đã dọn (removed) khi tệp quá hạn lưu và đã bị xoá.
      'pages', coalesce((select jsonb_agg(jsonb_build_object('page_no', f.page_no, 'attempt', f.attempt, 'file_id', f.stored_file_id,
                                                              'has_thumb', sf.thumb_storage_key is not null,
                                                              'removed', coalesce(sf.status = 'DA_XOA', false), 'mime_type', f.mime_type,
                                                              'byte_size', f.byte_size) order by f.attempt, f.page_no)
                           from app.lms_submission_file f
                           left join app.stored_file sf on sf.id = f.stored_file_id
                          where f.submission_id = m.id), '[]'::jsonb)) end,
    'grade', case when hr.id is null then null else jsonb_build_object(
      'status_code', hr.status_code, 'score', hr.score, 'note', hr.note, 'version', hr.version) end,
    'allowed_statuses', to_jsonb(v_allowed),
    'default_status', v_default);
end;
$$;

create or replace function app.portal_assignment(p_student_id uuid, p_assignment_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  a app.lms_assignment;
  m app.lms_submission;
  hr app.homework_result;
  v_overdue boolean;
  v_state text;
  v_can boolean;
  v_class_code text;
  v_subject text;
  v_files jsonb;
begin
  perform app.portal_require_student(p_student_id);
  -- Luật: chỉ bài giao cho em này (cả lớp hay chọn em đều đã chụp vào bảng target) và còn đang giao; ngoài ra báo như không thấy.
  select a2.* into a
    from app.lms_assignment a2
    join app.lms_assignment_target t on t.assignment_id = a2.id and t.student_id = p_student_id
   where a2.id = p_assignment_id and a2.status = 'DANG_GIAO';
  if a.id is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem dữ liệu này.');
  end if;
  select * into m from app.lms_submission where assignment_id = a.id and student_id = p_student_id;
  select * into hr from app.homework_result where session_id = a.session_id and student_id = p_student_id;
  select c.code, s.name into v_class_code, v_subject
    from app.class c left join app.catalog_item s on s.catalog_code = c.subject_catalog and s.code = c.subject_code
   where c.id = a.class_id;

  -- Luật R-LMS-02: còn hạn, quá hạn nhận muộn, quá hạn không nhận.
  v_overdue := a.due_at < now();
  v_state := case when not v_overdue then 'CON_HAN' when a.allow_late then 'QUA_HAN_NHAN_MUON' else 'QUA_HAN_KHONG_NHAN' end;
  -- Luật R-LMS-03: chấm rồi thì khoá; đã nộp thì nộp lại chỉ khi công tắc bật.
  v_can := m.graded_at is null and v_state <> 'QUA_HAN_KHONG_NHAN' and (m.submitted_at is null or a.allow_resubmit);

  -- Mig 792: tệp đề do giáo viên đính kèm nằm ở sổ tệp (stored_file, loại DINH_KEM_GV, còn dùng); trả mã để mở qua file-view.
  select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'byte_size', f.size_bytes, 'mime_type', f.mime_type, 'has_thumb', f.thumb_storage_key is not null) order by f.created_at), '[]'::jsonb)
    into v_files from app.stored_file f where f.assignment_id = a.id and f.kind = 'DINH_KEM_GV' and f.status = 'DANG_DUNG';

  return jsonb_build_object(
    'assignment', jsonb_build_object('id', a.id, 'title', a.title, 'description', a.description, 'due_at', a.due_at,
                                     'class_code', v_class_code, 'subject_name', v_subject,
                                     'allow_resubmit', a.allow_resubmit, 'allow_late', a.allow_late),
    'window_state', v_state,
    'can_submit', v_can,
    'submission', case when m.id is null then null
                       else jsonb_build_object('submitted_at', m.submitted_at, 'is_late', m.is_late, 'attempt_count', m.attempt_count, 'graded_at', m.graded_at) end,
    -- Kết quả chỉ lộ sau khi chấm (graded_at có giá trị).
    'result', case when m.graded_at is null or hr.id is null then null
                   else jsonb_build_object('status_code', hr.status_code,
                                      'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'HOMEWORK_STATUS' and ci.code = hr.status_code),
                                      'score', hr.score, 'note', hr.note) end,
    'files', v_files);
end;
$$;

-- app.list_assignment_files(p_assignment_id): tệp đề đang dùng của một bài giao, cho giáo viên ở màn GV-17 (sửa bài).
-- Ai được gọi: người xem được bài giao (giáo viên, trợ giảng, quản lý cơ sở theo phạm vi; công tắc HOC_TAP bật) qua app.lms_assert_assignment.
-- Kết quả: các dòng {id, mime_type, size_bytes, has_thumb, created_at}, cũ trước mới sau. Mở tệp qua file-view (không link công khai).
create function app.list_assignment_files(p_assignment_id uuid)
returns table (id uuid, mime_type text, size_bytes bigint, has_thumb boolean, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  a app.lms_assignment;
begin
  -- Luật quyền xem bài giao: cùng luật các hàm LMS khác (báo lỗi có mã nếu không có quyền).
  a := app.lms_assert_assignment(p_assignment_id, 'XEM');
  return query
    select f.id, f.mime_type, f.size_bytes, f.thumb_storage_key is not null, f.created_at
      from app.stored_file f
     where f.assignment_id = a.id and f.kind = 'DINH_KEM_GV' and f.status = 'DANG_DUNG'
     order by f.created_at, f.id;
end;
$$;
comment on function app.list_assignment_files(uuid) is 'GV-17: tệp đề đang dùng của bài giao (người xem được bài giao); mở tệp qua Edge Function file-view.';
revoke execute on function app.list_assignment_files(uuid) from public, anon;
grant execute on function app.list_assignment_files(uuid) to authenticated;
