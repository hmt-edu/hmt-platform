-- Thẻ «Bài tập cần chấm» (Chat 00:23 và 00:58 16/12, anh Trường chốt 00:17): trợ giảng, giáo viên mở một chỗ thấy mọi bài BTVN chưa chấm của MỌI lớp mình dạy,
-- không phải mở từng buổi đi tìm.
-- Luật: R-GV-08 (chỉ buổi mình là giáo viên hoặc trợ giảng), R-GV-10/R-GV-11 (BTVN lưu theo buổi GIAO; trạng thái Đã chấm, Làm chưa xong, Không làm, Nộp sau, Không áp dụng),
--   R-V2-35 (buổi «Không giao» hoặc chưa ghi nội dung không có bài để chấm), R-GV-13 (chỉ số đếm, không tên em, không thông tin phụ huynh).

-- app.teacher_my_homework_to_grade(p_limit, p_offset)
-- Ai gọi: người có quyền Điểm danh · Xem (giáo viên, trợ giảng). Phạm vi: buổi Chốt lịch / Hoàn thành đã tới ngày mà người gọi là giáo viên HOẶC trợ giảng.
-- Đầu vào: p_limit (mặc định, tối đa theo tham số list_page_size_default / list_page_size_max), p_offset.
-- «Chưa chấm» = em CÓ MẶT Ở BUỔI GIAO BÀI và chưa được chọn trạng thái nào. Không lọc theo điểm danh buổi chấm: em nghỉ hôm nay vẫn có thể đã nộp qua bạn (anh Trường 00:17).
--   Em đã có trạng thái Nộp sau hoặc Không áp dụng KHÔNG tính là chưa chấm; bài Nộp sau vẫn do app.teacher_my_late_homework theo dõi riêng (mig 805), không làm trùng ở đây.
-- Kết quả: {total (số buổi còn bài chưa chấm), pending_total (tổng số bài chưa chấm), rows[{class_id, class_code, subject_name, session_id, session_no, session_date,
--   to_grade (số em chưa chấm), total (số em có mặt ở buổi giao), graded (số em đã có trạng thái trong số đó)}]}; xếp theo mã lớp rồi buổi mới nhất trước, giao diện nhóm theo lớp.
-- Chỉ mục: dùng class_session_teacher_idx, class_session_assistant_idx (mig 100) và unique (session_id, student_id) của homework_result; không thêm chỉ mục.
create or replace function app.teacher_my_homework_to_grade(p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_limit integer;
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
begin
  -- R-GV-08: cùng quyền với teacher_my_late_homework.
  if app.permission_scope('ATTENDANCE', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem buổi dạy.');
  end if;
  v_limit := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  return (
    with mine as (
      -- Buổi của tôi đã tới ngày, có giao BTVN (R-V2-35: chỉ buổi có chữ BTVN; «Không giao» không có chữ).
      select s.id, s.class_id, s.session_no, s.session_date, s.start_time
        from app.class_session s
        join app.session_content c on c.session_id = s.id and c.homework_text is not null and c.homework_mode is distinct from 'KHONG_GIAO'
       where (s.teacher_id = auth.uid() or s.assistant_id = auth.uid())
         and s.status_code in ('DA_CHOT', 'DONE')
         and s.session_date <= v_today
    ), per as (
      -- Em có mặt ở buổi giao (CO_MAT, DI_MUON); chưa có dòng kết quả = chưa chọn trạng thái = chưa chấm.
      select m.id as session_id,
             count(*) as total,
             count(*) filter (where h.id is null) as to_grade
        from mine m
        join app.session_attendance sa on sa.session_id = m.id and sa.is_active and not sa.is_trial
                                       and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
        left join app.homework_result h on h.session_id = sa.session_id and h.student_id = sa.student_id
       group by m.id
    ), pending as (
      select m.*, p.total, p.to_grade, cl.code as class_code,
             (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = cl.subject_code) as subject_name
        from mine m
        join per p on p.session_id = m.id and p.to_grade > 0
        join app.class cl on cl.id = m.class_id
    ), page as (
      select * from pending order by class_code, session_date desc, start_time desc, id limit v_limit offset v_offset
    )
    select jsonb_build_object(
      'total', (select count(*) from pending),
      'pending_total', coalesce((select sum(to_grade) from pending), 0),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'class_id', pg.class_id, 'class_code', pg.class_code, 'subject_name', pg.subject_name,
                  'session_id', pg.id, 'session_no', pg.session_no, 'session_date', pg.session_date,
                  'to_grade', pg.to_grade, 'total', pg.total, 'graded', pg.total - pg.to_grade)
                  order by pg.class_code, pg.session_date desc, pg.start_time desc, pg.id) from page pg), '[]'::jsonb))
  );
end;
$$;
revoke execute on function app.teacher_my_homework_to_grade(integer, integer) from public, anon, authenticated;
grant execute on function app.teacher_my_homework_to_grade(integer, integer) to authenticated;
