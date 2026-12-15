-- Migration 885 (Code E, 15/12/2026, Chat cấp số và duyệt tên, đầu vào, đầu ra 16:15): MỘT hàm đọc cho màn «Gửi phụ huynh»
-- (bước 6 của buổi dạy, artifact PH00 anh Trường duyệt 15/12): dữ liệu ba mẫu phiếu (Phiếu nhận xét học tập, Kết quả kiểm tra, Báo cáo lớp)
-- của mọi em trong buổi, một lần gọi. Không chép logic: gọi app.session_export_data (mig 748) rồi cộng thêm phần còn thiếu.
-- Không thêm bảng, chỉ mục, tham số. Không đụng tiền, giờ, ma trận quyền. Chỉ đọc: cờ «Đã xuất» vẫn ghi bằng hàm có sẵn
-- (app.set_reviews_exported mig 823 cho phiếu em, app.mark_class_report_exported mig 731/748 cho báo cáo lớp).

-- app.session_parent_reports(buổi) → jsonb: nguyên kết quả app.session_export_data (xem mô tả ở mig 748), cộng thêm:
--   session.branch_name, session.review_form: tên cơ sở (thẻ «Cơ sở» trên phiếu) và form nhận xét của buổi (TIEU_CHI | DIEM).
--   students[].cells {criterion_id: {state, score}}: mọi ô của em ở tiêu chí ĐANG BẬT, đủ 4 trạng thái (DA_DANH_GIA, CHUA_DANH_GIA,
--     KHONG_AP_DUNG, CHUA_DU_CAN_CU dữ liệu cũ); ô chưa có dòng là CHUA_DANH_GIA; điểm chỉ có ở ô DA_DANH_GIA. Em vắng: null (R-GV-04).
--   students[].exam_total: buổi kiểm tra, tổng điểm em đã chấm; chưa chấm hoặc vắng: null (R-V2-20: ô trống khác điểm 0).
--   exam: null ở buổi thường; buổi kiểm tra (review_form = DIEM): {scope_text, max_score, class_avg, class_max, graded_count}
--     tính trên em có mặt đã chấm (R-GV-04, R-V2-20); chưa đặt cấu hình thì scope_text, max_score null.
--   exported_student_ids[]: em đã có dấu «Đã xuất phiếu» (R-V2-38, cùng nguồn app.review_exported_students).
-- Ai gọi: app.assert_session_export_access (giáo viên, trợ giảng của buổi; CSKH, Quản lý cơ sở, Admin trong phạm vi buổi; vai khác
-- HMT_KHONG_CO_QUYEN; buổi không có HMT_KHONG_TIM_THAY). Luật: R-GV-22, R-GV-04, R-GV-11 (mig 819), R-V2-20, R-V2-38, R-V2-40.
create or replace function app.session_parent_reports(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_base jsonb;
  v_students jsonb;
  v_exam jsonb;
  v_exported jsonb;
begin
  -- Quyền: cùng hàm với dữ liệu xuất và hai cờ xuất (anh chốt 30/11 12:46), để bốn chỗ không lệch.
  s := app.assert_session_export_access(p_session_id);
  -- Phần chung (nội dung, tiêu chí đã chụp, TB lớp, BTVN, lời nhắn): đúng một nguồn, mig 748.
  v_base := app.session_export_data(p_session_id);

  -- Luật R-GV-11 (mig 819) + R-GV-04: trạng thái từng ô của em có mặt; em vắng không có ô, không có điểm kiểm tra.
  with roster as (
    select sa.id as attendance_id, sa.student_id,
           coalesce(sa.teacher_status_code in ('CO_MAT', 'DI_MUON'), false) as present
      from app.session_attendance sa
     where sa.session_id = s.id and sa.is_active
  )
  select coalesce(jsonb_agg(x.item || jsonb_build_object(
           'cells', case when r.present then coalesce((
               select jsonb_object_agg(rc.criterion_id::text,
                        jsonb_build_object('state', coalesce(sc.state, 'CHUA_DANH_GIA'),
                                           'score', case when sc.state = 'DA_DANH_GIA' then sc.score end))
                 from app.session_review_criterion rc
                 left join app.session_review_score sc on sc.session_criterion_id = rc.id and sc.attendance_id = r.attendance_id
                where rc.session_id = s.id and rc.enabled), '{}'::jsonb) end,
           'exam_total', case when r.present then (
               select es.total_score from app.exam_score es where es.attendance_id = r.attendance_id and es.graded) end)
         order by x.ord), '[]'::jsonb)
    into v_students
    from jsonb_array_elements(v_base -> 'students') with ordinality as x (item, ord)
    join roster r on r.student_id = (x.item ->> 'student_id')::uuid;

  -- Luật R-V2-20 + R-GV-04: kết quả lớp của buổi kiểm tra chỉ tính em có mặt đã chấm (vắng, chưa chấm không nhận 0).
  if s.review_form = 'DIEM' then
    select jsonb_build_object(
             'scope_text', (select e.scope_text from app.session_exam e where e.session_id = s.id),
             'max_score', (select e.max_score from app.session_exam e where e.session_id = s.id),
             'class_avg', round(avg(es.total_score), 2), -- allow-number: làm tròn 2 chữ số thập phân của điểm
             'class_max', max(es.total_score),
             'graded_count', count(es.attendance_id))
      into v_exam
      from app.exam_score es
      join app.session_attendance sa on sa.id = es.attendance_id
     where es.session_id = s.id and es.graded and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON');
  end if;

  -- Luật R-V2-38: dấu «Đã xuất phiếu» của từng em (em đã rời danh sách buổi không tính), cùng nguồn app.review_exported_students.
  select coalesce(jsonb_agg(a.student_id order by a.student_id), '[]'::jsonb)
    into v_exported
    from app.session_student_review rv
    join app.session_attendance a on a.id = rv.attendance_id
   where rv.session_id = s.id and rv.exported and a.is_active;

  return v_base || jsonb_build_object(
    'session', (v_base -> 'session') || jsonb_build_object(
                 'branch_name', (select b.name from app.branch b where b.id = s.branch_id),
                 'review_form', s.review_form),
    'students', v_students,
    'exam', v_exam,
    'exported_student_ids', v_exported);
end;
$$;
comment on function app.session_parent_reports(uuid) is 'Màn Gửi phụ huynh (bước 6 buổi dạy): dữ liệu ba mẫu phiếu của buổi trong một lần gọi = app.session_export_data + trạng thái từng ô, kết quả kiểm tra, dấu Đã xuất. Chỉ đọc.';
revoke execute on function app.session_parent_reports(uuid) from public, anon, authenticated;
grant execute on function app.session_parent_reports(uuid) to authenticated;
