-- Sửa app.portal_results: tỉ lệ làm BTVN theo đúng R-GV-12 «Nộp sau chưa tính tới khi cập nhật», khớp báo cáo giáo viên (migration 769).
-- Trước: done và total đều gồm NOP_SAU (và total đếm mọi dòng trừ KHONG_AP_DUNG) nên số trên Cổng học tập/Phụ huynh lệch số CRM và giáo viên.
-- Sau: done = DA_CHAM + LAM_CHUA_XONG; total (buổi áp dụng) = DA_CHAM + LAM_CHUA_XONG + KHONG_LAM, không gồm NOP_SAU. Các phần khác giữ nguyên migration 640.
-- Ai gọi, đầu vào, kết quả, quyền: như migration 640. Chỉ đổi công thức hai số done, total.
create or replace function app.portal_results(p_student_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_session_max integer := app.get_setting_int('list_page_size_default');
  v_class_max integer := app.get_setting_int('list_page_size_max');
  v_classes jsonb;
begin
  -- Luật quyền riêng và công tắc Học tập.
  perform app.portal_require_student(p_student_id);

  select coalesce(jsonb_agg(x.j order by x.class_code), '[]'::jsonb) into v_classes
    from (
      select c.code as class_code,
             jsonb_build_object(
               'class_id', c.id, 'class_code', c.code, 'subject_name', sub.name,
               -- Chuyên cần: buổi giáo viên đã điểm danh.
               'attendance', (select jsonb_build_object(
                                'present', count(*) filter (where a.teacher_status_code in ('CO_MAT', 'DI_MUON')),
                                'total', count(*))
                                from app.session_attendance a
                               where a.student_id = p_student_id and a.class_id = c.id and a.is_active and a.teacher_status_code is not null),
               -- BTVN: lớp không giao thì has = false (R-V2-35).
               'homework', (select jsonb_build_object(
                              'has', count(*) > 0,
                              -- R-GV-12: Nộp sau chưa tính (cả tử số và mẫu số); như báo cáo giáo viên (mig 769).
                              'done', count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG')),
                              'total', count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')),
                              'avg_score', round(avg(h.score), 1))
                              from app.homework_result h
                              join app.class_session hs on hs.id = h.session_id
                             where h.student_id = p_student_id and hs.class_id = c.id and h.status_code <> 'KHONG_AP_DUNG'),
               -- Điểm theo buổi: mỗi nhóm là trung bình tiêu chí đã đánh giá.
               'sessions', coalesce((select jsonb_agg(s.j order by s.session_date desc, s.session_no desc)
                              from (
                                select cs.session_date, cs.session_no,
                                       jsonb_build_object(
                                         'session_id', cs.id, 'session_no', cs.session_no, 'session_date', cs.session_date,
                                         'thai_do', (select round(avg(sc.score), 1) from app.session_review_score sc
                                                       join app.session_review_criterion cr on cr.id = sc.session_criterion_id
                                                      where sc.attendance_id = a.id and sc.state = 'DA_DANH_GIA' and cr.group_code = 'THAI_DO'),
                                         'tiep_thu', (select round(avg(sc.score), 1) from app.session_review_score sc
                                                       join app.session_review_criterion cr on cr.id = sc.session_criterion_id
                                                      where sc.attendance_id = a.id and sc.state = 'DA_DANH_GIA' and cr.group_code = 'TIEP_THU'),
                                         'van_dung', (select round(avg(sc.score), 1) from app.session_review_score sc
                                                       join app.session_review_criterion cr on cr.id = sc.session_criterion_id
                                                      where sc.attendance_id = a.id and sc.state = 'DA_DANH_GIA' and cr.group_code = 'VAN_DUNG')) as j
                                  from app.session_attendance a
                                  join app.class_session cs on cs.id = a.session_id
                                 where a.student_id = p_student_id and a.class_id = c.id and a.is_active
                                   and a.teacher_status_code in ('CO_MAT', 'DI_MUON')
                                   -- Mức chặt (Chat chọn 03:35, nới sau được bằng cách bỏ điều kiện parent_sent_at): buổi phải DONE và
                                   -- nhận xét của em ở buổi đó đã gửi phụ huynh thì điểm mới hiện; buổi nháp hoặc chưa gửi thì không hiện.
                                   and cs.status_code = 'DONE'
                                   and exists (select 1 from app.session_student_review rv
                                                where rv.attendance_id = a.id and rv.parent_sent_at is not null)
                                 order by cs.session_date desc, cs.session_no desc
                                 limit v_session_max
                              ) s), '[]'::jsonb)) as j
        from app.class c
        left join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
       where exists (select 1 from app.session_attendance a
                      where a.student_id = p_student_id and a.class_id = c.id and a.is_active and a.teacher_status_code is not null)
       order by c.code
       limit v_class_max
    ) x;
  return jsonb_build_object('classes', v_classes);
end;
$$;
comment on function app.portal_results(uuid) is 'HT-07, PH-02: kết quả học tập của một học sinh theo lớp (chuyên cần, BTVN nếu lớp có, điểm ba nhóm theo buổi); chỉ đọc; quyền theo app.portal_require_student.';

revoke execute on function app.portal_results(uuid) from public, anon;
grant execute on function app.portal_results(uuid) to authenticated;
