-- GV-12 (migration 805, KHO #31): bài BTVN «Nộp sau» của mọi lớp tôi trong MỘT lần gọi, thay cho gọi app.homework_grading_sheet từng lớp.
-- Luật: R-GV-11 (Nộp sau), R-GV-08 (chỉ buổi của mình). Phần tính «Nộp sau» chép nguyên từ migration 121 sang hàm con, không đổi luật.

-- app.homework_late_items(buổi): bài Nộp sau chờ cập nhật của lớp, tính tới trước buổi đã cho (R-GV-11).
-- Ai gọi: chỉ các hàm nghiệp vụ (không cấp cho người dùng; hàm gọi đã kiểm quyền). Đầu vào: id buổi. Kết quả: mảng jsonb, mỗi em mỗi bài một dòng.
create or replace function app.homework_late_items(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_late jsonb;
begin
  select * into s from app.class_session where id = p_session_id;
  -- Bài Nộp sau chờ cập nhật của cả lớp (R-GV-11): dòng đã lưu Nộp sau, và em có mặt ở buổi giao bài, vắng ngay buổi kế tiếp, chưa có dòng nào (suy ra, Việc cần làm).
  with assigned as (
    select cs.id, cs.session_no, cs.session_date, sc.homework_text,
           (select ns.id from app.class_session ns
             where ns.class_id = cs.class_id and ns.status_code in ('NHAP', 'DA_CHOT', 'DONE') and (ns.session_date, ns.start_time, ns.id) > (cs.session_date, cs.start_time, cs.id)
             order by ns.session_date, ns.start_time, ns.id limit 1) as next_id
      from app.class_session cs join app.session_content sc on sc.session_id = cs.id and sc.homework_text is not null
     where cs.class_id = s.class_id and cs.status_code in ('NHAP', 'DA_CHOT', 'DONE')
       and (cs.session_date, cs.start_time, cs.id) < (s.session_date, s.start_time, s.id)
  ), late as (
    select a.id as assigned_id, a.session_no, a.session_date, a.homework_text, hr.student_id, hr.version, false as inferred
      from assigned a join app.homework_result hr on hr.session_id = a.id and hr.status_code = 'NOP_SAU'
    union all
    select a.id, a.session_no, a.session_date, a.homework_text, pa.student_id, 0, true
      from assigned a
      join app.session_attendance pa on pa.session_id = a.id and pa.is_active and pa.teacher_status_code in ('CO_MAT', 'DI_MUON')
      join app.session_attendance na on na.session_id = a.next_id and na.student_id = pa.student_id and na.is_active
                                    and na.teacher_status_code is not null and na.teacher_status_code not in ('CO_MAT', 'DI_MUON')
     where not exists (select from app.homework_result hr where hr.session_id = a.id and hr.student_id = pa.student_id)
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'assigned_session_id', l.assigned_id, 'session_no', l.session_no, 'session_date', l.session_date, 'homework_text', l.homework_text,
           'student_id', l.student_id, 'full_name', st.full_name, 'version', l.version, 'inferred', l.inferred)
         order by l.session_date, st.full_name), '[]'::jsonb)
    into v_late from late l join app.student st on st.id = l.student_id;
  return v_late;
end;
$$;
revoke execute on function app.homework_late_items(uuid) from public, anon, authenticated;

