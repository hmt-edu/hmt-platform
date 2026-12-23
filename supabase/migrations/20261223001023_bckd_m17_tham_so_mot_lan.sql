-- Migration 1023 (Chat cấp số và OK 11:01 23/12; CAO vì đổi hàm báo cáo): Tổng quan Báo cáo KD phần Lớp chậm (khoảng 1,1 giây lúc staging vắng).
-- Đo từng hàm con (do-bckd-lop, lượt 51241537685, 10:52 23/12): app.bckd_t1_m17 «Số lớp cần chú ý» chiếm khoảng 660 ms; các hàm nặng
-- nó gọi (bckd_e_fill, bckd_e_active, bckd_e_attend) chỉ khoảng 130 ms. Phần còn lại: app.get_setting_int gọi theo TỪNG lớp (4 lần, cộng
-- 2 lần bc_min_sample trong app.bckd_rate_status) và theo TỪNG phiếu (bc_potential_months).
-- Sửa: app.bckd_t1_m17 chép bản mig 970 (bản đang chạy: không migration nào sau 970 vá hàm này, kể cả vá động qua pg_get_functiondef),
-- thêm CTE st đọc 7 tham số một lần mỗi cơ sở; trạng thái XẤU tính thẳng từ ngưỡng đã đọc, cùng luật app.bckd_rate_status.
-- Kết quả JSON không đổi (pgTAP 1023 so bản 970 với bản mới trên nhiều bộ tham số ghi đè theo cơ sở).
-- Ai gọi: app.bckd_t1_enrich (Tầng 1); không cấp cho người dùng (create or replace giữ quyền, revoke lại cho chắc).
-- Chỉ mục: không thêm, không đổi truy vấn đọc bảng. Không SQL động.

select set_config('hmt.migration', 'on', false);

