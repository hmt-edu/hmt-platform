-- Migration 832 (Code A, 13/12/2026, nhóm hàm 1 cổng Giáo viên, Chat duyệt 21:24): hạn Đúng/Trễ từng mục của một buổi (GV09).
-- Chỉ THÊM một hàm đọc; không bảng, cột, tham số mới. Dùng lại: app.session_progress, app.session_ends_at, app.homework_progress,
-- tham số teacher_attendance_due_minutes (mig 721), teacher_session_complete_hours (mig 005).
-- Chỉ mục: không thêm (đọc theo session_id / attendance_id); EXPLAIN dán ở PR.

-- app.session_item_deadlines(buổi) → jsonb
--   {deadline_at, stamp{stamped_at, late, late_hours}|null, items[{code, applicable, done, done_at, due_at, on_time}]}
--   code: DIEM_DANH · NOI_DUNG · NHAN_XET · BTVN (BTVN = chấm BTVN của buổi trước).
-- Làm gì: trả mốc hạn và thời điểm xong của từng mục, để giao diện hiện Đúng/Trễ từng mục.
-- Ai gọi: người có Điểm danh · Xem trên đúng buổi này (app.assert_session_access: giáo viên, trợ giảng của buổi; vai trò theo cơ sở, toàn hệ thống).
-- LƯU Ý (Chat chốt 21:24): DB chỉ lưu dấu Đúng/Trễ CẢ buổi (completion_late, R-GV-05; đó là dấu chính thức, trả ở «stamp»).
--   done_at của từng mục là LẦN LƯU GẦN NHẤT của mục (không phải mốc xong chính xác): điểm danh = teacher_marked_at lớn nhất;
--   nội dung = updated_at lớn nhất của các dòng nội dung đang dùng; nhận xét = updated_at lớn nhất của ô điểm (buổi Kiểm tra: của điểm đã chấm);
--   BTVN = updated_at lớn nhất của kết quả BTVN buổi trước. Mục chưa xong: done_at = null và on_time = null (không đoán).
--   on_time = done_at ≤ due_at, chỉ khi mục đã xong. Giao diện chỉ nên hiện Đúng/Trễ từng mục khi mục đã xong.
-- Hạn: điểm danh theo mốc R-GV-16 như mig 824 (từ giờ bắt đầu, hoặc từ lúc chốt danh sách nếu chốt muộn, + teacher_attendance_due_minutes);
--   ba mục còn lại theo hạn hoàn tất buổi (giờ kết thúc + teacher_session_complete_hours, R-GV-05).
-- applicable: BTVN chỉ khi buổi trước có giao; nhận xét chỉ khi có em có mặt. Buổi Huỷ, Đã thay: items rỗng.
create or replace function app.session_item_deadlines(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_exam boolean;
  v_prog jsonb;
  v_hw jsonb;
  v_start timestamptz;
  v_deadline timestamptz;
  v_att_due timestamptz;
  v_stamp jsonb;
  v_items jsonb := '[]'::jsonb;
  v_done boolean;
  v_at timestamptz;
  v_applicable boolean;
begin
  -- Quyền: Điểm danh · Xem trên đúng buổi này.
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  v_exam := app.session_is_exam(s);
  v_start := (s.session_date + s.start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_deadline := app.session_ends_at(s.id) + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', s.branch_id)::integer);
  -- Luật R-GV-16: hạn điểm danh tính từ giờ bắt đầu, hoặc từ lúc chốt danh sách nếu chốt muộn.
  v_att_due := greatest(v_start, coalesce(s.closed_at, v_start))
               + make_interval(mins => app.get_setting_int('teacher_attendance_due_minutes', s.branch_id)::integer);
  -- Luật R-GV-05: dấu cả buổi (chính thức) do hệ thống đóng một lần.
  v_stamp := case when s.completion_stamped_at is null then null
             else jsonb_build_object('stamped_at', s.completion_stamped_at, 'late', s.completion_late, 'late_hours', s.completion_late_hours) end;

  if s.status_code in ('NHAP', 'DA_CHOT', 'DONE') then
    v_prog := app.session_progress(s);
    v_hw := app.homework_progress(s.id);

    -- Mục 1: điểm danh. Xong khi có em và mọi em đã được điểm danh.
    v_done := (v_prog ->> 'attendance_total')::integer > 0 and (v_prog ->> 'attendance_done')::integer >= (v_prog ->> 'attendance_total')::integer;
    select max(sa.teacher_marked_at) into v_at from app.session_attendance sa where sa.session_id = s.id and sa.is_active;
    v_items := v_items || jsonb_build_object('code', 'DIEM_DANH', 'applicable', true, 'done', v_done,
      'done_at', case when v_done then v_at end, 'due_at', v_att_due,
      'on_time', case when v_done and v_at is not null then v_at <= v_att_due end);

    -- Mục 2: nội dung buổi (buổi Kiểm tra không đòi dòng nội dung: R-V2-20, nên không áp dụng).
    v_applicable := not v_exam;
    v_done := coalesce((v_prog ->> 'content_done')::boolean, false);
    select max(l.updated_at) into v_at from app.session_content_line l where l.session_id = s.id and l.is_active;
    v_items := v_items || jsonb_build_object('code', 'NOI_DUNG', 'applicable', v_applicable, 'done', v_applicable and v_done,
      'done_at', case when v_applicable and v_done then v_at end, 'due_at', v_deadline,
      'on_time', case when v_applicable and v_done and v_at is not null then v_at <= v_deadline end);

    -- Mục 3: nhận xét (buổi Kiểm tra: điểm đã chấm). Chỉ áp dụng khi có em có mặt.
    v_applicable := (v_prog ->> 'review_total')::integer > 0;
    v_done := v_applicable and (v_prog ->> 'review_done')::integer >= (v_prog ->> 'review_total')::integer;
    if v_exam then
      select max(es.updated_at) into v_at from app.exam_score es where es.session_id = s.id and es.graded;
    else
      select max(sc.updated_at) into v_at
        from app.session_review_score sc join app.session_attendance sa on sa.id = sc.attendance_id and sa.is_active
       where sa.session_id = s.id;
    end if;
    v_items := v_items || jsonb_build_object('code', 'NHAN_XET', 'applicable', v_applicable, 'done', v_done,
      'done_at', case when v_done then v_at end, 'due_at', v_deadline,
      'on_time', case when v_done and v_at is not null then v_at <= v_deadline end);

    -- Mục 4: chấm BTVN của buổi trước (R-GV-11, R-V2-35). Chỉ áp dụng khi buổi trước có giao.
    v_applicable := v_hw ->> 'state' = 'CAN_CHAM';
    v_done := v_applicable and (v_hw ->> 'done')::integer >= (v_hw ->> 'present')::integer;
    if v_applicable then
      select max(h.updated_at) into v_at from app.homework_result h where h.session_id = (v_hw ->> 'prev_session_id')::uuid;
    end if;
    v_items := v_items || jsonb_build_object('code', 'BTVN', 'applicable', v_applicable, 'done', v_done,
      'done_at', case when v_done then v_at end, 'due_at', v_deadline,
      'on_time', case when v_done and v_at is not null then v_at <= v_deadline end);
  end if;

  return jsonb_build_object('deadline_at', v_deadline, 'stamp', v_stamp, 'items', v_items);
end;
$$;

revoke execute on function app.session_item_deadlines(uuid) from public, anon;
grant execute on function app.session_item_deadlines(uuid) to authenticated;
