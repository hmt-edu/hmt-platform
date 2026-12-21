-- Mig 930 (Code E, CAO, Chat chốt 05:24 22/12 sau soi BC-12 dữ liệu thật, HOP-THU/SOI-T2-DU-LIEU-THAT.md):
-- (5) app.report_class_table: bảng lớp CÙNG tập với thẻ «Lớp đang chạy» (Đã duyệt, không phải lớp mẫu, có em đang học hôm nay).
--     Trước: mọi lớp Đã duyệt, nên bảng có nhiều lớp hơn thẻ (staging CS1 82 so 74, CS2 208 so 204). Chép bản mig 924, đổi chỗ ghi «Mig 930».
-- (6) app.bckd_e_flow (thác nước học sinh đang học, M13): sự kiện «vào lớp» do lần nạp tạo (ghi danh nạp tạo trên máy sau ngày đầu kỳ)
--     không tính là «vào» trong kỳ (staging: +10..+21 «học sinh mới» trong khi Kết quả có 0 HS mới). Chép bản mig 918, đổi chỗ ghi «mig 930». HS mới (Kết quả) KHÔNG đổi.
--     Không thêm tham số: p_skip_imported của app.report_business là cờ bỏ CƠ HỘI nạp từ Sheet (mig 917), khác việc này; luật này luôn áp.
-- (4) Lấp đầy > 100%: số thật, giữ nguyên (không đổi gì).
-- Không đổi bảng, quyền (create or replace giữ quyền cũ), không thêm chỉ mục: enrollment(id) là khoá chính; enrollment_class(class_id) đã có chỉ mục.

create or replace function app.report_class_table(p_branch uuid, p_limit integer default 50, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope('T2', p_branch);
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_win_from date := (now() at time zone 'Asia/Ho_Chi_Minh')::date - app.get_setting_int('bc_attend_window_days', p_branch)::integer;
  v_renew_from date := ((now() at time zone 'Asia/Ho_Chi_Minh')::date - make_interval(months => app.get_setting_int('bc_potential_months')::integer))::date;
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100); -- allow-number: phân trang mặc định 50, tối đa 100 (luật Hiệu năng)
begin
  return (
    -- Mig 930: em đang học hôm nay tính MỘT lần (trước đây gọi lại app.bckd_e_active cho từng lớp thiếu số lấp đầy).
    with act as materialized (select a.class_id, a.student_id from app.bckd_e_active(v_branches, array[v_today]) a),
    -- Luật mig 930 (Chat 05:24 22/12): bảng lớp CÙNG tập với thẻ «Lớp đang chạy» (app.bckd_t2_head, M17 mig 923):
    -- Đã duyệt, không phải lớp mẫu, có ít nhất một em đang học hôm nay. Lớp chưa có hay không còn em nào không vào bảng.
    cls as (
      select c.id, c.code, c.grade_code, c.class_type_code, c.max_students as class_max, g.display_name as group_name
        from app.class c
        left join app.class_group g on g.id = c.group_id
       where c.branch_id = any (v_branches) and c.status_code = 'DA_DUYET' and not c.is_demo
         and exists (select from act where act.class_id = c.id)),
    fill as (select * from app.bckd_e_fill(v_branches, v_today)),
    att as (select a.class_id, app.bckd_pct(sum(a.present), sum(a.marked)) as pct, sum(a.marked) as n
              from app.bckd_e_attend(v_branches, v_win_from, v_today) a group by a.class_id),
    hw as (select h.class_id, app.bckd_pct(sum(h.done_count), sum(h.required_count)) as pct
             from report.homework_summary h
            where h.branch_id = any (v_branches) and h.month_start >= date_trunc('month', v_win_from)::date group by h.class_id),
    rn as (select t.class_id, app.bckd_pct(count(*) filter (where t.outcome = 'CHOT'), count(*)) as pct, count(*) as n
             from app.bckd_e_tickets(v_branches) t
            where t.outcome in ('CHOT', 'MAT', 'QUA_HAN') and t.end_date between v_renew_from and v_today group by t.class_id),
    tc as (select s.class_id, string_agg(distinct u.display_name, ', ') as teacher_name
             from app.class_slot s join app.user_account u on u.id = s.teacher_id
            where s.is_active and s.class_id in (select cls.id from cls)
            group by s.class_id),
    r as (
      select c.id, c.code, c.group_name, tc.teacher_name, c.grade_code, c.class_type_code,
             coalesce(f.students, (select count(distinct act.student_id) from act where act.class_id = c.id)) as students,
             coalesce(f.max_students, c.class_max) as max_students, f.fill_pct, f.bucket, att.pct as attend_pct, hw.pct as homework_pct,
             rn.pct as renew_pct, rn.n as renew_n,
             app.bckd_rate_status(att.pct, null::integer, app.get_setting_int('bc_attend_good_pct', p_branch), app.get_setting_int('bc_attend_bad_pct', p_branch), true, p_branch) as attend_status,
             app.bckd_rate_status(rn.pct, rn.n::integer, app.get_setting_int('bc_renew_good_pct', p_branch), app.get_setting_int('bc_renew_bad_pct', p_branch), true, p_branch) as renew_status
        from cls c left join fill f on f.class_id = c.id left join att on att.class_id = c.id
        left join hw on hw.class_id = c.id left join rn on rn.class_id = c.id left join tc on tc.class_id = c.id),
    s as (
      select r.*, (case when r.bucket = 'VANG' then 1 else 0 end + case when r.attend_status = 'XAU' then 1 else 0 end
                   + case when r.renew_status = 'XAU' then 1 else 0 end) as bad_count
        from r)
    select jsonb_build_object(
      'total', (select count(*) from s),
      'rows', coalesce((select jsonb_agg(to_jsonb(p) order by p.bad_count desc, p.attend_pct nulls last, p.code)
                          from (select * from s order by s.bad_count desc, s.attend_pct nulls last, s.code limit v_limit offset greatest(coalesce(p_offset, 0), 0)) p), '[]')));
