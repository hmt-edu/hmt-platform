-- Migration 840 (Code E, 13/12/2026, nhóm hàm 2 cổng Giáo viên, Chat duyệt 21:24): số liệu Trang chủ (vòng %, xu hướng) và «so với tháng trước» ở Báo cáo.
-- Chỉ THÊM: hai tham số mới và hai hàm đọc; không đổi bảng, cột, hàm đang có. Luật: R-GV-26 (chuyên cần), R-GV-12 (BTVN), R-GV-01..04 (nhận xét),
-- R-GV-08 (chỉ lớp mình), R-GV-13 (không SĐT, phụ huynh).
-- Chỉ mục: không thêm. Đọc class_session theo class_id, session_attendance theo session_id (chỉ mục đã có ở mig 745/831); EXPLAIN dán ở PR.

-- ---------------------------------------------------------------------------
-- 1. Hai tham số (QT-09, nhóm «SLA giáo viên», ghi đè theo cơ sở): cửa sổ tính của vòng % ở Trang chủ.
-- ---------------------------------------------------------------------------
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('teacher_home_attendance_days', 'Trang chủ giáo viên: số ngày tính chuyên cần và điểm nhận xét', 'INT', 'ngày', 1, 90, '7', true, 'SLA_GIAO_VIEN', null,
   'Vòng Chuyên cần và điểm nhận xét ở Trang chủ giáo viên tính trên bấy nhiêu ngày gần nhất; mũi tên so với khoảng liền trước cùng độ dài.'),
  ('teacher_home_homework_weeks', 'Trang chủ giáo viên: số tuần tính hoàn thành BTVN', 'INT', 'tuần', 1, 12, '4', true, 'SLA_GIAO_VIEN', null,
   'Vòng Hoàn thành BTVN ở Trang chủ giáo viên tính trên bấy nhiêu tuần gần nhất; cũng là số cột của biểu đồ xu hướng điểm nhận xét theo tuần.')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- ---------------------------------------------------------------------------
-- 2. app.teacher_home_overview() → jsonb
--   {attendance_rate, attendance_days, homework_rate, homework_weeks, review_avg, review_delta,
--    trend[{week_start, review_avg}]}   (cũ → mới; tỷ lệ là %, 1 chữ số thập phân; chưa có dữ liệu thì null, không phải 0)
-- Làm gì: số liệu tổng của TẤT CẢ lớp đang học tôi dạy hoặc trợ giảng, trên buổi Đã chốt/Done đã qua (như «Lớp của tôi»).
-- Ai gọi: giáo viên, trợ giảng, quản lý, Admin có quyền Lớp · Xem; chỉ thấy lớp mình dạy (R-GV-08). Không SĐT, phụ huynh (R-GV-13).
-- Luật: chuyên cần = có mặt hoặc đi muộn / buổi đã điểm danh (R-GV-26, học thử không tính); hoàn thành BTVN = đã làm / phải làm (R-GV-12);
--   điểm nhận xét = trung bình ô Đã đánh giá của em có mặt (R-GV-04). review_delta = điểm khoảng gần nhất trừ khoảng liền trước.
-- ---------------------------------------------------------------------------
create or replace function app.teacher_home_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_days integer;
  v_weeks integer;
  v_from date;
  v_ids uuid[];
