-- Migration 912 (12.4, Code A, 21/12/2026; Q-69): view doanh số cho Dashboard Tuyển sinh và Dashboard Ban giám đốc.
-- Q-69 (anh chốt): doanh số TÁI TỤC có ở cả hai dashboard (Tuyển sinh tách dòng Mới / Tái tục / Tổng). Doanh số = đơn ĐÃ DUYỆT; thực thu tách riêng.
-- Cùng khuôn mig 214 (docs/nghiep-vu/bao-cao-view.md): schema report, security_invoker (RLS bảng gốc áp theo người đọc), chỉ đọc, không đổi bảng.
-- Chỉ mục: không thêm. View lọc sales_order theo status_code (sales_order_branch_status_idx), nối dòng đơn theo order_id (khoá unique (order_id, line_no)),
-- phiếu thu theo order_id (receipt_order_idx), cơ hội và phiếu tái tục theo khoá chính.

-- report.sales_revenue: mỗi đơn ĐÃ DUYỆT một dòng.
-- Luật:
--   - Chỉ đơn status_code = 'DA_DUYET' (đơn Huỷ sau duyệt không còn ở đây). Bỏ đơn đầu kỳ (is_opening, nạp dữ liệu cũ) và đơn mẫu (is_demo).
--   - Ngày doanh số = ngày duyệt đơn theo giờ Việt Nam (approved_on).
--   - Loại: MOI nếu đơn từ cơ hội, TAI_TUC nếu đơn từ phiếu tái tục (renewal_ticket_id); đúng một gốc (ràng buộc của bảng, Đ187).
--   - Nhân sự: người phụ trách cơ hội (đơn Mới) hoặc người phụ trách phiếu tái tục (đơn Tái tục).
--   - Nguồn, kênh, chiến dịch: lấy từ cơ hội; đơn Tái tục để trống (phiếu tái tục không có nguồn).
--   - Khối, hình thức học: của dòng đơn ghi danh đầu tiên (line_no nhỏ nhất, dòng ENROL còn hiệu lực); line_count cho biết đơn có mấy dòng ghi danh.
--   - Tổng tiền = total_amount (chụp lúc tạo đơn); ưu đãi = tổng discount_amount của các dòng còn hiệu lực.
--   - Đã thu = tổng tiền phiếu thu kế toán đã duyệt (status_code = 'DA_DUYET') của đơn, không tính phiếu thu nợ đầu kỳ.
create view report.sales_revenue with (security_invoker = true) as
select o.id as order_id,
       o.code as order_code,
       o.branch_id,
       o.approved_at,
       (o.approved_at at time zone 'Asia/Ho_Chi_Minh')::date as approved_on,
       case when o.renewal_ticket_id is not null then 'TAI_TUC' else 'MOI' end as sale_kind,
       coalesce(op.owner_id, t.owner_id) as staff_id,
       op.source_type_code,
       op.source_code,
       op.channel_code,
       op.campaign_id,
       fl.grade_code,
       fl.delivery_mode_code,
       coalesce(ln.line_count, 0) as line_count,
       o.total_amount,
       coalesce(ln.discount_amount, 0)::bigint as discount_amount,
       coalesce(pd.paid_amount, 0)::bigint as paid_amount
  from app.sales_order o
  left join app.opportunity op on op.id = o.opportunity_id
  left join app.upsale_ticket t on t.id = o.renewal_ticket_id
  left join lateral (
    select l.grade_code, l.delivery_mode_code
      from app.sales_order_line l
     where l.order_id = o.id and l.line_kind = 'ENROL' and l.is_live
     order by l.line_no
     limit 1
  ) fl on true
  left join lateral (
    select count(*) filter (where l.line_kind = 'ENROL') as line_count, sum(l.discount_amount) as discount_amount
      from app.sales_order_line l
     where l.order_id = o.id and l.is_live
  ) ln on true
  left join lateral (
    select sum(r.amount) as paid_amount
      from app.receipt r
     where r.order_id = o.id and r.status_code = 'DA_DUYET' and not r.is_opening_debt
  ) pd on true
 where o.status_code = 'DA_DUYET'
   and not o.is_opening
   and not o.is_demo;
comment on view report.sales_revenue is
  'Doanh số (Q-69): mỗi đơn đã duyệt một dòng; loại MOI/TAI_TUC, nhân sự, nguồn/kênh/chiến dịch, khối và hình thức (dòng ghi danh đầu), tổng tiền, ưu đãi, đã thu (phiếu thu kế toán duyệt). Bỏ đơn đầu kỳ và đơn mẫu.';
grant select on report.sales_revenue to authenticated;
