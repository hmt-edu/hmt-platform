-- GV16 Báo cáo giờ dạy: giờ theo nhóm loại buổi, theo loại lớp, theo từng lớp, theo tuần (Code C, 14/12/2026, Chat giao 16:26 theo yêu cầu Code D).
-- Chat chốt 4 điểm 17:42 14/12: nhóm loại buổi, loại lớp, tỷ lệ, cắt tuần theo tháng (đúng như mô tả dưới).
-- Luật: R-GV-14 (chỉ buổi Done của mình, theo ngày buổi, buổi huỷ/bị thay không tính). Chỉ đọc, không đổi dữ liệu; không đổi app.teacher_report_summary.
-- Làm gì: app.teacher_report_hours_breakdown(tháng, lớp, môn): một lần gọi cho bốn khối của màn GV16. Cùng quyền (Điểm danh · Xem) và cùng nền
--   app.teacher_report_rows (mig 738) như teacher_report_summary, nên cùng phạm vi lọc và cùng cách tính giờ (app.session_hours).
-- Trả: {month, total_hours, sessions,
--   by_session_group: [{group_code, group_name, sessions, hours}]  (THUONG, BO_SUNG, KHAC; đủ ba nhóm kể cả 0),
--   by_class_kind:    [{kind_code, kind_name, sessions, hours}]     (CHUNG, RIENG; đủ hai loại),
--   by_class:         [{class_id, class_code, subject_code, kind_code, sessions, hours, rate}]  (rate phần trăm, 1 số lẻ; giờ nhiều trước),
--   by_week:          [{week_start, hours}]                           (tuần bắt đầu thứ Hai, cắt theo ranh giới tháng; tổng = total_hours)}.
-- Nhóm loại buổi (điểm 1): THUONG = CHINH, CUNG_CO; BO_SUNG = HOC_BU, BO_TRO; KHAC = mọi loại còn lại (Kiểm tra...).
-- Loại lớp (điểm 2): RIENG = class_type_code LR; CHUNG = các loại còn lại (CB, NC).
-- Chỉ mục: không cần, đọc qua teacher_report_rows (đã dùng chỉ mục buổi theo giáo viên, ngày).

create or replace function app.session_type_group(p_type_code text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when p_type_code in ('CHINH', 'CUNG_CO') then 'THUONG'
              when p_type_code in ('HOC_BU', 'BO_TRO') then 'BO_SUNG'
              else 'KHAC' end; -- allow-number: không có số; nhóm loại buổi cho báo cáo giờ dạy GV16
$$;
comment on function app.session_type_group(text) is 'Nhóm loại buổi cho báo cáo giờ dạy GV16: THUONG (chính, củng cố), BO_SUNG (học bù, bổ trợ), KHAC (còn lại).';

create or replace function app.teacher_report_hours_breakdown(p_month date default null, p_class_id uuid default null, p_subject_code text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_first date := date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date;
  v_result jsonb;
begin
  -- Quyền: như các hàm báo cáo giờ dạy khác.
  perform app.assert_teacher_report_access();
  with r as materialized (
    select x.*, app.session_type_group(x.type_code) as grp,
           case when c.class_type_code = 'LR' then 'RIENG' else 'CHUNG' end as kind, c.code as class_code, c.subject_code
      from app.teacher_report_rows(v_first, p_class_id, p_subject_code) x
      join app.class c on c.id = x.class_id
  ), total as (select coalesce(sum(hours), 0) as h from r)
  select jsonb_build_object(
    'month', v_first,
    'total_hours', (select h from total),
    'sessions', (select count(*) from r),
    'by_session_group', (select jsonb_agg(jsonb_build_object('group_code', g.code, 'group_name', g.name,
          'sessions', (select count(*) from r where r.grp = g.code), 'hours', coalesce((select sum(r.hours) from r where r.grp = g.code), 0)) order by g.ord)
        from (values ('THUONG', 'Buổi thường', 1), ('BO_SUNG', 'Buổi bổ sung', 2), ('KHAC', 'Buổi khác', 3)) g (code, name, ord)), -- allow-number: thứ tự hiển thị ba nhóm
    'by_class_kind', (select jsonb_agg(jsonb_build_object('kind_code', k.code, 'kind_name', k.name,
          'sessions', (select count(*) from r where r.kind = k.code), 'hours', coalesce((select sum(r.hours) from r where r.kind = k.code), 0)) order by k.ord)
        from (values ('CHUNG', 'Lớp chung', 1), ('RIENG', 'Lớp riêng', 2)) k (code, name, ord)), -- allow-number: thứ tự hiển thị hai loại lớp
    'by_class', coalesce((select jsonb_agg(jsonb_build_object('class_id', q.class_id, 'class_code', q.class_code, 'subject_code', q.subject_code,
          'kind_code', q.kind, 'sessions', q.n, 'hours', q.h, 'rate', round(100.0 * q.h / nullif((select h from total), 0), 1)) order by q.h desc, q.class_code) -- allow-number: phần trăm, làm tròn 1 chữ số
        from (select r.class_id, r.class_code, r.subject_code, r.kind, count(*) as n, sum(r.hours) as h from r group by r.class_id, r.class_code, r.subject_code, r.kind) q), '[]'::jsonb),
    'by_week', coalesce((select jsonb_agg(jsonb_build_object('week_start', w.week_start, 'hours', w.h) order by w.week_start)
        from (select greatest(date_trunc('week', r.session_date)::date, v_first) as week_start, sum(r.hours) as h from r group by 1) w), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$$;
comment on function app.teacher_report_hours_breakdown(date, uuid, text) is 'GV16: giờ dạy của tôi theo nhóm loại buổi, loại lớp, từng lớp, từng tuần (chỉ đọc; xem mig 876).';
revoke execute on function app.teacher_report_hours_breakdown(date, uuid, text) from public, anon;
grant execute on function app.teacher_report_hours_breakdown(date, uuid, text) to authenticated;