begin
  -- Quyền: cùng cửa với «Lớp của tôi».
  if app.permission_scope('CLASS', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp.');
  end if;
  v_days := app.get_setting_int('teacher_home_attendance_days')::integer;
  v_weeks := app.get_setting_int('teacher_home_homework_weeks')::integer;
  -- Lùi đủ xa cho cả khoảng liền trước của chuyên cần/nhận xét và các tuần của biểu đồ.
  v_from := v_today - greatest(v_weeks * 7, v_days * 2) + 1; -- allow-number: 7 ngày một tuần
  select coalesce(array_agg(s.id), '{}') into v_ids
    from app.class c
    join app.class_session s on s.class_id = c.id and s.status_code in ('DA_CHOT', 'DONE') and s.session_date between v_from and v_today
   where c.status_code not in ('HUY', 'TU_CHOI', 'DA_DONG')
     and (exists (select from app.class_slot sl where sl.class_id = c.id and sl.is_active and (sl.teacher_id = v_uid or sl.assistant_id = v_uid))
          or exists (select from app.class_session s2 where s2.class_id = c.id and (s2.teacher_id = v_uid or s2.assistant_id = v_uid)));
  return (
    with sd as (select s.id, s.session_date from app.class_session s where s.id = any (v_ids)),
    f as materialized (select x.*, sd.session_date from app.session_student_facts(v_ids) x join sd on sd.id = x.session_id),
    v as materialized (select x.*, sd.session_date from app.session_review_facts(v_ids) x join sd on sd.id = x.session_id),
    att as (
      select count(*) filter (where f.present) as present, count(*) filter (where f.marked) as marked
        from f where f.session_date > v_today - v_days
    ), hw as (
      select count(*) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG')) as done,
             count(*) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')) as required
        from f where f.session_date > v_today - v_weeks * 7 -- allow-number: 7 ngày một tuần
    ), rv as (
      select avg(v.score) filter (where v.session_date > v_today - v_days) as cur,
             avg(v.score) filter (where v.session_date <= v_today - v_days and v.session_date > v_today - v_days * 2) as prev -- allow-number: gấp đôi cửa sổ = khoảng liền trước cùng độ dài
        from v
    ), wk as (
      -- Tuần i (0 = gần nhất) phủ (hôm nay − 7(i+1), hôm nay − 7i]; week_start là ngày đầu của tuần đó.
      select i, v_today - 7 * (i + 1) + 1 as week_start, -- allow-number: 7 ngày một tuần
             (select avg(v.score) from v where v.session_date > v_today - 7 * (i + 1) and v.session_date <= v_today - 7 * i) as avg_score -- allow-number: 7 ngày một tuần
        from generate_series(0, v_weeks - 1) i
    )
    select jsonb_build_object(
      'attendance_rate', (select round(100.0 * att.present / nullif(att.marked, 0), 1) from att), -- allow-number: phần trăm
      'attendance_days', v_days,
      'homework_rate', (select round(100.0 * hw.done / nullif(hw.required, 0), 1) from hw), -- allow-number: phần trăm
      'homework_weeks', v_weeks,
      'review_avg', (select round(rv.cur, 2) from rv), -- allow-number: làm tròn điểm
      'review_delta', (select round(rv.cur - rv.prev, 2) from rv), -- allow-number: làm tròn điểm
      'trend', coalesce((select jsonb_agg(jsonb_build_object('week_start', wk.week_start, 'review_avg', round(wk.avg_score, 2)) -- allow-number: làm tròn điểm
                                          order by wk.week_start) from wk), '[]'::jsonb)));
end;
$$;
revoke execute on function app.teacher_home_overview() from public, anon;
grant execute on function app.teacher_home_overview() to authenticated;

-- ---------------------------------------------------------------------------
-- 3. app.teacher_report_month_compare(tháng, lớp, môn) → jsonb
--   {month, prev_month, hours, hours_delta, late_sessions, late_delta, attention_total, attention_delta}
-- Làm gì: số liệu của ba thẻ đầu Báo cáo cho tháng liền trước, cùng bộ lọc lớp/môn, và chênh lệch so với tháng đang xem.
-- Ai gọi: như app.teacher_report_summary (assert_teacher_report_access). Tháng trước chưa có buổi nào thì mọi delta là null (không so với 0).
-- Luật: dùng lại nguyên các hàm của báo cáo (teacher_report_summary, teacher_report_students), không tính lại công thức.
-- ---------------------------------------------------------------------------
create or replace function app.teacher_report_month_compare(p_month date default null, p_class_id uuid default null, p_subject_code text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_cur date := date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date;
  v_prev date := (date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date)) - interval '1 month')::date;
  s_cur jsonb; s_prev jsonb; a_cur integer; a_prev integer;
  v_has_prev boolean;
begin
  perform app.assert_teacher_report_access();
  s_cur := app.teacher_report_summary(v_cur, p_class_id, p_subject_code);
  s_prev := app.teacher_report_summary(v_prev, p_class_id, p_subject_code);
  a_cur := (app.teacher_report_students(v_cur, p_class_id, p_subject_code, true, 1) ->> 'total')::integer;
  a_prev := (app.teacher_report_students(v_prev, p_class_id, p_subject_code, true, 1) ->> 'total')::integer;
  -- Tháng trước «có dữ liệu» khi có buổi Done tính giờ; không thì không so sánh.
  v_has_prev := coalesce((s_prev -> 'hours' ->> 'sessions')::integer, 0) > 0;
  return jsonb_build_object(
    'month', v_cur, 'prev_month', v_prev,
    'hours', (s_prev -> 'hours' ->> 'hours')::numeric,
    'hours_delta', case when v_has_prev then (s_cur -> 'hours' ->> 'hours')::numeric - (s_prev -> 'hours' ->> 'hours')::numeric end,
    'late_sessions', (s_prev -> 'on_time' ->> 'late')::integer,
    'late_delta', case when v_has_prev then (s_cur -> 'on_time' ->> 'late')::integer - (s_prev -> 'on_time' ->> 'late')::integer end,
    'attention_total', a_prev,
    'attention_delta', case when v_has_prev then a_cur - a_prev end);
end;
$$;
revoke execute on function app.teacher_report_month_compare(date, uuid, text) from public, anon;
grant execute on function app.teacher_report_month_compare(date, uuid, text) to authenticated;
