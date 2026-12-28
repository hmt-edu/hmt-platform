-- Mig 1128 (code-d; Chat 10:46 28/12 giao, cấp số 1128): Báo cáo KD chậm (Tester 10:16: Tổng quan đủ số sau ~5,9 giây).
-- Đo trên staging (kiem-staging, dữ liệu vòng 13, lần ấm, chỉ đọc, giao dịch hoàn tác):
--   run 52220051315 (do-bao-cao-kd): report_business T1 T12 TAI_TUC 825 ms, LOP 534 ms, KET_QUA 108 ms, TUYEN_SINH 60 ms.
--   run 52220302781 (do-bckd-tt): một lần app.bckd_e_due (một tháng) 125 ms, trong đó ~115 ms là hai lần app.bckd_e_cands (không theo tháng).
-- Nguyên nhân: app.bckd_e_renew_future (mig 1074, hai tháng tới) gọi app.bckd_e_due MỖI tháng (cross join lateral), nên dò cands hai lần
--   cho hai tháng. Hàm được gọi hai chỗ trong một lệnh T1 TAI_TUC (M10 và chuỗi theo cơ sở), và hai chỗ trong màn Tái tục xem trước
--   (app.report_renew_preview). app.bckd_e_renew_future_staff (mig 1088) lại gọi app.bckd_e_due mỗi tháng thêm lần nữa.
-- Sửa: hai hàm dùng app.bckd_e_due_months (mig 1072: y luật app.bckd_e_due, nhiều tháng trong một lần dò), một lần cho cả hai tháng.
--   Luật giữ y mig 1074, 1088:
--   - chỉ tháng T+1, T+2 còn ở tương lai (sau tháng hiện tại, giờ Việt Nam); lọc tháng đặt ngay ở danh sách tháng, trước khi dò;
--   - tử = phiếu đến hạn tháng đó đã chốt; mẫu = Chốt + Mất/Quá hạn + Đang mở + Chưa có phiếu; dừng học không tính (Q-84);
--   - staff: mỗi (người phụ trách, tháng) một dòng; em chưa có phiếu gom vào dòng owner_id trống.
--   Cùng chữ ký, cùng cột trả về, nên giữ quyền (đã thu hết ở mig 1074, 1088). Các hàm gọi không đổi.
-- Kiểm: pgTAP 1128 so từng dòng với cách tính cũ (lateral app.bckd_e_due) cho nhiều kỳ và nhiều bộ cơ sở; bài 1074, 1088 giữ nguyên.
-- Chỉ mục: không thêm. app.bckd_e_due_months đọc cùng bảng, cùng chỉ mục với app.bckd_e_due (mig 929).

select set_config('hmt.migration', 'on', false);

-- Hai tháng tới (T+1, T+2) còn ở tương lai: số đã chốt và số đến lượt theo cơ sở và tổng (branch_id null).
-- Ai gọi: app.bckd_e_m10, app.bckd_t1_renew_series, app.report_renew_preview, app.bckd_e_renew_future_staff (nội bộ).
-- Đầu vào: cơ sở (trống = mọi cơ sở), ngày cuối kỳ. Kết quả: k = 12, 13 (nối sau k 0..11 của app.bckd_e_months), tháng, cơ sở, chot, due.
create or replace function app.bckd_e_renew_future(p_branches uuid[], p_to date)
returns table (k integer, m date, branch_id uuid, chot bigint, due bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with mo as (
    select 11 + i as k, (date_trunc('month', p_to::timestamp) + make_interval(months => i))::date as m -- allow-number: nối sau k 0..11 của chuỗi 12 tháng
      from generate_series(1, 2) i -- allow-number: hai tháng tới (T+1, T+2), anh yêu cầu 09:37 24/12
     -- Luật: chỉ tháng còn ở tương lai (sau tháng hiện tại, giờ Việt Nam).
     where (date_trunc('month', p_to::timestamp) + make_interval(months => i))::date
           > date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh'))::date)
  select mo.k, mo.m, d.branch_id, d.chot,
         -- Mẫu: mọi em đến lượt (Chốt, Mất/Quá hạn, Đang mở, Chưa có phiếu); dừng học không tính (Q-84).
         d.chot + d.lost + d.open_cnt + d.no_ticket
    from mo
    -- Mig 1128: một lần dò cho mọi tháng (trước: app.bckd_e_due cho từng tháng).
    join app.bckd_e_due_months(p_branches, array(select mo2.m from mo mo2)) d on d.month = mo.m;
$$;

-- Hai tháng tới theo người phụ trách phiếu (nội bộ). Ai gọi: app.report_renew_preview. k 12 = tháng sau, 13 = tháng sau nữa.
-- Kết quả: mỗi (người phụ trách, tháng) một dòng: due = đến lượt, chot = đã chốt sớm; em chưa có phiếu ở dòng owner_id trống.
create or replace function app.bckd_e_renew_future_staff(p_branches uuid[], p_to date)
returns table (k integer, m date, owner_id uuid, due bigint, chot bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with mo as (
    select f.k, f.m from app.bckd_e_renew_future(p_branches, p_to) f where f.branch_id is null),
  tk as (
    -- Phiếu đến hạn tháng đó, trừ dừng học (Q-84).
    select mo.k, mo.m, u.owner_id, t.outcome
      from app.bckd_e_tickets(p_branches) t
      join mo on mo.m = t.due_month
      join app.upsale_ticket u on u.id = t.ticket_id
     where t.outcome <> 'DUNG'),
  parts as (
    select tk.k, tk.m, tk.owner_id, count(*) as due, count(*) filter (where tk.outcome = 'CHOT') as chot
      from tk group by tk.k, tk.m, tk.owner_id
    union all
    -- Em đến lượt chưa có phiếu: chưa ai phụ trách (owner_id null). Mig 1128: một lần dò cho mọi tháng (trước: mỗi tháng một lần).
    select mo.k, mo.m, null::uuid, d.no_ticket, 0::bigint
      from mo
      join app.bckd_e_due_months(p_branches, array(select mo2.m from mo mo2)) d on d.month = mo.m
     where d.branch_id is null and d.no_ticket > 0) -- dòng tổng các cơ sở của tháng
  -- Luật: mỗi (người phụ trách, tháng) đúng một dòng. Phiếu chưa giao ai và em chưa có phiếu cùng owner_id null nên cộng chung một dòng.
  select p.k, p.m, p.owner_id, sum(p.due)::bigint, sum(p.chot)::bigint
    from parts p group by p.k, p.m, p.owner_id;
$$;

select set_config('hmt.migration', '', false);
