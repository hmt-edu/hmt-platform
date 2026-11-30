-- Migration 738 (Code C, 30/11/2026, thẻ C-30-08): hàm đọc cho GV2-07 «Báo cáo của tôi» (BA Cổng Giáo viên 29/11 mục 10, anh OK).
-- Chỉ của mình: buổi Done mà người gọi là giáo viên hoặc trợ giảng (R-GV-14); buổi huỷ, buổi bị thay không tính. Tháng theo ngày buổi.
-- Lọc chung: tháng, lớp, môn. Quyền: Điểm danh · Xem (như app.teacher_my_hours).
--   app.teacher_report_summary(tháng, lớp, môn): một lần gọi cho các ô đầu màn: giờ dạy, đúng hạn tách khâu, xuất báo cáo lớp.
--   app.teacher_report_sessions(tháng, lớp, môn, số dòng, bỏ qua): từng buổi kèm giờ xong và kết quả từng khâu (phân trang ở máy chủ).
--   app.teacher_report_classes(tháng, lớp, môn, số dòng, bỏ qua): từng lớp: chuyên cần, BTVN (R-GV-12), nhận xét theo 3 nhóm, tỉ lệ xuất báo cáo lớp.
-- Hạn từng khâu (R-GV-06, BA mục 3), tham số đọc theo cơ sở của buổi lúc gọi (chỉ dấu Đúng/Trễ chung được chụp lúc Done, R-GV-05):
--   Điểm danh: attendance_done_at ≤ max(giờ bắt đầu, lúc chốt danh sách) + teacher_attendance_due_minutes.
--   Nhận xét: review_done_at ≤ giờ kết thúc + teacher_session_complete_hours; chỉ khi buổi có em có mặt.
--   BTVN: homework_done_at ≤ hạn hoàn tất; chỉ khi buổi trước có giao (R-GV-10).
--   Xuất báo cáo lớp: lần xuất đầu (app.session_class_report_export) ≤ giờ kết thúc + teacher_parent_send_due_hours; chỉ khi có em có mặt.
-- Kết quả khâu: DUNG_HAN, TRE_HAN (xong sau hạn), CHUA_XONG (chưa xong, đã quá hạn), CHUA_TOI_HAN (chưa xong, còn hạn), null (không áp dụng).
-- ---------------------------------------------------------------------------

-- Kết quả một khâu từ (có áp dụng, giờ xong, hạn).
create or replace function app.teacher_report_stage(p_applies boolean, p_done_at timestamptz, p_due timestamptz)
returns text
language sql
stable
set search_path = ''
as $$
  select case when not p_applies then null
              when p_done_at is not null then case when p_done_at <= p_due then 'DUNG_HAN' else 'TRE_HAN' end
              when now() > p_due then 'CHUA_XONG'
              else 'CHUA_TOI_HAN' end;
$$;

-- Hàm nền (nội bộ): buổi của tôi trong phạm vi lọc, kèm hạn và kết quả từng khâu. Không cấp cho người dùng.
create or replace function app.teacher_report_rows(p_month date, p_class_id uuid, p_subject_code text)
returns table (
  session_id uuid, class_id uuid, branch_id uuid, session_no integer, session_date date, start_time time, end_time time, type_code text,
  my_role text, hours numeric, late boolean, late_hours numeric, present integer,
  attendance_done_at timestamptz, attendance_state text,
  review_done_at timestamptz, review_state text,
  homework_done_at timestamptz, homework_state text,
  class_report_exported_at timestamptz, class_report_state text)
