-- Migration 960 (Q-130, anh OK qua Chat 16:08 22/12): lớp Toán tách hai lớp Đại + Hình cùng nhóm lớp (app.class_group) thì báo cáo
-- kinh doanh đếm SỐ LỚP theo nhóm (10A1 = 1 lớp, như Sheet), đếm HỌC SINH không trùng trong nhóm, LẤP ĐẦY vẫn tính trên từng lớp
-- Đại, Hình. Lớp không có nhóm giữ nguyên cách đếm.
--   (1) app.bckd_e_scale_dims (bản 20261221000918_bckd_tai_tuc_quy_mo_lop.sql): «Lớp đang chạy», quy mô lớp theo chiều (cơ sở, khối, môn, loại lớp, trình độ, hình
--       thức), sĩ số trung bình. Lấp đầy giữ từng lớp.
--   (2) app.bckd_t2_head (bản 20261222000924_bckd_t2_bo_sung_ban_mau.sql): thẻ «Lớp đang chạy» T2.
--   (3) app.bckd_t1_m17 (bản 20261222000923_bckd_t1_m17_lop_dang_chay.sql): M17 lớp cần chú ý: tổng lớp và lớp có vấn đề theo nhóm (nhóm có vấn đề nếu một lớp có).
-- Không đổi: M13 (học sinh đang học, đã đếm em khác nhau), M14 (sự kiện rời), M15 (chuyên cần theo buổi), M16 và bảng lớp
-- (từng dòng lớp Đại, Hình như Sheet; bảng lớp đã có cột tên nhóm).
-- Bản trước tìm bằng grep không phân biệt hoa thường; chỉ đổi chỗ ghi «Mig 960». Quyền giữ nguyên (create or replace).
-- Chỉ mục: không thêm; class(group_id) đã có class_group_idx.

select set_config('hmt.migration', 'on', false);

