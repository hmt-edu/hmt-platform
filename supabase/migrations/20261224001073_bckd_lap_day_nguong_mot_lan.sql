-- Mig 1073 (code-d; Chat cấp số 08:45 24/12): Báo cáo KD, phần Lớp. Hàm lấp đầy lớp (app.bckd_e_fill) chậm.
-- Đo trên staging (kiem-staging do-bckd-lop, run 51483787479, lần ấm): app.bckd_e_fill (hôm nay) 114 ms, trong đó đếm học sinh đang
--   học (app.bckd_e_active) chỉ ~20 ms. Hàm được thẻ M16 lấp đầy, M17 lớp cần chú ý và đường theo cơ sở dùng; report_business('T1','LOP')
--   638–731 ms.
-- Nguyên nhân: bckd_e_fill (mig 918) gọi app.get_setting_int hai lần (bc_fill_low_pct, bc_fill_high_pct) và app.bckd_pct hai lần cho
--   TỪNG lớp.
-- Sửa: đọc hai ngưỡng MỘT lần cho mỗi cơ sở (giữ giá trị ghi đè theo cơ sở), tính % lấp đầy một lần mỗi lớp. Luật xếp nhóm giữ y mig 918:
--   sĩ số tối đa chưa đặt (≤ 0) → CHUA_DAT; dưới ngưỡng vắng → VANG; trên ngưỡng đầy → DAY; còn lại VUA. Cùng chữ ký nên giữ quyền.
--   Kết quả y hệt: bước đo do-bckd-fill nạp mig này trong giao dịch hoàn tác và so mã băm trước, sau; pgTAP 1073 so với bản cũ.
-- Chỉ mục: không thêm. Không đọc bảng mới (app.branch theo khoá chính).

select set_config('hmt.migration', 'on', false);

-- Lấp đầy từng lớp đang duyệt (bỏ lớp mẫu, lớp LR) vào một ngày. Ai gọi: app.bckd_e_m16, app.bckd_t1_m17, app.bckd_t1_lop_series và các
-- hàm Lớp khác của báo cáo. Đầu vào: cơ sở (trống = mọi cơ sở), ngày. Kết quả: mỗi lớp một dòng, cột như mig 918.
create or replace function app.bckd_e_fill(p_branches uuid[], p_day date)
returns table (branch_id uuid, class_id uuid, class_code text, grade_code text, students bigint, max_students integer, fill_pct numeric, bucket text)
language sql
stable
security definer
set search_path = ''
as $$
  with act as materialized (select a.class_id, count(distinct a.student_id) as n from app.bckd_e_active(p_branches, array[p_day]) a group by a.class_id),
       -- Ngưỡng vắng, đầy đọc MỘT lần mỗi cơ sở (giá trị có thể ghi đè theo cơ sở), không đọc lại cho từng lớp.
       cfg as materialized (
         select b.id as branch_id, app.get_setting_int('bc_fill_low_pct', b.id) as low, app.get_setting_int('bc_fill_high_pct', b.id) as high
           from app.branch b
          where p_branches is null or b.id = any (p_branches)),
       cl as (
         select c.branch_id, c.id, c.code, c.grade_code, coalesce(a.n, 0) as n, c.max_students,
                app.bckd_pct(coalesce(a.n, 0), c.max_students) as pct, g.low, g.high
           from app.class c
           left join act a on a.class_id = c.id
           left join cfg g on g.branch_id = c.branch_id
          where c.status_code = 'DA_DUYET' and not c.is_demo and c.class_type_code <> 'LR'
            and (p_branches is null or c.branch_id = any (p_branches)))
  select cl.branch_id, cl.id, cl.code, cl.grade_code, cl.n, cl.max_students,
         case when cl.max_students > 0 then cl.pct end,
         -- Luật mig 918: sĩ số tối đa chưa đặt → CHUA_DAT; dưới ngưỡng vắng → VANG; trên ngưỡng đầy → DAY; còn lại VUA.
         case when cl.max_students <= 0 then 'CHUA_DAT'
              when cl.pct < cl.low then 'VANG'
              when cl.pct > cl.high then 'DAY'
              else 'VUA' end
    from cl;
$$;
revoke all on function app.bckd_e_fill(uuid[], date) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
