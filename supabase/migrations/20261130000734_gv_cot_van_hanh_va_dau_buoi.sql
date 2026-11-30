-- E-30-04 (Code E, 30/11/2026, Chat duyệt trả lời [HỎI 03:39]): dữ liệu cho màn Buổi dạy của cổng Giáo viên.
-- Luật: R-DD-05 (giáo viên thấy trạng thái phía vận hành, chỉ xem; không thấy cột Liên hệ phụ huynh), R-GV-13 (không lộ thông tin phụ huynh),
-- R-GV-08 (chỉ người được phân công vào buổi, hoặc người có quyền rộng hơn).
-- Không thêm bảng, cột, chỉ mục: hai hàm chỉ đọc thêm theo khoá chính (app.user_account, app.room, app.class_slot).

-- app.teacher_attendance_sheet(buổi): bảng điểm danh của giáo viên. Ai gọi: người được xem buổi (Điểm danh · Xem).
-- Kết quả: {session, statuses, listed, students[{student_id, student_code, full_name, is_trial, ops_status_code, teacher_status_code,
--   teacher_marked_at, has_review}]}.
-- Chép bản 20261111000120, đổi đúng hai chỗ: thêm ops_status_code (R-DD-05); bỏ lý do liên hệ của vận hành (R-DD-05, R-GV-13).
create or replace function app.teacher_attendance_sheet(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_session jsonb;
  v_statuses jsonb;
begin
  -- Luật R-GV-08, R-GV-13: chỉ người được phân công vào buổi (hoặc người có quyền rộng hơn) xem được.
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');

  select jsonb_build_object(
           'id', s.id, 'status_code', s.status_code, 'type_code', s.type_code, 'session_no', s.session_no,
           'session_date', s.session_date, 'start_time', to_char(s.start_time, 'HH24:MI'), 'end_time', to_char(s.end_time, 'HH24:MI'),
           'class_code', c.code, 'subject_name', sub.name, 'class_type_name', ct.name, 'level_name', lv.name)
    into v_session
    from app.class c
    join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
    join app.catalog_item ct on ct.catalog_code = c.class_type_catalog and ct.code = c.class_type_code
    left join app.catalog_item lv on lv.catalog_code = c.level_catalog and lv.code = c.level_code
   where c.id = s.class_id;

  -- Luật R-DD-01: các trạng thái lấy từ danh mục (đổi tên được), không viết cứng ở giao diện.
  select coalesce(jsonb_agg(jsonb_build_object('code', ci.code, 'name', ci.name) order by ci.sort_order), '[]'::jsonb) into v_statuses
    from app.catalog_item ci where ci.catalog_code = 'ATTENDANCE_STATUS' and ci.is_active;

  -- Luật R-GIO-08: chưa Đã chốt thì chưa có danh sách.
  if s.status_code not in ('DA_CHOT', 'DONE') then
    return jsonb_build_object('session', v_session, 'statuses', v_statuses, 'listed', false, 'students', '[]'::jsonb);
  end if;

  return jsonb_build_object('session', v_session, 'statuses', v_statuses, 'listed', true, 'students', coalesce((
    select jsonb_agg(jsonb_build_object(
             'student_id', st.id, 'student_code', st.code, 'full_name', st.full_name, 'is_trial', sa.is_trial,
             -- Luật R-DD-05: ô phía vận hành chỉ để xem; giáo viên không ghi được (R-DD-02, R-DD-03).
             'ops_status_code', sa.ops_status_code,
             'teacher_status_code', sa.teacher_status_code, 'teacher_marked_at', sa.teacher_marked_at,
             'has_review', exists (select from app.session_review_score sc where sc.attendance_id = sa.id and sc.state = 'DA_DANH_GIA')
                           or exists (select from app.exam_score es where es.attendance_id = sa.id and es.graded))
           order by st.full_name, st.id)
      from app.session_attendance sa
      join app.student st on st.id = sa.student_id
     where sa.session_id = s.id and sa.is_active), '[]'::jsonb));
end;
$$;

-- app.session_overview(buổi): thêm đầu màn Buổi dạy (phòng, giáo viên, trợ giảng).
-- Không chép lại thân hàm tiến độ: đổi tên hàm hiện có thành session_overview_base rồi bọc ngoài, để không ghi đè khoá mà migration
-- trước (ví dụ nhận xét chung cả lớp) đã thêm. Ai sửa phần tiến độ về sau thì sửa session_overview_base.
alter function app.session_overview(uuid) rename to session_overview_base;
comment on function app.session_overview_base(uuid) is 'Phần tiến độ của app.session_overview; chỉ hàm bọc gọi.';
revoke all on function app.session_overview_base(uuid) from public, anon, authenticated;

-- app.session_people(buổi): tên phòng, giáo viên, trợ giảng của một buổi (nội bộ, nơi gọi đã kiểm quyền). Chưa có thì null.
-- Phòng: của buổi, buổi không ghi thì lấy phòng của ca trong lịch lớp.
create or replace function app.session_people(p_session_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
           'room_name', (select r.name from app.room r
                          where r.id = coalesce(s.room_id, (select sl.room_id from app.class_slot sl where sl.id = s.slot_id))),
           'teacher_name', (select u.display_name from app.user_account u where u.id = s.teacher_id),
           'assistant_name', (select u.display_name from app.user_account u where u.id = s.assistant_id))
    from app.class_session s
   where s.id = p_session_id;
$$;
revoke all on function app.session_people(uuid) from public, anon, authenticated;

-- app.session_overview(buổi): tiến độ các việc của buổi kèm phòng, giáo viên, trợ giảng. Ai gọi: người được xem buổi.
-- Luật R-GV-08, R-GV-13: quyền kiểm trong session_overview_base (gọi trước, bị chặn thì dừng); chỉ trả tên nhân sự, không số điện thoại.
create or replace function app.session_overview(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_overview jsonb;
begin
  v_overview := app.session_overview_base(p_session_id);
  return v_overview || app.session_people(p_session_id);
end;
$$;
revoke all on function app.session_overview(uuid) from public, anon;
grant execute on function app.session_overview(uuid) to authenticated;