-- (1)
create or replace function app.bckd_e_scale_dims(p_branches uuid[], p_day date)
returns table (dim text, key text, classes bigint, students bigint, group_classes bigint, group_students bigint,
               avg_size numeric, fill_pct numeric, fill_num bigint, fill_den bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with seat as materialized (
    -- Mig 960 (Q-130): «đơn vị lớp» = nhóm lớp nếu có (Toán tách Đại + Hình là MỘT lớp), không thì chính lớp đó.
    select a.class_id, coalesce(c.group_id, c.id) as unit_id, e.student_id, c.class_type_code = 'LR' as is_private, c.max_students,
           jsonb_build_object('branch', c.branch_id::text, 'grade', c.grade_code, 'subject', c.subject_code, 'ctype', c.class_type_code,
                              'level', coalesce(c.level_code, ''), 'mode', coalesce(e.delivery_mode_code, '')) as dims
      from (select distinct x.class_id, x.enrollment_id from app.bckd_e_active(p_branches, array[p_day]) x) a
      join app.class c on c.id = a.class_id and c.status_code = 'DA_DUYET'
      join app.enrollment e on e.id = a.enrollment_id),
  sd as materialized (
    select d.dim, coalesce(s.dims ->> d.dim, '') as key, s.*
      from seat s cross join unnest(array['branch', 'grade', 'subject', 'ctype', 'level', 'mode']) as d (dim)),
  -- Lấp đầy (mig 960, Q-130): vẫn tính trên TỪNG lớp Đại, Hình như Sheet (chỗ đang học / sĩ số tối đa của từng lớp).
  per_class as (
    select sd.dim, sd.key, sd.class_id, sd.is_private, sd.max_students, count(*) as n
      from sd group by 1, 2, 3, 4, 5), -- allow-number: vị trí cột trong group by
  -- Số lớp, số học sinh (mig 960, Q-130): đếm theo đơn vị lớp; một em học cả Đại và Hình của một nhóm chỉ tính một lần.
  -- Lớp không có nhóm: đơn vị là chính lớp, nên vẫn đếm như cũ (mỗi chỗ ngồi của lớp đó).
  per_unit as (
    select sd.dim, sd.key, sd.unit_id, bool_and(sd.is_private) as is_private,
           count(distinct sd.student_id) filter (where sd.unit_id <> sd.class_id) + count(*) filter (where sd.unit_id = sd.class_id) as n
      from sd group by 1, 2, 3), -- allow-number: vị trí cột trong group by
  fill as (
    select p.dim, p.key,
           coalesce(sum(p.n) filter (where not p.is_private and p.max_students > 0), 0) as num,
           coalesce(sum(p.max_students) filter (where not p.is_private and p.max_students > 0), 0) as den
      from per_class p group by p.dim, p.key)
  select u.dim, u.key, count(*), sum(u.n), count(*) filter (where not u.is_private), coalesce(sum(u.n) filter (where not u.is_private), 0),
         case when u.dim <> 'mode' and count(*) filter (where not u.is_private) > 0
              then round(sum(u.n) filter (where not u.is_private) / count(*) filter (where not u.is_private)::numeric, 1) end, -- allow-number: một chữ số lẻ
         case when u.dim <> 'mode' then app.bckd_pct(max(f.num), max(f.den)) end,
         max(f.num), max(f.den)
    from per_unit u
    join fill f on f.dim = u.dim and f.key = u.key
   group by u.dim, u.key;
$$;

-- (2)
create or replace function app.bckd_t2_head(p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'students', (select count(distinct a.student_id)
                   from app.bckd_e_active(p_branches, array[(now() at time zone 'Asia/Ho_Chi_Minh')::date]) a),
    -- Lớp đang chạy: cùng luật «Lớp đang chạy» của QUY_MO_LOP (mig 918) và M17 (mig 923): Đã duyệt, có ít nhất một em đang học hôm nay,
    -- không phải lớp mẫu (Ra soát #1575: không đếm lớp chưa có học sinh).
    -- Mig 960 (Q-130): đếm theo nhóm lớp (Toán tách Đại + Hình là một lớp); lớp không có nhóm đếm như cũ.
    'classes', (select count(distinct coalesce(c.group_id, c.id))
                  from app.bckd_e_active(p_branches, array[(now() at time zone 'Asia/Ho_Chi_Minh')::date]) a
                  join app.class c on c.id = a.class_id
                 where c.status_code = 'DA_DUYET' and not c.is_demo),
    'staff', (select count(*) from app.user_account u
               where not u.is_locked
                 and exists (select from app.user_role r where r.user_id = u.id and r.role_code = 'SALES' and r.is_active)
                 and (u.branch_id = any (p_branches)
                      or exists (select from app.branch_member bm where bm.user_id = u.id and bm.is_active and bm.branch_id = any (p_branches)))));
$$;

-- (3)
create or replace function app.bckd_t1_m17(p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with td as (select (now() at time zone 'Asia/Ho_Chi_Minh')::date as d),
       -- Lớp đang chạy (cùng luật QUY_MO_LOP, mig 918): Đã duyệt, có ít nhất một em đang học ngày chốt, không phải lớp mẫu.
       cls as (select distinct c.id, c.branch_id, coalesce(c.group_id, c.id) as unit_id
                 from td cross join lateral app.bckd_e_active(p_branches, array[td.d]) a
                 join app.class c on c.id = a.class_id
                where c.status_code = 'DA_DUYET' and not c.is_demo),
       fill as (select f.class_id, f.bucket from td cross join lateral app.bckd_e_fill(p_branches, td.d) f),
       -- Cửa sổ chuyên cần theo từng cơ sở: một lần gọi mỗi cơ sở (không theo lớp).
       att as (select a.class_id, app.bckd_pct(sum(a.present), sum(a.marked)) as pct
                 from td cross join unnest(p_branches) as b(id)
                 cross join lateral app.bckd_e_attend(array[b.id], td.d - app.get_setting_int('bc_attend_window_days', b.id)::integer, td.d) a
                group by a.class_id),
       rn as (select t.class_id, app.bckd_pct(count(*) filter (where t.outcome = 'CHOT'), count(*)) as pct, count(*) as n
                from td cross join lateral app.bckd_e_tickets(p_branches) t
               where t.outcome in ('CHOT', 'MAT', 'QUA_HAN')
                 and t.end_date between (td.d - make_interval(months => app.get_setting_int('bc_potential_months', t.branch_id)::integer))::date and td.d
               group by t.class_id),
       rc as (select c.branch_id, c.unit_id,
                    coalesce(f.bucket = 'VANG', false) as fill_bad,
                    coalesce(app.bckd_rate_status(att.pct, null::integer, app.get_setting_int('bc_attend_good_pct', c.branch_id),
                                                  app.get_setting_int('bc_attend_bad_pct', c.branch_id), true, c.branch_id) = 'XAU', false) as attend_bad,
                    coalesce(app.bckd_rate_status(rn.pct, rn.n::integer, app.get_setting_int('bc_renew_good_pct', c.branch_id),
                                                  app.get_setting_int('bc_renew_bad_pct', c.branch_id), true, c.branch_id) = 'XAU', false) as renew_bad
               from cls c
               left join fill f on f.class_id = c.id
               left join att on att.class_id = c.id
               left join rn on rn.class_id = c.id),
       -- Mig 960 (Q-130): một nhóm lớp (Đại + Hình) là MỘT lớp cần chú ý nếu lớp nào trong nhóm có vấn đề; lớp không có nhóm như cũ.
       r as (select rc.branch_id, bool_or(rc.fill_bad) as fill_bad, bool_or(rc.attend_bad) as attend_bad, bool_or(rc.renew_bad) as renew_bad
               from rc group by rc.branch_id, rc.unit_id),
       g as (select b.id as branch_id, count(r.branch_id) as total,
                    count(r.branch_id) filter (where r.fill_bad or r.attend_bad or r.renew_bad) as bad,
                    count(r.branch_id) filter (where r.fill_bad) as fill_bad, count(r.branch_id) filter (where r.attend_bad) as attend_bad,
                    count(r.branch_id) filter (where r.renew_bad) as renew_bad
               from unnest(p_branches) with ordinality as b(id, ord)
               left join r on r.branch_id = b.id
              group by b.id, b.ord)
  select app.bckd_e_pack('T1', (select coalesce(sum(g.bad), 0) from g), null, (select coalesce(sum(g.total), 0) from g)::bigint, null,
           (select jsonb_agg(jsonb_build_object('branch_id', g.branch_id, 'value', g.bad, 'total', g.total, 'fill_bad', g.fill_bad,
                                                'attend_bad', g.attend_bad, 'renew_bad', g.renew_bad)
                             order by array_position(p_branches, g.branch_id)) from g),
           null, null, null);
$$;

select set_config('hmt.migration', '', false);
