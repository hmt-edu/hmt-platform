-- Migration 970 (Chat cấp số 19:10 22/12; Soi UX báo cáo Lô 2 dòng 3; CAO vì đổi hàm báo cáo): «Số lớp cần chú ý» (M17) ghi tách
-- lớp nhóm và kèm riêng, cùng mẫu số với thẻ «Lớp đang chạy» (QUY_MO_LOP: group_classes, private_classes, mig 936, 960).
-- Lỗi: Tổng quan ghi «CS5 có 5/38 lớp chạm ngưỡng xấu» trong khi thẻ Quy mô lớp ghi 12 lớp đang chạy: M17 gộp cả lớp kèm riêng vào
-- mẫu số, còn Quy mô lớp chỉ ghi lớp nhóm (kèm riêng ở dòng riêng).
-- Sửa: app.bckd_t1_m17 chép bản mig 963, đánh dấu lớp kèm riêng (loại LR) như app.bckd_e_scale_dims (mig 960); by_branch thêm
-- group_total, group_bad, private_total, private_bad. value, total, fill_bad, attend_bad, renew_bad giữ nghĩa cũ (cả hai loại).
-- Giữ luật: nhóm Đại + Hình là MỘT lớp (mig 960, đơn vị lớp = nhóm), kết quả tái tục từng lớp (app.bckd_e_ticket_classes, mig 963),
-- tập lớp đang chạy hôm nay (mig 923).
-- Ai gọi: app.bckd_t1_enrich (Tầng 1); không cấp cho người dùng (create or replace giữ quyền). Chỉ mục: không thêm, không đổi truy vấn đọc.
-- Cần gộp sau mig 960 và 963.

select set_config('hmt.migration', 'on', false);

-- bckd_t1_m17: bản 20261222000963_tai_tuc_toan_theo_em.sql; chỉ thêm các dòng ghi «Mig 970».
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
       fill as (select f.class_id, f.bucket from td cross join lateral app.bckd_e_fill(p_branches, td.d) f),
       -- Cửa sổ chuyên cần theo từng cơ sở: một lần gọi mỗi cơ sở (không theo lớp).
       att as (select a.class_id, app.bckd_pct(sum(a.present), sum(a.marked)) as pct
                 from td cross join unnest(p_branches) as b(id)
                 cross join lateral app.bckd_e_attend(array[b.id], td.d - app.get_setting_int('bc_attend_window_days', b.id)::integer, td.d) a
                group by a.class_id),
       rn as (select t.class_id, app.bckd_pct(count(*) filter (where t.outcome = 'CHOT'), count(*)) as pct, count(*) as n
                from td cross join lateral app.bckd_e_ticket_classes(p_branches) t
               where t.outcome in ('CHOT', 'MAT', 'QUA_HAN')
                 and t.end_date between (td.d - make_interval(months => app.get_setting_int('bc_potential_months', t.branch_id)::integer))::date and td.d
               group by t.class_id),
       rc as (select c.branch_id, c.unit_id, c.is_private,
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