end;
$$;

create or replace function app.bckd_e_flow(p_branches uuid[], p_from date, p_to date)
returns table (branch_id uuid, student_id uuid, grade_code text, at_start boolean, at_end boolean, in_kind text, out_kind text, tenure_months integer)
language sql
stable
security definer
set search_path = ''
as $$
  with lim as (select p_from as d0, least(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date) as d1),
  act as materialized (select a.* from lim, app.bckd_e_active(p_branches, array[lim.d0, lim.d1]) a),
  -- Luật mig 930 (Chat 05:24, sửa 06:06 22/12 theo Tester 05:34): chỉ bỏ SỰ KIỆN «vào lớp» do LẦN NẠP tạo ra khỏi cột «vào».
  -- Em cuối kỳ chỉ học bằng ghi danh nạp, và mọi ghi danh đó được tạo trên máy SAU ngày đầu kỳ (created_at giờ VN > d0: lúc đầu kỳ
  -- hệ thống chưa có nó) thì tính là đã học từ đầu kỳ, để thác nước vẫn cân (đầu kỳ + vào − rời = cuối kỳ).
  -- Ghi danh nạp đã có trên máy từ trước kỳ thì tính như mọi ghi danh: bảo lưu về, quay lại, dừng trong kỳ sau vẫn đủ.
  -- Em có ghi danh mới thật (không nạp) vẫn tính vào như cũ.
  per0 as (
    select a.branch_id, a.student_id, min(a.grade_code) as grade_code, min(a.first_start) as first_start,
           bool_or(a.d = l.d0) as s, bool_or(a.d = l.d1) as e,
           coalesce(bool_and(en.legacy_ref is not null and (en.created_at at time zone 'Asia/Ho_Chi_Minh')::date > l.d0)
                    filter (where a.d = l.d1), false) as imported_only
      from act a join app.enrollment en on en.id = a.enrollment_id, lim l group by a.branch_id, a.student_id),
  per as (
    select p.branch_id, p.student_id, p.grade_code, p.first_start, p.s or (p.e and p.imported_only) as s, p.e
      from per0 p),
  ex as materialized (select * from app.bckd_e_exits(p_branches)),
  -- Ghi danh của em ở cơ sở (để tra bảo lưu, dừng, hết giờ).
  enr as (
    select distinct p.branch_id, p.student_id, e.id as enrollment_id
      from per p join app.enrollment e on e.student_id = p.student_id
      join app.enrollment_class ec on ec.enrollment_id = e.id
      join app.class c on c.id = ec.class_id and c.branch_id = p.branch_id)
  select p.branch_id, p.student_id, p.grade_code, p.s, p.e,
         case when p.s or not p.e then null
              when exists (select from app.class_transfer x where x.student_id = p.student_id and x.to_branch_id = p.branch_id
                             and x.kind_code = 'CHUYEN_CO_SO' and x.status_code = 'DA_CHUYEN' and x.start_date between l.d0 and l.d1) then 'CHUYEN_DEN'
              when p.first_start >= l.d0 then 'MOI'
              when exists (select from enr n join app.enrollment_hold h on h.enrollment_id = n.enrollment_id
                            where n.branch_id = p.branch_id and n.student_id = p.student_id
                              and h.end_date between l.d0 and l.d1) then 'BAO_LUU_VE'
              else 'QUAY_LAI' end,
         case when not p.s or p.e then null
              when exists (select from app.class_transfer x where x.student_id = p.student_id and x.from_branch_id = p.branch_id
                             and x.kind_code = 'CHUYEN_CO_SO' and x.status_code = 'DA_CHUYEN' and x.start_date between l.d0 and l.d1) then 'CHUYEN_DI'
              when exists (select from enr n join app.enrollment_hold h on h.enrollment_id = n.enrollment_id
                            where n.branch_id = p.branch_id and n.student_id = p.student_id
                              and h.status_code in ('DANG_BAO_LUU', 'KET_THUC') and h.start_date between l.d0 and l.d1) then 'BAO_LUU'
              when exists (select from enr n join app.enrollment_stop st on st.enrollment_id = n.enrollment_id
                            where n.branch_id = p.branch_id and n.student_id = p.student_id and st.status_code = 'DA_DUYET') then 'DUNG'
              when exists (select from enr n join ex on ex.enrollment_id = n.enrollment_id
                            where n.branch_id = p.branch_id and n.student_id = p.student_id and ex.exit_date between l.d0 and l.d1) then 'HET_GIO'
              else 'KHAC' end,
         -- Số tháng đã học: từ ngày bắt đầu học đầu tiên ở cơ sở đến cuối kỳ.
         (extract(year from age(l.d1, p.first_start)) * 12 + extract(month from age(l.d1, p.first_start)))::integer -- allow-number: 12 tháng một năm
    from per p, lim l;
$$;
