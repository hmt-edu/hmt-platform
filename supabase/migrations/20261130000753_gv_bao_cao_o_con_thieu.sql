-- Migration 753 (Code B, 30/11/2026, B-30-15/B-30-17, Chat cấp số 13:50): thêm khoá cho các ô GV2-07 «Báo cáo của tôi» mà mig 738 chưa trả
-- (canvas GV2 v7; danh sách thiếu ghi ở PR #944). Thân hàm chép từ migration 738 (Code C), chỉ thêm các đoạn ghi «753». Chữ ký, quyền giữ nguyên.
--   app.teacher_report_summary: hours.substitute (Dạy thay, R-LOP-11), hours.cancelled, hours.not_done{sessions, first};
--     on_time.max_late{hours, session_id, class_code, session_no}, on_time.overdue_open{sessions, first}; class_report.slips_exported, slips_total.
--   app.teacher_report_classes: mỗi lớp thêm subject_code (ô lọc Môn), substitute, class_report.slips_exported/slips_total (phiếu từng em theo lớp).
-- Chưa làm (cần dữ liệu chưa có): khâu «Nội dung buổi» (không có giờ xong nội dung), trễ TB từng khâu, xu hướng nhận xét, tiến bộ nhiều nhất,
--   giờ theo tuần, xuất trễ TB, Xuất Excel/PDF.
-- Chỉ mục: không thêm. Buổi chưa Done lọc theo người dạy + ngày như teacher_my_sessions (chỉ mục class_session theo giáo viên, trợ giảng đã có).

create or replace function app.teacher_report_summary(p_month date default null, p_class_id uuid default null, p_subject_code text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform app.assert_teacher_report_access();
  return (
    with r as materialized (select * from app.teacher_report_rows(p_month, p_class_id, p_subject_code)),
    -- 753: buổi CHƯA Done của tôi trong tháng (Đã chốt, Huỷ), cùng bộ lọc với teacher_report_rows; không tính giờ.
    o as materialized (
      select s.id, s.status_code, s.session_no, s.branch_id, c.code as class_code,
             ((s.session_date + s.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') as ends_at
        from app.class_session s
        join app.class c on c.id = s.class_id
       where (s.teacher_id = (select auth.uid()) or s.assistant_id = (select auth.uid()))
         and s.status_code in ('DA_CHOT', 'HUY_CO_PHI', 'HUY_KHONG_PHI')
         and s.session_date >= date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date
         and s.session_date < (date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date)) + interval '1 month')::date
         and (p_class_id is null or s.class_id = p_class_id)
         and (p_subject_code is null or c.subject_code = p_subject_code)
    ),
    -- 753: buổi Đã chốt đã hết giờ học (chưa Done), kèm hạn hoàn tất theo cơ sở của buổi.
    od as (
      select o.*, o.ends_at + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', o.branch_id)::integer) as complete_due
        from o where o.status_code = 'DA_CHOT' and o.ends_at < now()
    )
    select jsonb_build_object(
      'month', date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date,
      'hours', jsonb_build_object(
        'sessions', (select count(*) from r),
        'hours', coalesce((select sum(r.hours) from r), 0),
        'by_type', coalesce((select jsonb_agg(jsonb_build_object('type_code', t.type_code,
                      'type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = t.type_code),
                      'sessions', t.n, 'hours', t.h) order by t.type_code)
                      from (select r.type_code, count(*) as n, sum(r.hours) as h from r group by r.type_code) t), '[]'::jsonb),
        -- 753 Luật «Dạy thay» (R-LOP-11, như session_labels): buổi Done tôi dạy chính mà giáo viên khung giờ lớp là người khác; đã nằm trong số buổi Done.
        'substitute', (select count(*) from r join app.class_session s on s.id = r.session_id join app.class_slot sl on sl.id = s.slot_id
                        where r.my_role = 'GIAO_VIEN' and sl.teacher_id is not null and s.teacher_id <> sl.teacher_id),
        -- 753: buổi huỷ (có phí hoặc không) trong tháng: không tính giờ dạy.
        'cancelled', (select count(*) from o where o.status_code in ('HUY_CO_PHI', 'HUY_KHONG_PHI')),
        -- 753: buổi Đã chốt đã hết giờ mà chưa Done: chưa tính giờ dạy. first = buổi cũ nhất để hiện tên.
        'not_done', jsonb_build_object('sessions', (select count(*) from od),
                      'first', (select jsonb_build_object('class_code', od.class_code, 'session_no', od.session_no) from od order by od.ends_at, od.id limit 1))),
      'on_time', jsonb_build_object(
        'sessions', (select count(*) from r),
        'on_time', (select count(*) from r where r.late is false),
        'late', (select count(*) from r where r.late),
        'late_hours', coalesce((select sum(r.late_hours) from r where r.late), 0),
        -- Buổi rất cũ không có dấu Đúng/Trễ: đếm riêng, không coi là đúng hạn.
        'unstamped', (select count(*) from r where r.late is null),
        -- 753: buổi Done trễ nhiều nhất (theo dấu Trễ hạn chụp lúc Done).
        'max_late', (select jsonb_build_object('hours', r.late_hours, 'session_id', r.session_id, 'class_code', c.code, 'session_no', r.session_no)
                       from r join app.class c on c.id = r.class_id where r.late order by r.late_hours desc nulls last, r.session_id limit 1),
        -- 753: buổi Đã chốt quá hạn hoàn tất mà chưa Done (còn nợ, chưa có dấu Đúng/Trễ).
        'overdue_open', jsonb_build_object('sessions', (select count(*) from od where od.complete_due < now()),
                          'first', (select jsonb_build_object('class_code', od.class_code, 'session_no', od.session_no)
                                      from od where od.complete_due < now() order by od.complete_due, od.id limit 1)),
        'stages', jsonb_build_object(
          'attendance', (select app.teacher_report_stage_counts(array_agg(r.attendance_state)) from r),
          'review', (select app.teacher_report_stage_counts(array_agg(r.review_state)) from r),
          'homework', (select app.teacher_report_stage_counts(array_agg(r.homework_state)) from r),
          'class_report', (select app.teacher_report_stage_counts(array_agg(r.class_report_state)) from r))),
      'class_report', (select jsonb_build_object(
          'sessions', count(*) filter (where r.class_report_state is not null),
          'exported', count(*) filter (where r.class_report_exported_at is not null and r.class_report_state is not null),
          'exported_on_time', count(*) filter (where r.class_report_state = 'DUNG_HAN'),
          -- 753: phiếu từng em đã xuất (cờ R-V2-38) trên số em có mặt, các buổi Done có em có mặt.
          'slips_exported', coalesce((select count(*) from r r2 join app.session_attendance sa on sa.session_id = r2.session_id
                                        join app.session_student_review sr on sr.attendance_id = sa.id
                                       where r2.present > 0 and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON') and sr.exported), 0),
          'slips_total', coalesce(sum(r.present) filter (where r.present > 0), 0),
          'rate', round(100.0 * count(*) filter (where r.class_report_exported_at is not null and r.class_report_state is not null) -- allow-number: phần trăm
                        / nullif(count(*) filter (where r.class_report_state is not null), 0), 1)) from r)));
end;
$$;

create or replace function app.teacher_report_classes(p_month date default null, p_class_id uuid default null, p_subject_code text default null,
                                                      p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
begin
  perform app.assert_teacher_report_access();
  return (
    with r as materialized (select * from app.teacher_report_rows(p_month, p_class_id, p_subject_code)),
    k as (
      select r.class_id, c.code as class_code, c.subject_code, count(*) as sessions, sum(r.hours) as hours,
             -- 753 Luật «Dạy thay» (R-LOP-11): như teacher_report_summary.
             count(*) filter (where r.my_role = 'GIAO_VIEN' and exists (
               select from app.class_session s join app.class_slot sl on sl.id = s.slot_id
                where s.id = r.session_id and sl.teacher_id is not null and s.teacher_id <> sl.teacher_id)) as substitute,
             count(*) filter (where r.class_report_state is not null) as report_sessions,
             count(*) filter (where r.class_report_state is not null and r.class_report_exported_at is not null) as report_exported,
             -- 753: lượt em có mặt ở buổi có em có mặt (mẫu số phiếu từng em).
             coalesce(sum(r.present) filter (where r.present > 0), 0) as slips_total
        from r join app.class c on c.id = r.class_id
       group by r.class_id, c.code, c.subject_code
    ), page as (
      select * from k order by k.class_code, k.class_id limit v_limit offset greatest(coalesce(p_offset, 0), 0)
    ), att as (
      select r.class_id,
             count(*) filter (where sa.teacher_status_code in ('CO_MAT', 'DI_MUON')) as present,
             count(*) as total
        from r join app.session_attendance sa on sa.session_id = r.session_id
       where r.class_id in (select page.class_id from page)
         and sa.is_active and not sa.is_trial and sa.teacher_status_code is not null
       group by r.class_id
    ), hw as (
      select r.class_id,
             count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')) as required,
             count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG')) as done,
             avg(h.score) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG')) as avg_score
        from r join app.homework_result h on h.session_id = r.session_id
        -- Bỏ bài của em đã bị loại khỏi danh sách buổi giao.
        join app.session_attendance sa on sa.session_id = h.session_id and sa.student_id = h.student_id and sa.is_active
       where r.class_id in (select page.class_id from page)
       group by r.class_id
    ), sl as (
      -- 753: phiếu từng em đã xuất (cờ R-V2-38) theo lớp, chỉ em có mặt, chỉ lớp trên trang.
      select r.class_id, count(*) as slips_exported
        from r
        join app.session_attendance sa on sa.session_id = r.session_id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
        join app.session_student_review sr on sr.attendance_id = sa.id and sr.exported
       where r.class_id in (select page.class_id from page) and r.present > 0
       group by r.class_id
    ), rv as (
      select r.class_id, rc.group_code, avg(sc.score) as avg_score
        from r
        join app.session_review_criterion rc on rc.session_id = r.session_id and rc.enabled
        join app.session_review_score sc on sc.session_criterion_id = rc.id and sc.state = 'DA_DANH_GIA'
        -- Chỉ em đang có mặt: điểm cũ của em sau đó đổi sang Vắng hoặc bị loại khỏi danh sách không tính.
        join app.session_attendance sa on sa.id = sc.attendance_id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
       where r.class_id in (select page.class_id from page)
       group by r.class_id, rc.group_code
    )
    select jsonb_build_object(
      'month', date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date,
      'total', (select count(*) from k),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'class_id', p.class_id, 'class_code', p.class_code, 'subject_code', p.subject_code, 'substitute', p.substitute,
                  'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = p.subject_code),
                  'sessions', p.sessions, 'hours', p.hours,
                  'attendance', jsonb_build_object('present', coalesce(a.present, 0), 'total', coalesce(a.total, 0),
                                                   'rate', round(100.0 * a.present / nullif(a.total, 0), 1)), -- allow-number: phần trăm
                  'homework', jsonb_build_object('required', coalesce(h.required, 0), 'done', coalesce(h.done, 0),
                                                 'rate', round(100.0 * h.done / nullif(h.required, 0), 1), -- allow-number: phần trăm
                                                 'avg_score', round(h.avg_score, 2)), -- allow-number: làm tròn 2 chữ số thập phân của điểm
                  'review_avg', jsonb_build_object(
                     'THAI_DO', (select round(v.avg_score, 2) from rv v where v.class_id = p.class_id and v.group_code = 'THAI_DO'), -- allow-number: làm tròn điểm
                     'TIEP_THU', (select round(v.avg_score, 2) from rv v where v.class_id = p.class_id and v.group_code = 'TIEP_THU'), -- allow-number: làm tròn điểm
                     'VAN_DUNG', (select round(v.avg_score, 2) from rv v where v.class_id = p.class_id and v.group_code = 'VAN_DUNG')), -- allow-number: làm tròn điểm
                  'class_report', jsonb_build_object('sessions', p.report_sessions, 'exported', p.report_exported,
                                                     'slips_exported', coalesce((select x.slips_exported from sl x where x.class_id = p.class_id), 0),
                                                     'slips_total', p.slips_total,
                                                     'rate', round(100.0 * p.report_exported / nullif(p.report_sessions, 0), 1))) -- allow-number: phần trăm
                  order by p.class_code, p.class_id)
                from page p left join att a on a.class_id = p.class_id left join hw h on h.class_id = p.class_id), '[]'::jsonb)));
end;
$$;
