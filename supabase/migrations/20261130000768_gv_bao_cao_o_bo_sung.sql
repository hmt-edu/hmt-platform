-- Migration 768 (Code B, 30/11/2026, B-30-33): các ô GV2-07 «Báo cáo của tôi» (canvas GV2 v10, THIET-KE/gv2-30-11) mà mig 738/739/753 chưa trả.
-- MỘT hàm đọc MỚI, không sửa hàm báo cáo đang chạy (teacher_report_summary/classes/sessions/students giữ nguyên chữ ký và kết quả):
--   app.teacher_report_extras(tháng, lớp, môn) → {
--     month, data_as_of                                  «Dữ liệu đến …» (giờ máy chủ lúc đọc)
--     hours_by_week[{week_start, sessions, hours}]        «Giờ dạy theo tuần», chỉ buổi Done (cùng nguồn teacher_report_rows), tuần bắt đầu Thứ Hai
--     cancelled_by_class[{class_id, cancelled}]           cột «Huỷ» của bảng Giờ dạy theo lớp (buổi huỷ của tôi trong tháng)
--     stage_late_avg_hours{attendance, review, homework, class_report}   «Trễ TB (giờ)» từng khâu: TB số giờ trễ của các buổi khâu đó TRE_HAN
--     class_report{send_due_hours, late_avg_hours, unexported[{session_id, class_id, class_code, session_no, session_date, start_time, send_due}]}
--                                                         «Hạn xuất: n giờ sau giờ kết thúc», «Xuất trễ», bảng «Buổi chưa xuất báo cáo lớp» cột «Hạn xuất»
--     classes_overview{classes, attendance_rate, homework_rate, review_avg}   bốn thẻ đầu tab Lớp học (trừ «Lớp cần chú ý»: chưa có luật)
--     class_trend[{class_id, trend, diff}]                cột «Xu hướng nhận xét» (TB N buổi Done gần nhất của tôi ở lớp so với N buổi trước, N/ngưỡng theo
--                                                         tham số teacher_trend_review_window/_delta như tab Học sinh, mig 752)
--     top_improvers[{student_id, full_name, class_id, class_code, review_avg, diff}]  «Tiến bộ nhiều nhất», tối đa 5 em có diff > 0 (cùng phép so mig 752) }
-- Hạn từng khâu: CÙNG công thức teacher_report_rows (mig 738): điểm danh = max(giờ bắt đầu, lúc chốt) + teacher_attendance_due_minutes;
--   nhận xét, BTVN = giờ kết thúc + teacher_session_complete_hours; xuất báo cáo lớp = giờ kết thúc + teacher_parent_send_due_hours (tham số theo cơ sở của buổi).
-- Quyền: như các hàm báo cáo khác (assert_teacher_report_access = Điểm danh · Xem), chỉ buổi người gọi là giáo viên hoặc trợ giảng.
-- R-GV-13: chỉ tên học sinh và mã lớp, không tiền, SĐT, phụ huynh.
-- Chưa làm (cần chốt): khâu «Nội dung buổi» (chưa có giờ xong nội dung), «Lớp cần chú ý» (chưa có luật/ngưỡng), Xuất Excel/PDF (giao diện).
-- Chỉ mục: không thêm (cùng lối đọc class_session theo giáo viên, trợ giảng như teacher_my_sessions).

create or replace function app.teacher_report_extras(p_month date default null, p_class_id uuid default null, p_subject_code text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_first date := date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date;
  v_next date := (date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date)) + interval '1 month')::date;
  v_me uuid := (select auth.uid());
  v_branch uuid;
  v_top integer := 5; -- allow-number: canvas GV2-07_hoc_sinh «Tiến bộ nhiều nhất · 5 em đầu»