language sql
stable
security definer
set search_path = ''
as $$
  with b as (
    select date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date as m_first
  ), mine as (
    select s.*,
           ((s.session_date + s.start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') as starts_at,
           ((s.session_date + s.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') as ends_at,
           case when s.teacher_id = (select auth.uid()) then 'GIAO_VIEN' else 'TRO_GIANG' end as my_role
      from app.class_session s, b
     where ((s.teacher_id = (select auth.uid())) or (s.assistant_id = (select auth.uid())))
       and s.status_code = 'DONE'
       and s.session_date >= b.m_first and s.session_date < (b.m_first + interval '1 month')::date
       and (p_class_id is null or s.class_id = p_class_id)
       and (p_subject_code is null or exists (select from app.class c where c.id = s.class_id and c.subject_code = p_subject_code))
  ), due as (
    select m.*,
           greatest(m.starts_at, coalesce(m.closed_at, m.starts_at))
             + make_interval(mins => app.get_setting_int('teacher_attendance_due_minutes', m.branch_id)::integer) as att_due,
           m.ends_at + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', m.branch_id)::integer) as complete_due,
           m.ends_at + make_interval(hours => app.get_setting_int('teacher_parent_send_due_hours', m.branch_id)::integer) as send_due,
           (select count(*)::integer from app.session_attendance sa
             where sa.session_id = m.id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')) as present,
           (app.homework_progress(m.id) ->> 'state') = 'CAN_CHAM' as hw_applies,
           (select min(e.exported_at) from app.session_class_report_export e where e.session_id = m.id) as first_export,
           -- Buổi có giờ xong từng việc: điểm danh đã ghi giờ và không muộn hơn lúc Done. Buổi Done trước khi hệ thống ghi giờ (migration 722)
           -- hoặc chỉ được ghi giờ khi chạm lại sau Done: ba khâu điểm danh, nhận xét, BTVN là «không áp dụng» (Ra soát RS-30-05).
           (m.attendance_done_at is not null and (m.completion_stamped_at is null or m.attendance_done_at <= m.completion_stamped_at)) as has_stamps
      from mine m
  )
  select d.id, d.class_id, d.branch_id, d.session_no, d.session_date, d.start_time, d.end_time, d.type_code,
         d.my_role, app.session_hours(d.id), d.completion_late, d.completion_late_hours, d.present,
         d.attendance_done_at, app.teacher_report_stage(d.has_stamps, d.attendance_done_at, d.att_due),
         d.review_done_at, app.teacher_report_stage(d.has_stamps and d.present > 0, d.review_done_at, d.complete_due),
         d.homework_done_at, app.teacher_report_stage(d.has_stamps and d.hw_applies, d.homework_done_at, d.complete_due),
         d.first_export, app.teacher_report_stage(d.present > 0, d.first_export, d.send_due)
    from due d;
$$;

revoke execute on function app.teacher_report_rows(date, uuid, text) from public, anon, authenticated;
revoke execute on function app.teacher_report_stage(boolean, timestamptz, timestamptz) from public, anon, authenticated;

-- Đếm kết quả một khâu.
create or replace function app.teacher_report_stage_counts(p_states text[])
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object(
    'on_time', (select count(*) from unnest(p_states) x where x = 'DUNG_HAN'),
    'late', (select count(*) from unnest(p_states) x where x = 'TRE_HAN'),
    'missing', (select count(*) from unnest(p_states) x where x = 'CHUA_XONG'),
    'pending', (select count(*) from unnest(p_states) x where x = 'CHUA_TOI_HAN'));
$$;
revoke execute on function app.teacher_report_stage_counts(text[]) from public, anon, authenticated;

-- Quyền chung của ba hàm đọc.
create or replace function app.assert_teacher_report_access()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if app.permission_scope('ATTENDANCE', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem báo cáo giờ dạy.');
  end if;
end;
$$;
revoke execute on function app.assert_teacher_report_access() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- app.teacher_report_summary: ô đầu màn.
-- → {month, hours{sessions, hours, by_type[{type_code, type_name, sessions, hours}]},
--    on_time{sessions, on_time, late, late_hours, unstamped, stages{attendance, review, homework, class_report: {on_time, late, missing, pending}}},
--    class_report{sessions, exported, exported_on_time, rate}}. rate là phần trăm, null khi không có buổi cần xuất.
-- ---------------------------------------------------------------------------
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
    with r as materialized (select * from app.teacher_report_rows(p_month, p_class_id, p_subject_code))
    select jsonb_build_object(
      'month', date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date,
      'hours', jsonb_build_object(
        'sessions', (select count(*) from r),
        'hours', coalesce((select sum(r.hours) from r), 0),
        'by_type', coalesce((select jsonb_agg(jsonb_build_object('type_code', t.type_code,
                      'type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = t.type_code),
                      'sessions', t.n, 'hours', t.h) order by t.type_code)
                      from (select r.type_code, count(*) as n, sum(r.hours) as h from r group by r.type_code) t), '[]'::jsonb)),
      'on_time', jsonb_build_object(
        'sessions', (select count(*) from r),
        'on_time', (select count(*) from r where r.late is false),
        'late', (select count(*) from r where r.late),
        'late_hours', coalesce((select sum(r.late_hours) from r where r.late), 0),
        -- Buổi rất cũ không có dấu Đúng/Trễ: đếm riêng, không coi là đúng hạn.
        'unstamped', (select count(*) from r where r.late is null),
        'stages', jsonb_build_object(
          'attendance', (select app.teacher_report_stage_counts(array_agg(r.attendance_state)) from r),
          'review', (select app.teacher_report_stage_counts(array_agg(r.review_state)) from r),
          'homework', (select app.teacher_report_stage_counts(array_agg(r.homework_state)) from r),
          'class_report', (select app.teacher_report_stage_counts(array_agg(r.class_report_state)) from r))),
      'class_report', (select jsonb_build_object(
          'sessions', count(*) filter (where r.class_report_state is not null),
          'exported', count(*) filter (where r.class_report_exported_at is not null and r.class_report_state is not null),
          'exported_on_time', count(*) filter (where r.class_report_state = 'DUNG_HAN'),
          'rate', round(100.0 * count(*) filter (where r.class_report_exported_at is not null and r.class_report_state is not null) -- allow-number: phần trăm
                        / nullif(count(*) filter (where r.class_report_state is not null), 0), 1)) from r)));
end;
$$;


-- ---------------------------------------------------------------------------
-- app.teacher_report_sessions: từng buổi, mới nhất trước.
-- → {month, total, rows[{session_id, session_date, start_time, end_time, class_id, class_code, subject_name, session_no, type_code, type_name,
--    my_role, hours, late, late_hours, attendance_done_at, attendance_state, review_done_at, review_state, homework_done_at, homework_state,
--    class_report_exported_at, class_report_state}]}.
-- Số dòng mặc định list_page_size_default, tối đa list_page_size_max.
-- ---------------------------------------------------------------------------
create or replace function app.teacher_report_sessions(p_month date default null, p_class_id uuid default null, p_subject_code text default null,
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
    with r as materialized (select * from app.teacher_report_rows(p_month, p_class_id, p_subject_code))
    select jsonb_build_object(
      'month', date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date,
      'total', (select count(*) from r),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'session_id', x.session_id, 'session_date', x.session_date, 'start_time', x.start_time, 'end_time', x.end_time,
                  'class_id', x.class_id, 'class_code', c.code,
                  'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
                  'session_no', x.session_no, 'type_code', x.type_code,
                  'type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = x.type_code),
                  'my_role', x.my_role, 'hours', x.hours, 'late', x.late, 'late_hours', x.late_hours,
                  'attendance_done_at', x.attendance_done_at, 'attendance_state', x.attendance_state,
                  'review_done_at', x.review_done_at, 'review_state', x.review_state,
                  'homework_done_at', x.homework_done_at, 'homework_state', x.homework_state,
                  'class_report_exported_at', x.class_report_exported_at, 'class_report_state', x.class_report_state)
                  order by x.session_date desc, x.start_time desc, x.session_id)
                from (select * from r order by r.session_date desc, r.start_time desc, r.session_id
                       limit v_limit offset greatest(coalesce(p_offset, 0), 0)) x
                join app.class c on c.id = x.class_id), '[]'::jsonb)));
end;
$$;

-- ---------------------------------------------------------------------------
-- app.teacher_report_classes: từng lớp có buổi của tôi trong tháng; chỉ tính buổi của tôi. Xếp theo mã lớp.
-- → {month, total, rows[{class_id, class_code, subject_name, sessions, hours,
--    attendance{present, total, rate}  (Có mặt + Đi muộn ÷ dòng đã điểm danh còn hiệu lực, không tính học thử),
--    homework{required, done, rate, avg_score}  (R-GV-12: tính ở buổi giao; Không áp dụng không tính; Nộp sau chưa cập nhật chưa tính;
--                                                 điểm TB chỉ từ Đã chấm và Làm chưa xong, không gộp Không làm thành 0),
--    review_avg{THAI_DO, TIEP_THU, VAN_DUNG}  (điểm 1–5 các ô Đã đánh giá, tiêu chí đang bật, em có mặt; buổi kiểm tra không có nhận xét tiêu chí),
--    class_report{sessions, exported, rate}}]}.
-- ---------------------------------------------------------------------------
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
             count(*) filter (where r.class_report_state is not null) as report_sessions,
             count(*) filter (where r.class_report_state is not null and r.class_report_exported_at is not null) as report_exported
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
                  'class_id', p.class_id, 'class_code', p.class_code,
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
                                                     'rate', round(100.0 * p.report_exported / nullif(p.report_sessions, 0), 1))) -- allow-number: phần trăm
                  order by p.class_code, p.class_id)
                from page p left join att a on a.class_id = p.class_id left join hw h on h.class_id = p.class_id), '[]'::jsonb)));