-- app.homework_grading_sheet(buổi): như migration 121, chỉ đổi đoạn Nộp sau sang hàm con (quyền gọi giữ nguyên).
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
  v_absent jsonb;
  v_late jsonb;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  select * into c from app.class where id = s.class_id;
  v_hw := app.homework_progress(s.id);
  if (v_hw ->> 'state') = 'CAN_CHAM' then
    select * into v_prev from app.class_session where id = (v_hw ->> 'prev_session_id')::uuid;
    select homework_text into v_text from app.session_content where session_id = v_prev.id;
    select coalesce(jsonb_agg(jsonb_build_object(
             'student_id', sa.student_id, 'full_name', st.full_name, 'attendance_code', sa.teacher_status_code,
             'absent_at_assignment', not exists (select from app.session_attendance pa
                                                  where pa.session_id = v_prev.id and pa.student_id = sa.student_id and pa.is_active
                                                    and pa.teacher_status_code in ('CO_MAT', 'DI_MUON')),
             'result', (select jsonb_build_object('status_code', hr.status_code, 'score', hr.score, 'note', hr.note, 'version', hr.version)
                          from app.homework_result hr where hr.session_id = v_prev.id and hr.student_id = sa.student_id))
           order by st.full_name), '[]'::jsonb)
      into v_students
      from app.session_attendance sa join app.student st on st.id = sa.student_id
     where sa.session_id = s.id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON');
    select coalesce(jsonb_agg(jsonb_build_object('student_id', sa.student_id, 'full_name', st.full_name, 'attendance_code', sa.teacher_status_code,
                                                 'attendance_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'ATTENDANCE_STATUS' and ci.code = sa.teacher_status_code))
                    order by st.full_name), '[]'::jsonb)
      into v_absent
      from app.session_attendance sa join app.student st on st.id = sa.student_id
     where sa.session_id = s.id and sa.is_active and sa.teacher_status_code is not null and sa.teacher_status_code not in ('CO_MAT', 'DI_MUON')
       and exists (select from app.session_attendance pa
                    where pa.session_id = v_prev.id and pa.student_id = sa.student_id and pa.is_active and pa.teacher_status_code in ('CO_MAT', 'DI_MUON'));
  else
    v_students := '[]'::jsonb;
    v_absent := '[]'::jsonb;
  end if;
  -- 805: luật Nộp sau nằm ở app.homework_late_items, dùng chung với app.teacher_my_late_homework (GV-12).
  v_late := app.homework_late_items(s.id);
  return jsonb_build_object(
    'state', v_hw ->> 'state',
    'session', jsonb_build_object('session_id', s.id, 'status_code', s.status_code, 'session_no', s.session_no, 'session_date', s.session_date,
                                  'start_time', s.start_time, 'end_time', s.end_time, 'class_code', c.code,
                                  'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code)),
    'prev', case when v_prev.id is null then null
                 else jsonb_build_object('session_id', v_prev.id, 'session_no', v_prev.session_no, 'session_date', v_prev.session_date, 'homework_text', v_text) end,
    'students', v_students, 'absent_now', v_absent, 'late', v_late,
    'present', (v_hw ->> 'present')::integer, 'done', (v_hw ->> 'done')::integer);
end;
$$;

-- app.teacher_my_late_homework(số ngày): bài Nộp sau chờ cập nhật của các lớp tôi dạy (GV-12).
-- Ai gọi: người có quyền Điểm danh · Xem; chỉ ra lớp có buổi mà người gọi là giáo viên hoặc trợ giảng (R-GV-08).
-- Đầu vào: p_days = nhìn lại bao nhiêu ngày để tìm lớp (giao diện quyết, giới hạn hiển thị).
-- Kết quả: mảng {class_id, class_code, subject_name, open_session_id, late[]}; lớp không có bài Nộp sau thì không trả về.
create or replace function app.teacher_my_late_homework(p_days integer)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if app.permission_scope('ATTENDANCE', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem buổi dạy.');
  end if;
  return (
    -- Mỗi lớp lấy buổi MỚI NHẤT của tôi không sau hôm nay: bài Nộp sau tính tới trước buổi đó, và đó là buổi mở màn GV-08.
    with latest as (
      select distinct on (cs.class_id) cs.id, cs.class_id
        from app.class_session cs
       where (cs.teacher_id = auth.uid() or cs.assistant_id = auth.uid())
         and cs.status_code in ('NHAP', 'DA_CHOT', 'DONE')
         and cs.session_date between v_today - greatest(coalesce(p_days, 0), 0) and v_today
       order by cs.class_id, cs.session_date desc, cs.start_time desc, cs.id desc
    ), found as materialized (
      select l.id, l.class_id, app.homework_late_items(l.id) as late from latest l
    )
    select coalesce(jsonb_agg(jsonb_build_object(
             'class_id', c.id, 'class_code', c.code,
             'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
             'open_session_id', f.id, 'late', f.late)
           order by c.code), '[]'::jsonb)
      from found f join app.class c on c.id = f.class_id
     where f.late <> '[]'::jsonb);
end;
$$;
revoke execute on function app.teacher_my_late_homework(integer) from public, anon, authenticated;
grant execute on function app.teacher_my_late_homework(integer) to authenticated;
