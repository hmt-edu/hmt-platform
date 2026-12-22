-- Chạy bởi .github/workflows/kiem-staging.yml (bước «Đối soát 16.6»). Mọi câu trong một giao dịch kết thúc bằng ROLLBACK: bảng tạm k, cs không để lại gì.
-- Giới hạn mỗi câu 60 giây để không giữ khoá staging lâu.
begin;
set local statement_timeout = '60s';
-- 16.6 ĐỐI SOÁT CHỈ SỐ BÁO CÁO KD · cột «Giá trị staging (SQL)» · Tester soạn 22/12, CHỈ ĐỌC.
-- Viết ĐỘC LẬP từ bảng gốc, KHÔNG gọi app.report_business / app.bckd_*. Luật lấy theo cột Công thức của DOI-SOAT-CHI-SO-BC.csv.
-- Chỉ in mã cơ sở, kỳ và SỐ ĐẾM / TỔNG (log Actions repo công khai): không tên, không SĐT, không mã học sinh.
-- Kỳ: K11 = 01/11–30/11/2026 · KNAM = 01/01–21/12/2026. Ngày chụp (chỉ số tại một ngày) = ngày cuối kỳ.
-- Cơ sở: CS1, CS2, CS4, CS5 và TONG (bỏ CS3, CS9).
-- Chưa làm (luật dài, cần thêm thời gian): M13/M16 phần «trừ ghi danh hết giờ quá bc_hours_out_idle_days» (sổ giờ), M09–M12 (phiếu tái tục),
--   M14, M15, M16f, M05f cohort, T2-01..T2-15. Mục 4 in thêm số ghi danh bị loại vì bảo lưu để Ra soát thấy khoảng chênh.
\pset pager off
\pset footer off

create temp table k (ky text, d0 date, d1 date);
insert into k values ('K11', date '2026-11-01', date '2026-11-30'), ('KNAM', date '2026-01-01', date '2026-12-21');
create temp table cs as select id, code from app.branch where code in ('CS1', 'CS2', 'CS4', 'CS5');

-- ===================================================================== 1. Doanh số, HS mới (M01, M01a, M01b, M02, M03, M04)
-- Đơn Đã duyệt (hoặc Huỷ sau duyệt) có ngày duyệt (giờ VN) trong kỳ: +; đơn Huỷ có ngày huỷ trong kỳ: −. Bỏ is_opening, is_demo.
-- Loại: Tái tục = có renewal_ticket_id; Tái tục ngoài = học sinh của dòng ENROL đã có ghi danh khác tạo trước ngày duyệt; còn lại Mới.
\echo === 1. Doanh số (đồng), HS mới (dòng ENROL), chiết khấu
with ev as (
  select k.ky, o.id, o.branch_id, 1 as sg from k join app.sales_order o
      on (o.approved_at at time zone 'Asia/Ho_Chi_Minh')::date between k.d0 and k.d1
   where o.status_code in ('DA_DUYET', 'HUY') and not o.is_opening and not o.is_demo
  union all
  select k.ky, o.id, o.branch_id, -1 from k join app.sales_order o
      on (o.cancelled_at at time zone 'Asia/Ho_Chi_Minh')::date between k.d0 and k.d1
   where o.status_code = 'HUY' and o.approved_at is not null and not o.is_opening and not o.is_demo),
kind as (
  select ev.*, o.total_amount,
         case when o.renewal_ticket_id is not null then 'TT'
              when exists (select 1 from app.sales_order_line l join app.enrollment e2 on e2.student_id = l.student_id
                            where l.order_id = o.id and l.line_kind = 'ENROL' and e2.order_id is distinct from o.id
                              and e2.created_at < o.approved_at
                              and not exists (select 1 from app.sales_order x where x.id = e2.order_id and (x.status_code = 'HUY' or x.is_demo)))
                   then 'TTN' else 'MOI' end as loai,
         (select count(*) from app.sales_order_line l where l.order_id = o.id and l.line_kind = 'ENROL' and (l.is_live or o.status_code = 'HUY')) as n_enrol,
         (select coalesce(sum(l.gross_amount) filter (where l.gross_amount > 0), 0) from app.sales_order_line l where l.order_id = o.id and l.line_kind = 'ENROL') as gross,
         (select coalesce(sum(l.discount_amount) filter (where l.gross_amount > 0), 0) from app.sales_order_line l where l.order_id = o.id and l.line_kind = 'ENROL') as disc
    from ev join app.sales_order o on o.id = ev.id),