begin
  perform app.assert_teacher_report_access();
  v_branch := (select u.branch_id from app.user_account u where u.id = v_me);
  return (
    with r as materialized (select * from app.teacher_report_rows(v_first, p_class_id, p_subject_code)),
    d as materialized (
      select r.*, c.code as class_code,
             greatest(t.starts_at, coalesce(s.closed_at, t.starts_at))
               + make_interval(mins => app.get_setting_int('teacher_attendance_due_minutes', r.branch_id)::integer) as att_due,
             t.ends_at + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', r.branch_id)::integer) as complete_due,
             t.ends_at + make_interval(hours => app.get_setting_int('teacher_parent_send_due_hours', r.branch_id)::integer) as send_due
        from r
        join app.class_session s on s.id = r.session_id
        join app.class c on c.id = r.class_id
       cross join lateral (select ((r.session_date + r.start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') as starts_at,
                                  ((r.session_date + r.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') as ends_at) t
    ),
    cx as (
      select s.class_id, count(*) as cancelled
        from app.class_session s join app.class c on c.id = s.class_id
       where (s.teacher_id = v_me or s.assistant_id = v_me)
         and s.status_code in ('HUY_CO_PHI', 'HUY_KHONG_PHI')
         and s.session_date >= v_first and s.session_date < v_next
         and (p_class_id is null or s.class_id = p_class_id)
         and (p_subject_code is null or c.subject_code = p_subject_code)
       group by s.class_id
    ),
    -- Buổi Done của tôi ở các lớp có buổi trong tháng, tính tới hết tháng (đủ 2N buổi để so xu hướng).
    hist as materialized (
      select s.id, s.class_id, s.session_date, s.start_time
        from app.class_session s
       where (s.teacher_id = v_me or s.assistant_id = v_me)
         and s.status_code = 'DONE'
         and s.session_date < v_next
         and s.class_id in (select distinct r.class_id from r)
    ),
    facts as materialized (select * from app.session_review_facts(coalesce((select array_agg(h.id) from hist h), '{}'::uuid[]))),
    ctr as (
      select x.class_id, t.trend, t.diff
        from (select h.class_id, c.branch_id, array_agg(ps.score order by h.session_date desc, h.start_time desc, h.id) as scores
                from hist h
                join app.class c on c.id = h.class_id
                join (select f.session_id, avg(f.score) as score from facts f group by f.session_id) ps on ps.session_id = h.id
               group by h.class_id, c.branch_id) x
       cross join lateral app.review_trend_of(x.scores, app.get_setting_int('teacher_trend_review_window', x.branch_id)::integer,
                                              app.get_setting_numeric('teacher_trend_review_delta', x.branch_id)) t
    ),
    -- Em có điểm nhận xét ở buổi của tôi trong tháng: TB tháng và xu hướng trên các buổi của tôi ở lớp đó.
    stu as (
      select x.student_id, x.class_id, x.branch_id, x.scores,
             (select avg(f.score) from facts f join r on r.session_id = f.session_id
               where f.student_id = x.student_id and r.class_id = x.class_id) as month_avg
        from (select pf.student_id, h.class_id, c.branch_id, array_agg(pf.score order by h.session_date desc, h.start_time desc, h.id) as scores
                from (select f.student_id, f.session_id, avg(f.score) as score from facts f group by f.student_id, f.session_id) pf
                join hist h on h.id = pf.session_id
                join app.class c on c.id = h.class_id
               group by pf.student_id, h.class_id, c.branch_id) x
    ),
    imp as (
      select s.student_id, s.class_id, s.month_avg, t.diff
        from stu s
       cross join lateral app.review_trend_of(s.scores, app.get_setting_int('teacher_trend_review_window', s.branch_id)::integer,
                                              app.get_setting_numeric('teacher_trend_review_delta', s.branch_id)) t
       where s.month_avg is not null and t.diff > 0
       order by t.diff desc, s.month_avg desc, s.student_id
       limit v_top
    ),
    att as (
      select count(*) filter (where sa.teacher_status_code in ('CO_MAT', 'DI_MUON')) as present, count(*) as total
        from r join app.session_attendance sa on sa.session_id = r.session_id
       where sa.is_active and not sa.is_trial and sa.teacher_status_code is not null
    ),
    hw as (
      select count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')) as required,
             count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG')) as done
        from r join app.homework_result h on h.session_id = r.session_id
        join app.session_attendance sa on sa.session_id = h.session_id and sa.student_id = h.student_id and sa.is_active
    )
    select jsonb_build_object(
      'month', v_first,
      'data_as_of', now(),
      'hours_by_week', coalesce((select jsonb_agg(jsonb_build_object('week_start', w.week_start, 'sessions', w.n, 'hours', w.h) order by w.week_start)
                                   from (select date_trunc('week', r.session_date)::date as week_start, count(*) as n, sum(r.hours) as h
                                           from r group by 1) w), '[]'::jsonb),
      'cancelled_by_class', coalesce((select jsonb_agg(jsonb_build_object('class_id', cx.class_id, 'cancelled', cx.cancelled) order by cx.class_id)
                                        from cx), '[]'::jsonb),
      'stage_late_avg_hours', (select jsonb_build_object(
          'attendance', round(avg(extract(epoch from d.attendance_done_at - d.att_due) / 3600) filter (where d.attendance_state = 'TRE_HAN'), 1), -- allow-number: giây ra giờ, một chữ số
          'review', round(avg(extract(epoch from d.review_done_at - d.complete_due) / 3600) filter (where d.review_state = 'TRE_HAN'), 1), -- allow-number: giây ra giờ, một chữ số
          'homework', round(avg(extract(epoch from d.homework_done_at - d.complete_due) / 3600) filter (where d.homework_state = 'TRE_HAN'), 1), -- allow-number: giây ra giờ, một chữ số
          'class_report', round(avg(extract(epoch from d.class_report_exported_at - d.send_due) / 3600) filter (where d.class_report_state = 'TRE_HAN'), 1)) -- allow-number: giây ra giờ, một chữ số
        from d),
      'class_report', jsonb_build_object(
          'send_due_hours', app.get_setting_int('teacher_parent_send_due_hours', v_branch),
          'late_avg_hours', (select round(avg(extract(epoch from d.class_report_exported_at - d.send_due) / 3600) filter (where d.class_report_state = 'TRE_HAN'), 1) from d), -- allow-number: giây ra giờ, một chữ số
          'unexported', coalesce((select jsonb_agg(jsonb_build_object('session_id', d.session_id, 'class_id', d.class_id, 'class_code', d.class_code,
                                    'session_no', d.session_no, 'session_date', d.session_date, 'start_time', d.start_time, 'send_due', d.send_due)
                                    order by d.send_due, d.session_id)
                                    from d where d.present > 0 and d.class_report_exported_at is null), '[]'::jsonb)),
      'classes_overview', jsonb_build_object(
          'classes', (select count(distinct r.class_id) from r),
          'attendance_rate', (select round(100.0 * att.present / nullif(att.total, 0), 1) from att), -- allow-number: phần trăm
          'homework_rate', (select round(100.0 * hw.done / nullif(hw.required, 0), 1) from hw), -- allow-number: phần trăm
          'review_avg', (select round(avg(f.score), 2) from facts f join r on r.session_id = f.session_id)), -- allow-number: làm tròn điểm
      'class_trend', coalesce((select jsonb_agg(jsonb_build_object('class_id', ctr.class_id, 'trend', ctr.trend, 'diff', ctr.diff) order by ctr.class_id)
                                 from ctr), '[]'::jsonb),
      'top_improvers', coalesce((select jsonb_agg(jsonb_build_object('student_id', i.student_id, 'full_name', st.full_name,
                                    'class_id', i.class_id, 'class_code', c.code, 'review_avg', round(i.month_avg, 1), 'diff', i.diff) -- allow-number: một chữ số như canvas
                                    order by i.diff desc, i.month_avg desc, i.student_id)
                                   from imp i join app.student st on st.id = i.student_id join app.class c on c.id = i.class_id), '[]'::jsonb)));
end;
$$;

revoke execute on function app.teacher_report_extras(date, uuid, text) from public, anon, authenticated;
grant execute on function app.teacher_report_extras(date, uuid, text) to authenticated;
comment on function app.teacher_report_extras(date, uuid, text) is
  'GV2-07: ô bổ sung của «Báo cáo của tôi» (giờ theo tuần, huỷ theo lớp, trễ TB từng khâu, hạn xuất, thẻ Lớp học, xu hướng lớp, tiến bộ nhiều nhất). Chỉ buổi của người gọi.';
