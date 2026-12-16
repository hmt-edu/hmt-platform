-- Thẻ «Bài tập cần chấm» (Chat 00:23 và 00:58 16/12, anh Trường chốt 00:17): trợ giảng, giáo viên mở một chỗ thấy mọi bài BTVN chưa chấm của MỌI lớp mình dạy,
-- không phải mở từng buổi đi tìm.
-- Chồng lên mig 888 (code-e, #1457): dùng app.homework_roster. Luật: R-GV-08 (chỉ buổi mình là giáo viên hoặc trợ giảng), R-GV-10/R-GV-11 (BTVN lưu theo buổi GIAO; trạng thái Đã chấm, Làm chưa xong, Không làm, Nộp sau, Không áp dụng),
--   R-V2-35 (buổi «Không giao» hoặc chưa ghi nội dung không có bài để chấm), R-GV-13 (chỉ số đếm, không tên em, không thông tin phụ huynh).

-- app.teacher_my_homework_to_grade(p_limit, p_offset)
-- Ai gọi: người có quyền Điểm danh · Xem (giáo viên, trợ giảng). Phạm vi: cặp (buổi GIAO bài, buổi CHẤM kế tiếp) mà người gọi là giáo viên HOẶC trợ giảng
-- của một trong hai buổi; buổi giao đã tới ngày, đã Chốt lịch / Hoàn thành, CÓ giao BTVN (R-V2-35).
-- Buổi chấm = buổi kế của buổi giao trong lịch lớp (ngược với app.previous_session, bỏ buổi huỷ, đã thay). Buổi giao chưa có buổi kế thì chưa có chỗ chấm, không đưa vào (Chat 03:00).
-- «Chưa chấm»: DÙNG CHUNG định nghĩa với mig 888 qua app.homework_roster(buổi chấm, buổi giao), không chép lại luật: em trong danh sách buổi chấm (em đã rời lớp, bị loại không có
--   dòng), chưa có dòng kết quả VÀ không có trạng thái đặt sẵn (Không áp dụng, Nộp sau). Bài Nộp sau vẫn do app.teacher_my_late_homework theo dõi riêng (mig 805).
-- Kết quả: {total (số cặp còn bài chưa chấm), pending_total (tổng số bài chưa chấm), rows[{class_id, class_code, subject_name, session_id (buổi CHẤM, đích của nút Chấm BTVN),
--   session_no, session_date (buổi chấm), given_session_no, given_session_date (buổi giao), to_grade, total (số em trong danh sách chấm), graded}]};
--   xếp theo mã lớp rồi buổi mới nhất trước, giao diện nhóm theo lớp. Chỉ số đếm, không tên em (R-GV-13).
-- Chỉ mục: dùng class_session_teacher_idx, class_session_assistant_idx (mig 100), class_session_class_idx và các chỉ mục của mig 888; không thêm chỉ mục.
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
    with pair as (
      -- Cặp (buổi giao, buổi chấm) từ phía buổi giao của tôi (dùng chỉ mục giáo viên, trợ giảng).
      select s.id as given_id, nx.id as grade_id
        from app.class_session s
        cross join lateral (select n.id from app.class_session n
                             where n.class_id = s.class_id and n.status_code in ('NHAP', 'DA_CHOT', 'DONE')
                               and (n.session_date, n.start_time, n.id) > (s.session_date, s.start_time, s.id)
                             order by n.session_date, n.start_time, n.id limit 1) nx
       where (s.teacher_id = auth.uid() or s.assistant_id = auth.uid())
         and s.status_code in ('DA_CHOT', 'DONE') and s.session_date <= v_today
      union
      -- Cặp từ phía buổi chấm của tôi (tôi là người chấm nhưng không dạy buổi giao).
      select pv.id, n.id
        from app.class_session n
        cross join lateral app.previous_session(n.id) pv
       where (n.teacher_id = auth.uid() or n.assistant_id = auth.uid())
         and n.status_code in ('NHAP', 'DA_CHOT', 'DONE')
         and pv.id is not null and pv.status_code in ('DA_CHOT', 'DONE') and pv.session_date <= v_today
    ), given as (
      -- R-V2-35: chỉ buổi giao CÓ chữ BTVN («Không giao» và chưa ghi nội dung không có bài để chấm).
      select p.given_id, p.grade_id
        from pair p
        join app.session_content c on c.session_id = p.given_id and c.homework_text is not null and c.homework_mode is distinct from 'KHONG_GIAO'
    ), per as (
      select g.given_id, g.grade_id,
             count(*) as total,
             count(*) filter (where not r.has_result and r.default_status is null) as to_grade
        from given g
        cross join lateral app.homework_roster(g.grade_id, g.given_id) r
       group by g.given_id, g.grade_id
    ), pending as (
      select p.*, gs.session_no as given_no, gs.session_date as given_date,
             ns.session_no, ns.session_date, ns.start_time, cl.id as class_id, cl.code as class_code,
             (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = cl.subject_code) as subject_name
        from per p
        join app.class_session gs on gs.id = p.given_id
        join app.class_session ns on ns.id = p.grade_id
        join app.class cl on cl.id = ns.class_id
       where p.to_grade > 0
    ), page as (
      select * from pending order by class_code, session_date desc, start_time desc, grade_id limit v_limit offset v_offset
    )
    select jsonb_build_object(
      'total', (select count(*) from pending),
      'pending_total', coalesce((select sum(to_grade) from pending), 0),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'class_id', pg.class_id, 'class_code', pg.class_code, 'subject_name', pg.subject_name,
                  'session_id', pg.grade_id, 'session_no', pg.session_no, 'session_date', pg.session_date,
                  'given_session_no', pg.given_no, 'given_session_date', pg.given_date,
                  'to_grade', pg.to_grade, 'total', pg.total, 'graded', pg.total - pg.to_grade)
                  order by pg.class_code, pg.session_date desc, pg.start_time desc, pg.grade_id) from page pg), '[]'::jsonb))
  );
end;
$$;
revoke execute on function app.teacher_my_homework_to_grade(integer, integer) from public, anon, authenticated;
grant execute on function app.teacher_my_homework_to_grade(integer, integer) to authenticated;
