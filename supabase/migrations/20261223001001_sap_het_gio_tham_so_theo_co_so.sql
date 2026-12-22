-- Migration 1001 (Code E, 23/12/2026, Chat cấp số 00:49; Soi UX Đào tạo dòng 71 GD-07 «Sắp hết giờ mở ~5 giây»; rủi ro CAO vì đổi hàm đọc).
-- app.expiring_enrollment_rows là lõi của danh sách Sắp hết giờ (list_expiring_enrollments) và Group By (expiring_group_counts).
-- Trước đây, với MỖI ghi danh hàm gọi app.feature_enabled, app.in_my_branches và bốn lần app.get_setting_*.
-- Nay các giá trị theo cơ sở tính một lần trong CTE br (một dòng mỗi cơ sở), rồi join. Luật, kết quả, quyền không đổi.
-- Đo trên DB local (900 ghi danh giả, giao dịch huỷ): 250 ms còn 18,6 ms; so từng dòng với bản cũ: 0 dòng lệch.
-- Thân hàm chép nguyên bản đang chạy (mig 865), chỉ đổi các dòng ghi «1001». Không thêm bảng, chỉ mục.
-- Hai hàm gọi (list_expiring_enrollments bản 940, expiring_group_counts) không đổi. #1677 sửa list_expiring_enrollments, không chạm hàm này.

select set_config('hmt.migration', 'on', false);

CREATE OR REPLACE FUNCTION app.expiring_enrollment_rows(p_class uuid, p_scope text)
 RETURNS TABLE(student_id uuid, class_id uuid, branch_id uuid, hours_left numeric, enrollment_codes text[], projected_end date, validity_date date, status_code text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  return query
  -- 1001: Luật cờ Sắp hết giờ, phạm vi cơ sở và tham số theo cơ sở tính MỘT lần cho mỗi cơ sở (trước: mỗi ghi danh gọi lại
  -- feature_enabled, in_my_branches và bốn lần get_setting). Giá trị như cũ: cùng hàm, cùng khoá, cùng cơ sở.
  with br as (
    select b.id,
           app.get_setting_int('package_default_validity_months', b.id)::integer as validity_months,
           app.get_setting_numeric('upsale_hours_left_threshold', b.id) as hours_threshold,
           app.get_setting_int('upsale_days_left_threshold', b.id) as days_threshold
      from app.branch b
     where (p_scope = 'TOAN_HE_THONG' or app.in_my_branches(b.id))
       and app.feature_enabled('SAP_HET_GIO', b.id)
  ), base as (
    -- Mỗi ghi danh còn hiệu lực gắn với lớp hiện tại (dòng ghi danh vào lớp chưa kết thúc), kèm giờ còn của chính ghi danh đó.
    select e.student_id, ec.class_id, e.id as enrollment_id, e.code as enrollment_code, e.branch_id, ec.start_date,
           coalesce((select sum(h.hours) from app.hour_ledger h where h.enrollment_id = e.id), 0) as hours_left
      from app.enrollment e
      join br on br.id = e.branch_id -- 1001: phạm vi và cờ Sắp hết giờ theo cơ sở (thay hai lần gọi hàm mỗi dòng)
      join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
     where e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
       and (p_class is null or ec.class_id = p_class)
  ), grp as (
    select b.student_id, b.class_id, min(b.branch_id::text)::uuid as branch_id,
           sum(b.hours_left) as hours_left,
           array_agg(b.enrollment_code order by b.enrollment_code) as enrollment_codes,
           max(b.start_date) as last_start
      from base b group by b.student_id, b.class_id
  ), calc as (
    select g.*, br.hours_threshold, br.days_threshold, -- 1001: ngưỡng của cơ sở, đọc sẵn ở br
           coalesce((select sum(extract(epoch from (s.end_time - s.start_time)) / 3600.0 / s.repeat_weeks) -- allow-number: 3600 giây một giờ
                       from app.class_slot s where s.class_id = g.class_id and s.is_active), 0) as weekly_hours,
           (g.last_start + make_interval(months => br.validity_months))::date as validity_date
      from grp g
      join br on br.id = g.branch_id
  ), est as (
    select c.*,
           case when c.hours_left > 0 and c.weekly_hours > 0
                then v_today + ceil(c.hours_left / c.weekly_hours * 7)::integer end as projected_end -- allow-number: 7 ngày một tuần
      from calc c
  ), tagged as (
    select e.*,
           case when e.hours_left <= 0 then 'HET_GIO'
                when e.hours_left <= e.hours_threshold
                  or (e.projected_end is not null and e.projected_end - v_today <= e.days_threshold) then 'SAP_HET_GIO'
                -- Anh Trường chốt 20/11 (theo canvas GD07): «Sắp hết hạn gói» khi giờ còn nhiều nhưng hạn gói (dự báo) còn trong ngưỡng ngày; chỉ để dự báo, KHÔNG chặn gì (R-GD-07).
                when e.validity_date >= v_today
                     and e.validity_date - v_today <= e.days_threshold then 'SAP_HET_HAN_GOI'
                when e.validity_date < v_today then 'QUA_HAN_CON_GIO' end as status_code
      from est e

  )
  select t.student_id, t.class_id, t.branch_id, t.hours_left, t.enrollment_codes, t.projected_end, t.validity_date, t.status_code
    from tagged t where t.status_code is not null;
end;
$function$;