end;
$$;

revoke execute on function app.teacher_report_summary(date, uuid, text) from public, anon, authenticated;
grant execute on function app.teacher_report_summary(date, uuid, text) to authenticated;
revoke execute on function app.teacher_report_sessions(date, uuid, text, integer, integer) from public, anon, authenticated;
grant execute on function app.teacher_report_sessions(date, uuid, text, integer, integer) to authenticated;
revoke execute on function app.teacher_report_classes(date, uuid, text, integer, integer) from public, anon, authenticated;
grant execute on function app.teacher_report_classes(date, uuid, text, integer, integer) to authenticated;

comment on function app.teacher_report_summary(date, uuid, text) is 'GV2-07: ô đầu màn Báo cáo của tôi (giờ dạy, đúng hạn tách khâu, xuất báo cáo lớp). Chỉ buổi của người gọi.';
comment on function app.teacher_report_sessions(date, uuid, text, integer, integer) is 'GV2-07: từng buổi Done của người gọi kèm kết quả từng khâu. Phân trang ở máy chủ.';
comment on function app.teacher_report_classes(date, uuid, text, integer, integer) is 'GV2-07: từng lớp (chuyên cần, BTVN R-GV-12, nhận xét 3 nhóm, xuất báo cáo lớp), chỉ buổi của người gọi.';