create or replace function app.bckd_t1_m17(p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with td as (select (now() at time zone 'Asia/Ho_Chi_Minh')::date as d),
       -- Lớp đang chạy (cùng luật QUY_MO_LOP, mig 918): Đã duyệt, có ít nhất một em đang học ngày chốt, không phải lớp mẫu.
       -- Mig 970: lớp kèm riêng (loại LR) đánh dấu như QUY_MO_LOP (app.bckd_e_scale_dims, mig 960) để tách mẫu số.
       cls as (select distinct c.id, c.branch_id, coalesce(c.group_id, c.id) as unit_id, c.class_type_code = 'LR' as is_private
                 from td cross join lateral app.bckd_e_active(p_branches, array[td.d]) a
                 join app.class c on c.id = a.class_id
                where c.status_code = 'DA_DUYET' and not c.is_demo),
       -- Mig 1023 (đo 23/12: M17 chiếm khoảng 660/1.120 ms của Tổng quan phần Lớp): đọc 7 tham số MỘT lần mỗi cơ sở, không theo từng lớp,
       -- từng phiếu. Cùng tham số, cùng cơ sở như bản 970 (ngưỡng theo cơ sở của lớp, cửa sổ theo cơ sở của lớp hoặc phiếu).
       -- Tập cơ sở = cơ sở đang xem HỢP cơ sở của lớp đang chạy, để phép nối không làm rơi lớp nào.
       st as (select b.id as branch_id,
                     app.get_setting_int('bc_attend_window_days', b.id) as attend_days,
                     app.get_setting_int('bc_potential_months', b.id) as potential_months,
                     app.get_setting_int('bc_attend_good_pct', b.id) as attend_good,
                     app.get_setting_int('bc_attend_bad_pct', b.id) as attend_bad,
                     app.get_setting_int('bc_renew_good_pct', b.id) as renew_good,
                     app.get_setting_int('bc_renew_bad_pct', b.id) as renew_bad,
                     app.get_setting_int('bc_min_sample', b.id) as min_sample
                from (select x.id from unnest(p_branches) as x(id) union select cls.branch_id from cls) b),
       fill as (select f.class_id, f.bucket from td cross join lateral app.bckd_e_fill(p_branches, td.d) f),
       -- Cửa sổ chuyên cần theo từng cơ sở: một lần gọi mỗi cơ sở (không theo lớp).
       att as (select a.class_id, app.bckd_pct(sum(a.present), sum(a.marked)) as pct
                 from td cross join unnest(p_branches) as b(id)
                 join st on st.branch_id = b.id
                 cross join lateral app.bckd_e_attend(array[b.id], td.d - st.attend_days::integer, td.d) a
                group by a.class_id),
       rn as (select t.class_id, app.bckd_pct(count(*) filter (where t.outcome = 'CHOT'), count(*)) as pct, count(*) as n
                from td cross join lateral app.bckd_e_ticket_classes(p_branches) t
                join st on st.branch_id = t.branch_id
               where t.outcome in ('CHOT', 'MAT', 'QUA_HAN')
                 and t.end_date between (td.d - make_interval(months => st.potential_months::integer))::date and td.d
               group by t.class_id),
       rc as (select c.branch_id, c.unit_id, c.is_private,
                    coalesce(f.bucket = 'VANG', false) as fill_bad,
                    -- Mig 1023: trạng thái XẤU như app.bckd_rate_status (cao là tốt), dùng ngưỡng đã đọc ở st.
                    -- Chuyên cần không xét cỡ mẫu (bản 970 truyền n rỗng).
                    coalesce(case when att.pct is null or st.attend_good is null or st.attend_bad is null then null
                                  when att.pct >= st.attend_good then 'TOT'
                                  when att.pct >= st.attend_bad then 'CHU_Y'
                                  else 'XAU' end = 'XAU', false) as attend_bad,
                    -- Tái tục: mẫu nhỏ hơn bc_min_sample thì không xếp hạng (luật của bckd_rate_status).
                    coalesce(case when rn.pct is null or st.renew_good is null or st.renew_bad is null then null
                                  when rn.n is not null and rn.n < st.min_sample then null
                                  when rn.pct >= st.renew_good then 'TOT'
                                  when rn.pct >= st.renew_bad then 'CHU_Y'
                                  else 'XAU' end = 'XAU', false) as renew_bad
               from cls c
               join st on st.branch_id = c.branch_id
               left join fill f on f.class_id = c.id
               left join att on att.class_id = c.id
               left join rn on rn.class_id = c.id),
       -- Mig 960 (Q-130): một nhóm lớp (Đại + Hình) là MỘT lớp cần chú ý nếu lớp nào trong nhóm có vấn đề; lớp không có nhóm như cũ.
       -- Mig 970: đơn vị lớp là kèm riêng khi mọi lớp trong đơn vị là kèm riêng (bool_and, như QUY_MO_LOP).
       r as (select rc.branch_id, bool_and(rc.is_private) as is_private,
                    bool_or(rc.fill_bad) as fill_bad, bool_or(rc.attend_bad) as attend_bad, bool_or(rc.renew_bad) as renew_bad
               from rc group by rc.branch_id, rc.unit_id),
       g as (select b.id as branch_id, count(r.branch_id) as total,
                    count(r.branch_id) filter (where r.fill_bad or r.attend_bad or r.renew_bad) as bad,
                    count(r.branch_id) filter (where r.fill_bad) as fill_bad, count(r.branch_id) filter (where r.attend_bad) as attend_bad,
                    count(r.branch_id) filter (where r.renew_bad) as renew_bad,
                    -- Mig 970 (Soi UX báo cáo Lô 2 dòng 3): tách lớp nhóm và kèm riêng, cùng mẫu số với thẻ «Lớp đang chạy».
                    count(r.branch_id) filter (where not r.is_private) as group_total,
                    count(r.branch_id) filter (where not r.is_private and (r.fill_bad or r.attend_bad or r.renew_bad)) as group_bad,
                    count(r.branch_id) filter (where r.is_private) as private_total,
                    count(r.branch_id) filter (where r.is_private and (r.fill_bad or r.attend_bad or r.renew_bad)) as private_bad
               from unnest(p_branches) with ordinality as b(id, ord)
               left join r on r.branch_id = b.id
              group by b.id, b.ord)
  select app.bckd_e_pack('T1', (select coalesce(sum(g.bad), 0) from g), null, (select coalesce(sum(g.total), 0) from g)::bigint, null,
           (select jsonb_agg(jsonb_build_object('branch_id', g.branch_id, 'value', g.bad, 'total', g.total, 'fill_bad', g.fill_bad,
                                                'attend_bad', g.attend_bad, 'renew_bad', g.renew_bad,
                                                'group_total', g.group_total, 'group_bad', g.group_bad,
                                                'private_total', g.private_total, 'private_bad', g.private_bad)
                             order by array_position(p_branches, g.branch_id)) from g),
           null, null, null);
$$;
revoke execute on function app.bckd_t1_m17(uuid[]) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
