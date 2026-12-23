-- B-1205-01 «Lưu cả bảng» (GV-18, bản máy tính): chấm nhiều em một lần.
-- 1) app.lms_grading_list thêm ba trường mỗi em để bảng sửa tại chỗ: note (nhận xét hiện có), version (phiên bản dòng BTVN, chống ghi đè Q-243),
--    absent (vắng buổi giao bài, để biết em chưa nộp có được chọn Không áp dụng, Q6). Không đổi chữ ký, không đổi trường cũ.
-- 2) app.lms_save_grades: lưu nhiều dòng trong MỘT giao dịch, mỗi dòng đi qua app.lms_save_grade nên giữ nguyên mọi luật
--    (R-GV-11 thang 1–5, Q5 bỏ điểm, R-LMS-02/Q6 em chưa nộp, R-LMS-03 đóng dấu đã chấm, Q-243 xung đột, quyền Sửa). Một dòng sai thì cả lô không lưu.
-- Không có chỉ mục mới: chỉ đọc theo khoá đã có (session_id, student_id) của homework_result.

create or replace function app.lms_grading_list(p_assignment_id uuid, p_filter text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  a app.lms_assignment;
  v_rows jsonb;
begin
  a := app.lms_assert_assignment(p_assignment_id, 'XEM');
  if p_filter is not null and p_filter not in ('CHUA_CHAM', 'DA_CHAM') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Bộ lọc không hợp lệ.');
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
           'student_id', x.student_id, 'student_code', x.code, 'full_name', x.full_name,
           'submit_state', case when x.submitted_at is null then 'CHUA_NOP' else 'DA_NOP' end,
           'is_late', coalesce(x.is_late, false), 'attempt_count', coalesce(x.attempt_count, 0), 'submitted_at', x.submitted_at,
           'grade_status_code', x.status_code, 'score', x.score, 'graded', x.graded_at is not null,
           'note', x.note, 'version', coalesce(x.version, 0), 'absent', x.absent) order by x.full_name, x.student_id), '[]'::jsonb)
    into v_rows
    from (
      select st.id as student_id, st.code, st.full_name, m.submitted_at, m.is_late, m.attempt_count, m.graded_at,
             hr.status_code, hr.score, hr.note, hr.version, app.lms_student_absent(a.session_id, st.id) as absent
        from app.lms_assignment_target t
        join app.student st on st.id = t.student_id
        left join app.lms_submission m on m.assignment_id = t.assignment_id and m.student_id = t.student_id
        left join app.homework_result hr on hr.session_id = a.session_id and hr.student_id = t.student_id
       where t.assignment_id = a.id
         and case p_filter when 'CHUA_CHAM' then m.graded_at is null when 'DA_CHAM' then m.graded_at is not null else true end
    ) x;
  return jsonb_build_object(
    'assignment', jsonb_build_object(
      'id', a.id, 'title', a.title, 'due_at', a.due_at, 'status', a.status, 'version', a.version,
      'targets', (select count(*) from app.lms_assignment_target t where t.assignment_id = a.id),
      'submitted', (select count(*) from app.lms_submission m where m.assignment_id = a.id and m.submitted_at is not null),
      'graded', (select count(*) from app.lms_submission m where m.assignment_id = a.id and m.graded_at is not null)),
    'rows', v_rows);
end;
$$;

-- app.lms_save_grades(p_assignment_id uuid, p_items jsonb) -> jsonb {saved}
-- Ai được gọi: như app.lms_save_grade (quyền Sửa với buổi giao, kiểm bên trong từng dòng).
-- p_items: mảng {student_id, status_code, score, note, expected_version}; expected_version null thì không kiểm xung đột.
-- Lỗi: giữ mã HMT_* của dòng sai, câu tiếng Việt có tên em đứng đầu; cả lô quay lại, không lưu dở.
create or replace function app.lms_save_grades(p_assignment_id uuid, p_items jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  it jsonb;
  v_n integer := 0;
  v_name text;
  v_msg text;
  v_hint text;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Chưa có dòng nào để lưu.');
  end if;
  -- Quyền Sửa kiểm một lần ở đầu để lỗi quyền không bị gắn tên em.
  perform app.lms_assert_assignment(p_assignment_id, 'SUA');
  for it in select * from jsonb_array_elements(p_items) loop
    begin
      perform app.lms_save_grade(
        p_assignment_id, (it ->> 'student_id')::uuid, it ->> 'status_code', (it ->> 'score')::integer,
        it ->> 'note', (it ->> 'expected_version')::integer);
      v_n := v_n + 1;
    exception when sqlstate 'P0001' then
      get stacked diagnostics v_msg = message_text, v_hint = pg_exception_hint;
      select full_name into v_name from app.student where id = (it ->> 'student_id')::uuid;
      perform app.raise_error(coalesce(v_hint, 'HMT_THAM_SO_SAI'), coalesce(v_name, 'Một em') || ': ' || v_msg);
    end;
  end loop;
  return jsonb_build_object('saved', v_n);
end;
$$;

revoke execute on function app.lms_save_grades(uuid, jsonb) from public, anon, authenticated;
grant execute on function app.lms_save_grades(uuid, jsonb) to authenticated;
