-- Migration 971 (Code A, 22/12/2026, mức CAO; Chat giao 19:10, Tester nêu 19:00): nhánh nạp lại gắn lớp (mig 961) không gắn vào lớp Đã đóng.
-- Lỗi: lớp riêng đã kết thúc (mig 966) có lịch sử HMT_NAP_LOP_DONG từ lượt nạp trước, nên dòng trùng file Đang học / Bảo lưu / Đã xếp lớp mà
-- ghi danh trên máy Chờ xếp lớp được gắn vào lớp Đã đóng, vượt chặn HMT_NAP_LOP_DA_DONG của nhánh nạp mới. Nay: «Cần xem … (lớp đã kết thúc)».
-- Thay app.import_enrollment_reattach_block (bản mig 961), chỉ thêm một luật đầu hàm. Không đổi bảng, quyền.
create or replace function app.import_enrollment_reattach_block(p_enrollment_id uuid, p_class_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  -- Luật mig 971 (Chat 19:10 22/12, Tester 19:00): không gắn lại vào lớp Đã đóng (lớp riêng đã kết thúc nạp ở mig 966 chỉ nhận Dừng / Hoàn thành).
  -- Lớp này từng báo HMT_NAP_LOP_DONG nên lọt điều kiện của nhánh gắn lại; chặn ở đây để không mở dòng xếp lớp vượt chặn HMT_NAP_LOP_DA_DONG.
  if (select c.status_code from app.class c where c.id = p_class_id) = 'DA_DONG' then
    return 'lớp đã kết thúc (Đã đóng)';
  end if;
  -- Luật: chỉ môi trường thử nghiệm (như mig 928).
  if not coalesce((select x.env_code = 'STAGING' from app.deployment_env x), false) then
    return 'không phải staging';
  end if;
  -- Luật: ghi danh đang Chờ xếp lớp, chưa xếp lớp.
  if e.status_code is distinct from 'CHO_XEP_LOP' then
    return 'ghi danh không ở Chờ xếp lớp';
  end if;
  if exists (select 1 from app.enrollment_class ec where ec.enrollment_id = e.id) then
    return 'ghi danh đã xếp lớp';
  end if;
  -- Luật: không đụng ghi danh đã có người sửa tay.
  if e.updated_by is distinct from e.created_by then
    return 'ghi danh đã có người sửa';
  end if;
  -- Luật: 0 buổi đã học: không điểm danh, sổ giờ chỉ có dòng đầu kỳ.
  if exists (select 1 from app.session_attendance a where a.enrollment_id = e.id)
     or exists (select 1 from app.hour_ledger h where h.enrollment_id = e.id and h.entry_type <> 'DAU_KY') then
    return 'ghi danh đã có buổi học hoặc giờ phát sinh';
  end if;
  -- Luật: không có phiếu hay số dư gắn với ghi danh.
  if exists (select 1 from app.enrollment_hold x where x.enrollment_id = e.id)
     or exists (select 1 from app.enrollment_stop x where x.enrollment_id = e.id)
     or exists (select 1 from app.class_transfer x where x.enrollment_id = e.id)
     or exists (select 1 from app.refund_request x where x.enrollment_id = e.id)
     or exists (select 1 from app.customer_balance_entry x where x.enrollment_id = e.id) then
    return 'ghi danh đã có phiếu hoặc số dư phát sinh';
  end if;
  -- Luật: cơ sở ghi danh trùng cơ sở lớp (không chuyển cơ sở khi gắn lại).
  if e.branch_id is distinct from (select c.branch_id from app.class c where c.id = p_class_id) then
    return 'cơ sở ghi danh khác cơ sở lớp';
  end if;
  return null;
end;
$$;
revoke execute on function app.import_enrollment_reattach_block(uuid, uuid) from public, anon, authenticated;