agg as (
  select ky, coalesce(cs.code, 'TONG') as co_so,
         sum(sg * total_amount) as m01_ds,
         sum(sg * total_amount) filter (where loai = 'MOI') as m01a_ds_moi,
         sum(sg * total_amount) filter (where loai <> 'MOI') as m01b_ds_tai_tuc,
         sum(sg * n_enrol) filter (where loai = 'MOI') as m02_hs_moi,
         sum(sg * disc) as disc, sum(sg * gross) as gross
    from kind join cs on cs.id = kind.branch_id
   group by grouping sets ((ky, cs.code), (ky)))
select ky, co_so, coalesce(m01_ds, 0) m01_ds, coalesce(m01a_ds_moi, 0) m01a, coalesce(m01b_ds_tai_tuc, 0) m01b, coalesce(m02_hs_moi, 0) m02,
       round(m01a_ds_moi::numeric / nullif(m02_hs_moi, 0)) m03, round(100.0 * disc / nullif(gross, 0), 1) m04_pct
  from agg order by ky, co_so;

\echo === 1b. Tham khảo: đơn ĐẦU KỲ (is_opening) đã duyệt theo ngày duyệt — báo cáo cố ý bỏ
select k.ky, coalesce(cs.code, 'TONG') co_so, count(*) so_don, sum(o.total_amount) tien
  from k join app.sales_order o on (o.approved_at at time zone 'Asia/Ho_Chi_Minh')::date between k.d0 and k.d1
  join cs on cs.id = o.branch_id
 where o.status_code = 'DA_DUYET' and o.is_opening and not o.is_demo
 group by grouping sets ((k.ky, cs.code), (k.ky)) order by 1, 2;

