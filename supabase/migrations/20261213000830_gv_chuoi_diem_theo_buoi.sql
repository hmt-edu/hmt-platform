-- Migration 830 (Code A, 13/12/2026, nhóm hàm 1 cổng Giáo viên, Chat duyệt 21:24): chuỗi điểm theo buổi cho GV11 «Tổng quan lớp».
-- Chỉ THÊM một hàm đọc; không bảng, không cột, không tham số mới. Dùng lại: app.teacher_class_scope_sessions, app.session_student_facts,
-- app.session_review_facts (mig 745), app.exam_score, app.session_exam.
-- Chỉ mục: không thêm (đọc theo session_id / attendance_id đã có chỉ mục của các bảng nguồn); EXPLAIN dán ở PR.

-- app.teacher_class_score_series(lớp, số buổi, từ ngày, đến ngày) → jsonb
--   {scale{review_max, homework_max}, rows[{session_id, session_no, session_date, type_code, homework_avg, test_avg, test_max,
--     THAI_DO, TIEP_THU, VAN_DUNG}]}  ; rows cũ → mới, là N buổi MỚI NHẤT trong phạm vi (N = p_limit, mặc định/tối đa theo cài đặt phân trang).
-- Làm gì: một lời gọi trả điểm BTVN, điểm kiểm tra và điểm trung bình 3 nhóm nhận xét THEO BUỔI của một lớp, để vẽ biểu đồ.
-- Ai gọi: giáo viên, trợ giảng được phân công lớp (app.assert_teacher_class_access; lớp khác hoặc không có: HMT_KHONG_CO_QUYEN).
-- Luật: R-GV-04 (em vắng không có điểm: ô nhận xét chỉ tính em có mặt), R-GV-12 (BTVN tính ở buổi GIAO; «Không làm», «Nộp sau» không phải điểm 0),
--   R-V2-19 (nhận xét thang 1–5, 3 nhóm), R-V2-20 (buổi Kiểm tra: điểm đã chấm, thang theo từng đề test_max), R-GV-13 (không SĐT, phụ huynh, học phí).
-- Ô không có số liệu là null, KHÔNG phải 0. Điểm làm tròn 2 chữ số.
create or replace function app.teacher_class_score_series(p_class_id uuid, p_limit integer default null, p_from date default null, p_to date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer;
  v_ids uuid[];
begin
  perform app.assert_teacher_class_access(p_class_id);
  v_limit := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_ids := app.teacher_class_scope_sessions(p_class_id, p_from, p_to);
  return (
    with page as (
      select s.id, s.session_no, s.session_date, s.start_time, s.type_code from app.class_session s
       where s.id = any (v_ids) order by s.session_date desc, s.start_time desc, s.id limit v_limit
    ), pids as (select coalesce(array_agg(page.id), '{}') as ids from page),
    hw as (
      -- Điểm BTVN: chỉ bài đã có điểm (đã chấm, làm chưa xong).
      select f.session_id, round(avg(f.homework_score), 2) as v -- allow-number: làm tròn điểm
        from app.session_student_facts((select ids from pids)) f
       where f.homework_score is not null group by f.session_id
    ), g as (
      select v.session_id, v.group_code, round(avg(v.score), 2) as v -- allow-number: làm tròn điểm
        from app.session_review_facts((select ids from pids)) v group by v.session_id, v.group_code
    ), ex as (
      -- Điểm kiểm tra: bài đã chấm của em có mặt, còn trong danh sách buổi.
      select es.session_id, round(avg(es.total_score), 2) as v -- allow-number: làm tròn điểm
        from app.exam_score es
        join app.session_attendance sa on sa.id = es.attendance_id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
       where es.session_id in (select page.id from page) and es.graded group by es.session_id
    )
    select jsonb_build_object(
      'scale', jsonb_build_object('review_max', 5, 'homework_max', 5), -- allow-number: thang 1–5 cố định (R-V2-19, R-GV-11)
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'session_id', p.id, 'session_no', p.session_no, 'session_date', p.session_date, 'type_code', p.type_code,
                  'homework_avg', (select hw.v from hw where hw.session_id = p.id),
                  'test_avg', (select ex.v from ex where ex.session_id = p.id),
                  'test_max', (select se.max_score from app.session_exam se where se.session_id = p.id),
                  'THAI_DO', (select g.v from g where g.session_id = p.id and g.group_code = 'THAI_DO'),
                  'TIEP_THU', (select g.v from g where g.session_id = p.id and g.group_code = 'TIEP_THU'),
                  'VAN_DUNG', (select g.v from g where g.session_id = p.id and g.group_code = 'VAN_DUNG'))
                  order by p.session_date, p.start_time, p.id) from page p), '[]'::jsonb)));
end;
$$;

revoke execute on function app.teacher_class_score_series(uuid, integer, date, date) from public, anon;
grant execute on function app.teacher_class_score_series(uuid, integer, date, date) to authenticated;
