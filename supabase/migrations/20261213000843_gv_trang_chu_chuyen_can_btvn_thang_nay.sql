-- Migration 843 (Code E, 14/12/2026): Trang chủ cổng Giáo viên, ô «Tỷ lệ chuyên cần» và «Hoàn thành BTVN» tính theo THÁNG NÀY
-- (anh Trường chốt 14/12/2026 00:54: thống nhất, không đổi qua lại giữa cửa sổ ngày và «các lớp đang dạy»).
-- app.teacher_home_overview (840) chỉ đổi cửa sổ của hai ô đó: từ ngày 1 tháng này (giờ Việt Nam) đến hôm nay. Điểm nhận xét và biểu đồ
-- xu hướng GIỮ cửa sổ cũ (tham số teacher_home_attendance_days, teacher_home_homework_weeks). Thêm khoá month_start; các khoá cũ giữ nguyên.
-- Chữ ký, quyền gọi, công thức giữ nguyên; không thêm chỉ mục (cùng truy vấn buổi của 840).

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
  v_month_start date := date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh')::date)::date;
  v_ids uuid[];
begin
  -- Quyền: cùng cửa với «Lớp của tôi».
  if app.permission_scope('CLASS', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp.');
  end if;
  v_days := app.get_setting_int('teacher_home_attendance_days')::integer;
  v_weeks := app.get_setting_int('teacher_home_homework_weeks')::integer;
  -- Lùi đủ xa cho cả khoảng liền trước của chuyên cần/nhận xét và các tuần của biểu đồ.
  v_from := least(v_month_start, v_today - greatest(v_weeks * 7, v_days * 2) + 1); -- allow-number: 7 ngày một tuần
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
        from f where f.session_date >= v_month_start -- 843: chuyên cần tính theo THÁNG NÀY
    ), hw as (
      select count(*) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG')) as done,
             count(*) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')) as required
        from f where f.session_date >= v_month_start -- 843: hoàn thành BTVN tính theo THÁNG NÀY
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
      'month_start', v_month_start,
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