-- ===================================================================== 2. Phễu (M05a–e, M06a–d) và mất (M08)
-- Nhóm = cơ hội DANG_DUNG, không demo, created_at (giờ VN) trong kỳ. Hạng = cao nhất to_stage L4..L8 từng có trong lịch sử.
-- Chốt = có đơn Đã duyệt từ cơ hội, không đầu kỳ, không demo; chốt tính đã qua mọi bước trước.
-- In hai bản: TAT_CA và BO_NAP (bỏ imported_at).
\echo === 2. Phễu: lead, cơ hội (L4+), hẹn (L5+), đã test (L6+), chốt
with c as (
  select k.ky, o.branch_id, o.imported_at is not null as nap, o.stage_code, o.substage_code,
         coalesce((select max(substring(h.to_stage from 2)::int) from app.opportunity_stage_history h
                    where h.opportunity_id = o.id and h.to_stage in ('L4', 'L5', 'L6', 'L7', 'L8')), 0) as lv,
         exists (select 1 from app.sales_order so where so.opportunity_id = o.id and so.status_code = 'DA_DUYET'
                    and not so.is_opening and not so.is_demo) as chot
    from k join app.opportunity o on (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date between k.d0 and k.d1
   where o.record_status = 'DANG_DUNG' and not o.is_demo),
b as (select c.*, cs.code from c join cs on cs.id = c.branch_id),
v as (select 'TAT_CA' ban, * from b union all select 'BO_NAP', * from b where not nap)
select ky, ban, coalesce(code, 'TONG') co_so, count(*) m05a_lead,
       count(*) filter (where lv >= 4 or chot) m05b, count(*) filter (where lv >= 5 or chot) m05c,
       count(*) filter (where lv >= 6 or chot) m05d, count(*) filter (where chot) m05e,
       count(*) filter (where nap) so_nap,
       count(*) filter (where substage_code is not null and (stage_code in ('L2', 'L3') or (stage_code = 'L7' and substage_code ~ '^L7[D-L]$'))) m08_mat_giai_doan
  from v group by grouping sets ((ky, ban, code), (ky, ban)) order by 1, 2, 3;

\echo === 2b. M08 thêm: lượt phiếu test Huỷ có lý do của cơ hội trong nhóm (TAT_CA)
select k.ky, coalesce(cs.code, 'TONG') co_so, count(*) huy_test
  from k join app.opportunity o on (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date between k.d0 and k.d1
  join cs on cs.id = o.branch_id
  join app.student_test t on t.opportunity_id = o.id and t.status_code = 'CANCELLED' and t.cancel_reason_code is not null
 where o.record_status = 'DANG_DUNG' and not o.is_demo
 group by grouping sets ((k.ky, cs.code), (k.ky)) order by 1, 2;

-- ===================================================================== 3. HS đã test (M07)
-- Học sinh có phiếu test Hoàn thành ĐẦU TIÊN (mọi thời điểm) rơi vào kỳ; tính ở cơ sở của phiếu đầu tiên đó.
\echo === 3. M07 HS đã test lần đầu trong kỳ
with f as (
  select distinct on (t.student_id) t.student_id, t.branch_id, (t.completed_at at time zone 'Asia/Ho_Chi_Minh')::date as d
    from app.student_test t
   where t.status_code in ('COMPLETED', 'COMPLETED_LEGACY') and t.completed_at is not null
   order by t.student_id, t.completed_at)
select k.ky, coalesce(cs.code, 'TONG') co_so, count(*) m07
  from k join f on f.d between k.d0 and k.d1 join cs on cs.id = f.branch_id
 group by grouping sets ((k.ky, cs.code), (k.ky)) order by 1, 2;

-- ===================================================================== 4. HS đang học cuối kỳ (M13) và lớp (M16a–e)
-- Tại ngày cuối kỳ d1: enrollment_class mở (start ≤ d1, end null hoặc > d1, không NHAP_NHAM), ghi danh không demo,
-- lớp Đã duyệt/Đã đóng không demo, không đang bảo lưu (hold DANG_BAO_LUU/KET_THUC phủ d1).
-- CHƯA trừ ghi danh hết giờ quá số ngày chờ → số này ≥ báo cáo; chênh = số em hết giờ.
\echo === 4. M13 HS đang học cuối kỳ (chưa trừ hết giờ), số ghi danh bị loại vì bảo lưu
with a as (
  select k.ky, c.branch_id, c.id class_id, c.class_type_code, c.status_code, c.max_students, e.student_id, e.id enrollment_id,
         exists (select 1 from app.enrollment_hold h where h.enrollment_id = e.id and h.status_code in ('DANG_BAO_LUU', 'KET_THUC')
                    and h.start_date <= k.d1 and (h.end_date is null or h.end_date >= k.d1)) as bao_luu
    from k
    join app.enrollment_class ec on ec.start_date <= k.d1 and (ec.end_date is null or ec.end_date > k.d1) and ec.end_reason is distinct from 'NHAP_NHAM'
    join app.enrollment e on e.id = ec.enrollment_id and not e.is_demo
    join app.class c on c.id = ec.class_id and not c.is_demo and c.status_code in ('DA_DUYET', 'DA_DONG'))
select ky, coalesce(cs.code, 'TONG') co_so,
       count(distinct (a.branch_id, a.student_id)) filter (where not bao_luu) m13_hs,
       count(distinct a.enrollment_id) filter (where bao_luu) gd_bao_luu_loai
  from a join cs on cs.id = a.branch_id
 group by grouping sets ((ky, cs.code), (ky)) order by 1, 2;

\echo === 4b. M16 lớp đang chạy (Đã duyệt, có ≥1 em đang học ngày cuối kỳ; chưa trừ hết giờ)
with a as (
  select k.ky, c.branch_id, c.id class_id, c.class_type_code = 'LR' as lr, c.max_students, count(distinct e.student_id) n
    from k
    join app.enrollment_class ec on ec.start_date <= k.d1 and (ec.end_date is null or ec.end_date > k.d1) and ec.end_reason is distinct from 'NHAP_NHAM'
    join app.enrollment e on e.id = ec.enrollment_id and not e.is_demo
    join app.class c on c.id = ec.class_id and not c.is_demo and c.status_code = 'DA_DUYET'
   where not exists (select 1 from app.enrollment_hold h where h.enrollment_id = e.id and h.status_code in ('DANG_BAO_LUU', 'KET_THUC')
                        and h.start_date <= k.d1 and (h.end_date is null or h.end_date >= k.d1))
   group by k.ky, c.branch_id, c.id, c.class_type_code, c.max_students)
select ky, coalesce(cs.code, 'TONG') co_so,
       count(*) filter (where not lr) m16a_lop_nhom, count(*) filter (where lr) m16a_kem_rieng,
       sum(n) m16b_luot_hs,
       round(sum(n) filter (where not lr)::numeric / nullif(count(*) filter (where not lr), 0), 1) m16c_si_so_tb,
       round(100.0 * sum(n) filter (where not lr and max_students > 0) / nullif(sum(max_students) filter (where not lr and max_students > 0), 0), 1) m16d_lap_day_pct,
       count(*) filter (where not lr and max_students > 0 and 100.0 * n / max_students < 50) m16e_duoi_50_ngam_dinh,
       count(*) filter (where not lr and coalesce(max_students, 0) <= 0) lop_chua_dat_si_so
  from a join cs on cs.id = a.branch_id
 group by grouping sets ((ky, cs.code), (ky)) order by 1, 2;

rollback;
