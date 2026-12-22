-- Migration 960 (Q-130, anh OK qua Chat 16:08 22/12): lớp Toán tách hai lớp Đại + Hình cùng nhóm lớp (app.class_group) thì báo cáo
-- kinh doanh đếm SỐ LỚP theo nhóm (10A1 = 1 lớp, như Sheet), đếm HỌC SINH không trùng trong nhóm, LẤP ĐẦY vẫn tính trên từng lớp
-- Đại, Hình. Lớp không có nhóm giữ nguyên cách đếm.
--   (1) app.bckd_e_scale_dims (bản 20261221000918_bckd_tai_tuc_quy_mo_lop.sql): «Lớp đang chạy», quy mô lớp theo chiều (cơ sở, khối, môn, loại lớp, trình độ, hình
--       thức), sĩ số trung bình. Lấp đầy giữ từng lớp. Chiều môn gộp Đại số + Hình học thành Toán.
--   (2) app.bckd_t2_head (bản 20261222000924_bckd_t2_bo_sung_ban_mau.sql): thẻ «Lớp đang chạy» T2.
--   (3) app.bckd_t1_m17 (bản 20261222000923_bckd_t1_m17_lop_dang_chay.sql): M17 lớp cần chú ý: tổng lớp và lớp có vấn đề theo nhóm (nhóm có vấn đề nếu một lớp có).
--   (4) app.bckd_e_m16 (bản 20261221000918_bckd_tai_tuc_quy_mo_lop.sql): số lớp n và ô VANG/VUA/DAY/CHUA_DAT theo nhóm (ô xấu nhất của nhóm); phần trăm và danh sách
--       từng lớp giữ theo lớp.
--   (5) app.report_class_table (bản 20261222000936_bckd_online_lop_nhom.sql): total đếm theo nhóm, thêm row_total (số dòng); bảng vẫn mỗi lớp một dòng.
-- Không đổi: M13 (học sinh đang học, đã đếm em khác nhau), M14 (sự kiện rời), M15 (chuyên cần theo buổi).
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
           jsonb_build_object('branch', c.branch_id::text, 'grade', c.grade_code, 'subject',
                              -- Mig 960 (Chat 16:55 22/12): chiều MÔN gộp Đại số + Hình học thành Toán như Sheet (cùng luật gói Toán học lớp
                              -- Đại, Hình ở mig 101); nhóm 10A1 nên là một lớp Toán.
                              case when c.subject_code in ('DAI', 'HINH') then 'TOAN' else c.subject_code end, 'ctype', c.class_type_code,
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

-- (4)
create or replace function app.bckd_e_m16(p_tier text, p_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_day date := least(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  v_val numeric; v_n bigint; v_buckets jsonb; v_by_branch jsonb; v_dim jsonb; v_sys numeric;
begin
  with f as materialized (select * from app.bckd_e_fill(p_branches, v_day)),
  -- Mig 960 (Q-130, Tester 16:23): số lớp n và các ô VANG/VUA/DAY/CHUA_DAT đếm theo nhóm lớp (Đại + Hình là một lớp).
  -- Ô của một nhóm là ô xấu nhất của các lớp trong nhóm: VANG, rồi DAY, rồi VUA, còn lại CHUA_DAT. Lớp không có nhóm như cũ.
  -- Phần trăm lấp đầy và danh sách từng lớp (dim class) vẫn tính trên từng lớp Đại, Hình như Sheet.
  u as materialized (
    select f.branch_id, coalesce(c.group_id, f.class_id) as unit_id, bool_or(f.max_students > 0) as has_max,
           case when bool_or(f.bucket = 'VANG') then 'VANG' when bool_or(f.bucket = 'DAY') then 'DAY'
                when bool_or(f.bucket = 'VUA') then 'VUA' else 'CHUA_DAT' end as bucket
      from f join app.class c on c.id = f.class_id
     group by 1, 2) -- allow-number: vị trí cột trong group by
  select app.bckd_pct(sum(f.students) filter (where f.max_students > 0), sum(f.max_students) filter (where f.max_students > 0)),
         (select count(*) filter (where u.has_max) from u),
         (select jsonb_object_agg(x.bucket, x.n) from (select u2.bucket, count(*) as n from u u2 group by 1) x),
         (select jsonb_agg(y.j) from (select jsonb_build_object('branch_id', b,
                   'value', app.bckd_pct(sum(f2.students) filter (where f2.max_students > 0), sum(f2.max_students) filter (where f2.max_students > 0)),
                   'VANG', (select count(*) from u where u.branch_id = b and u.bucket = 'VANG'),
                   'VUA', (select count(*) from u where u.branch_id = b and u.bucket = 'VUA'),
                   'DAY', (select count(*) from u where u.branch_id = b and u.bucket = 'DAY'),
                   'CHUA_DAT', (select count(*) from u where u.branch_id = b and u.bucket = 'CHUA_DAT')) as j
            from unnest(p_branches) b left join f f2 on f2.branch_id = b group by b) y),
         jsonb_build_object('class', (select coalesce(jsonb_agg(jsonb_build_object('key', f2.class_code, 'class_id', f2.class_id, 'value', f2.fill_pct,
                                                 'students', f2.students, 'max', f2.max_students, 'bucket', f2.bucket) order by f2.fill_pct nulls last), '[]') from f f2))
    into v_val, v_n, v_buckets, v_by_branch, v_dim
    from f;
  if p_tier = 'T2' then
    select app.bckd_pct(sum(f.students) filter (where f.max_students > 0), sum(f.max_students) filter (where f.max_students > 0))
      into v_sys from app.bckd_e_fill(null, v_day) f;
  end if;
  return app.bckd_e_pack(p_tier, v_val, null, v_n, null, v_by_branch, v_sys, case when p_tier = 'T2' then v_dim end, null,
           jsonb_build_object('as_of', v_day, 'buckets', coalesce(v_buckets, '{}')));
end;
$$;

-- (5)
create or replace function app.report_class_table(p_branch uuid, p_limit integer default 50, p_offset integer default 0,
                                                   p_class_kind text default null)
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
  -- Mig 936 (Q-118): lọc Lớp nhóm (NHOM) / Kèm riêng (RIENG); trống là mọi lớp.
  if p_class_kind is not null and p_class_kind not in ('NHOM', 'RIENG') then
    perform app.raise_error('HMT_BAO_CAO_LOAI_LOP_SAI', 'Loại lớp không hợp lệ: chọn Lớp nhóm hoặc Kèm riêng.');
  end if;
  return (
    -- Mig 930: em đang học hôm nay tính MỘT lần (trước đây gọi lại app.bckd_e_active cho từng lớp thiếu số lấp đầy).
    with act as materialized (select a.class_id, a.student_id from app.bckd_e_active(v_branches, array[v_today]) a),
    -- Luật mig 930 (Chat 05:24 22/12): bảng lớp CÙNG tập với thẻ «Lớp đang chạy» (app.bckd_t2_head, M17 mig 923):
    -- Đã duyệt, không phải lớp mẫu, có ít nhất một em đang học hôm nay. Lớp chưa có hay không còn em nào không vào bảng.
    cls as (
      select c.id, c.code, c.grade_code, c.class_type_code, c.max_students as class_max, g.display_name as group_name,
             coalesce(c.group_id, c.id) as unit_id
        from app.class c
        left join app.class_group g on g.id = c.group_id
       where c.branch_id = any (v_branches) and c.status_code = 'DA_DUYET' and not c.is_demo
         and exists (select from act where act.class_id = c.id)
         -- Mig 936 (Q-118): kèm riêng là loại lớp LR (cùng luật QUY_MO_LOP, mig 918).
         and (p_class_kind is null or (c.class_type_code = 'LR') = (p_class_kind = 'RIENG'))),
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
      -- Mig 960 (Q-130, Tester 16:23): total đếm lớp theo nhóm (Đại + Hình là một lớp); bảng vẫn mỗi lớp một dòng (8A1-Đ, 8A1-H),
      -- row_total là số dòng để giao diện phân trang.
      'total', (select count(distinct cls.unit_id) from cls),
      'row_total', (select count(*) from s),
      'rows', coalesce((select jsonb_agg(to_jsonb(p) order by p.bad_count desc, p.attend_pct nulls last, p.code)
                          from (select * from s order by s.bad_count desc, s.attend_pct nulls last, s.code limit v_limit offset greatest(coalesce(p_offset, 0), 0)) p), '[]')));
end;
$$;

select set_config('hmt.migration', '', false);
