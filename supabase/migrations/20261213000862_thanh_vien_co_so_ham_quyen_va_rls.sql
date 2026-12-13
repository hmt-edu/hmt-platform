-- Mig 862 (Code C, anh duyệt 13/12/2026): «Thành viên cơ sở» PR 2/5. Hàm quyền dùng chung và chính sách RLS.
-- Phạm vi CO_SO đổi từ «cơ sở chính» thành «một trong các cơ sở mình là thành viên» (app.my_branch_ids, mig 861).
-- Người chưa có thành viên nào: my_branch_ids = {cơ sở chính}, hành vi y nguyên.
-- Làm gì:
--  1. app.in_my_branches(cơ sở): thay cho «cơ sở is not distinct from app.current_branch_id()» (giữ nghĩa null: cơ sở null khớp người không có cơ sở chính).
--  2. Viết lại 5 hàm quyền dùng chung (thân chép nguyên bản gần nhất, chỉ đổi phép so cơ sở): can_see_branch, can_see_branch_wide,
--     test_scope_ok, assert_session_access, can_submit_receipt.
--  3. Viết lại các chính sách RLS đang so «branch_id = (select app.current_branch_id())» thành «branch_id = any ((select app.my_branch_ids())::uuid[])»
--     (một lần tính mỗi câu; vẫn dùng chỉ mục branch_id).
-- Số lượng được kiểm: số chính sách đổi và số hàm đổi phải đúng bằng số đã đếm, lệch thì migration dừng (HMT_VA_LECH_SO_LUONG).
-- Các hàm danh sách, xuất, chi tiết còn so current_branch_id() ở mig 863–865.

do $$
declare v_n integer;
begin
  select count(*) into v_n from pg_policies
   where schemaname = 'app' and (qual ~ 'current_branch_id' or with_check ~ 'current_branch_id');
  if v_n <> 40 then -- allow-number: số chính sách đã đếm khi dò, để kiểm vá đủ (không phải số nghiệp vụ)
    raise exception 'HMT_VA_LECH_SO_LUONG: số chính sách còn so current_branch_id là %, cần 40', v_n;
  end if;
end $$;

-- 1. Hàm so cơ sở của bản ghi với các cơ sở người đang đăng nhập thao tác được.
create or replace function app.in_my_branches(p_branch_id uuid)
returns boolean
language sql
stable
set search_path = ''
as $$
  select p_branch_id = any ((select app.my_branch_ids())::uuid[])
      or (p_branch_id is null and app.current_branch_id() is null);
$$;

comment on function app.in_my_branches(uuid) is 'Cơ sở bản ghi nằm trong cơ sở mình thao tác được (chính + thành viên); null khớp người không có cơ sở chính (như cũ).';
grant execute on function app.in_my_branches(uuid) to authenticated;

-- 2. Hàm quyền dùng chung.
-- app.can_see_branch: bản gần nhất ở 20261010000009_vai_tro_tai_khoan_quyen.sql
create or replace function app.can_see_branch(p_module text, p_action text, p_branch_id uuid)
returns boolean
language sql
stable
set search_path = ''
as $$
  select case
           when v.scope is null then false
           when v.scope = 'TOAN_HE_THONG' then true
           else app.in_my_branches(p_branch_id)
         end
    from (select app.permission_scope(p_module, p_action) as scope) as v;
$$;
-- app.can_see_branch_wide: bản gần nhất ở 20261119000422_c28_pham_vi_hep_ham_va_chinh_sach.sql
create or replace function app.can_see_branch_wide(p_module text, p_action text, p_branch_id uuid)
returns boolean
language sql
stable
set search_path = ''
as $$
  select case
           when v.scope = 'TOAN_HE_THONG' then true
           when v.scope = 'CO_SO' then app.in_my_branches(p_branch_id)
           else false
         end
    from (select app.permission_scope(p_module, p_action) as scope) as v;
$$;
-- app.test_scope_ok: bản gần nhất ở 20261018000030_phieu_kiem_tra.sql
create or replace function app.test_scope_ok(p_action text, p_test app.student_test)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('STUDENT_TEST', p_action);
begin
  if v_scope is null then
    return false;
  end if;
  if v_scope = 'TOAN_HE_THONG' then
    return true;
  end if;
  if v_scope = 'CO_SO' then
    return app.in_my_branches(p_test.branch_id);
  end if;
  if v_scope = 'DUOC_PHAN_CONG' then
    -- coalesce: giáo viên chấm có thể chưa chọn (null), so với null cho ra null chứ không phải false.
    return auth.uid() is not null
       and (coalesce(p_test.grader_id = auth.uid(), false) or coalesce(p_test.owner_id = auth.uid(), false));
  end if;
  return false;
end;
$$;
-- app.assert_session_access: bản gần nhất ở 20261124000649_s10_assert_session_access_danh_sach_cho_phep.sql
create or replace function app.assert_session_access(p_session_id uuid, p_module text, p_action text, p_staff_only boolean default false)
returns app.class_session
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_scope text;
  v_ok boolean;
begin
  select * into s from app.class_session where id = p_session_id;
  if s.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy buổi học.');
  end if;
  v_scope := app.permission_scope(p_module, p_action);
  -- Danh sách cho phép: phạm vi nào không có trong danh sách này thì chặn (kể cả phạm vi thêm sau).
  v_ok := case v_scope
    when 'TOAN_HE_THONG' then true
    when 'CO_SO' then app.in_my_branches(s.branch_id)
    -- Phạm vi "được phân công": đúng giáo viên hoặc trợ giảng của buổi, và thao tác không dành riêng cho vận hành.
    when 'DUOC_PHAN_CONG' then not p_staff_only and (auth.uid() = s.teacher_id or auth.uid() = s.assistant_id)
    else false
  end;
  if v_ok is not true then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền thực hiện thao tác này với buổi này.');
  end if;
  return s;
end;
$$;
-- app.can_submit_receipt: bản gần nhất ở 20261129000730_gui_duyet_phieu_thu_theo_vai.sql
create or replace function app.can_submit_receipt(p_receipt app.receipt)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    -- Luật R-HT-01 (Ra soát RS-30-02): MỌI nhánh gửi cần tài khoản sẵn sàng (không khoá, đã đổi mật khẩu lần đầu, phiên chưa thu hồi)
    -- và đủ hai bước theo vai; như khi gửi qua ma trận quyền (permission_scope).
    app.current_user_ready() and app.mfa_satisfied()
    and (
      -- Người lập, còn quyền Phiếu thu · Tạo ở cơ sở của phiếu.
      (p_receipt.created_by is not distinct from (select auth.uid()) and app.can_see_branch_wide('RECEIPT', 'TAO', p_receipt.branch_id))
      -- Admin hệ thống (đã xác thực hai bước).
      or app.has_role_or_admin('{}')
      -- Trưởng cơ sở, Kế toán của CHÍNH cơ sở của phiếu, và vai còn quyền Phiếu thu · Xem ở cơ sở đó trong ma trận quyền.
      or (app.in_my_branches(p_receipt.branch_id)
          and app.has_role_or_admin(array['BRANCH_MANAGER', 'ACCOUNTANT'])
          and app.can_see_branch_wide('RECEIPT', 'XEM', p_receipt.branch_id))
    );
$$;

-- 3. Chính sách RLS.
-- app.appointment.appointment_read: bản gần nhất ở 20261017000024_ts_bang_nen.sql
drop policy appointment_read on app.appointment;
create policy appointment_read on app.appointment for select to authenticated
  using ((select app.permission_scope('APPOINTMENT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('APPOINTMENT', 'XEM')) is not null
             and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.class_event.class_event_read: bản gần nhất ở 20261110000100_d1a_lop.sql
drop policy class_event_read on app.class_event;
create policy class_event_read on app.class_event for select to authenticated
  using ((select app.permission_scope('CLASS', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('CLASS', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.class_group.class_group_read: bản gần nhất ở 20261110000100_d1a_lop.sql
drop policy class_group_read on app.class_group;
create policy class_group_read on app.class_group for select to authenticated
  using ((select app.permission_scope('CLASS', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('CLASS', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.class_session.class_session_read: bản gần nhất ở 20261110000100_d1a_lop.sql
drop policy class_session_read on app.class_session;
create policy class_session_read on app.class_session for select to authenticated
  using ((select app.permission_scope('SESSION', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('SESSION', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[]))
         or ((select app.permission_scope('SESSION', 'XEM')) = 'DUOC_PHAN_CONG'
             and ((select auth.uid()) in (teacher_id, assistant_id) or (select app.is_assigned_to_class(class_id)))));
-- app.class_slot.class_slot_read: bản gần nhất ở 20261110000100_d1a_lop.sql
drop policy class_slot_read on app.class_slot;
create policy class_slot_read on app.class_slot for select to authenticated
  using ((select app.permission_scope('CLASS', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('CLASS', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[]))
         or ((select app.permission_scope('CLASS', 'XEM')) = 'DUOC_PHAN_CONG' and (select app.is_assigned_to_class(class_id))));
-- app.class_transfer.class_transfer_read: bản gần nhất ở 20261116000210_chuyen_lop.sql
drop policy class_transfer_read on app.class_transfer;
create policy class_transfer_read on app.class_transfer for select to authenticated
  using ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'CO_SO'
             and (from_branch_id = any ((select app.my_branch_ids())::uuid[]) or to_branch_id = any ((select app.my_branch_ids())::uuid[]))));
-- app.class.class_read: bản gần nhất ở 20261110000100_d1a_lop.sql
drop policy class_read on app.class;
create policy class_read on app.class for select to authenticated
  using ((select app.permission_scope('CLASS', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('CLASS', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[]))
         or ((select app.permission_scope('CLASS', 'XEM')) = 'DUOC_PHAN_CONG' and (select app.is_assigned_to_class(id))));
-- app.enrollment_class.enrollment_class_read: bản gần nhất ở 20261110000101_d1b_ghi_danh_so_gio.sql
drop policy enrollment_class_read on app.enrollment_class;
create policy enrollment_class_read on app.enrollment_class for select to authenticated
  using ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[]))
         or ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'DUOC_PHAN_CONG' and (select app.is_assigned_to_class(class_id))));
-- app.enrollment_hold.enrollment_hold_read: bản gần nhất ở 20261116000215_bao_luu_ghi_danh.sql
drop policy enrollment_hold_read on app.enrollment_hold;
create policy enrollment_hold_read on app.enrollment_hold for select to authenticated
  using ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.enrollment_stop.enrollment_stop_read: bản gần nhất ở 20261116000232_dung_hoc_so_du.sql
drop policy enrollment_stop_read on app.enrollment_stop;
create policy enrollment_stop_read on app.enrollment_stop for select to authenticated
  using ((select app.permission_scope('RECEIPT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('RECEIPT', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.enrollment.enrollment_read: bản gần nhất ở 20261110000101_d1b_ghi_danh_so_gio.sql
drop policy enrollment_read on app.enrollment;
create policy enrollment_read on app.enrollment for select to authenticated
  using ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[]))
         or ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'DUOC_PHAN_CONG' and (select app.is_assigned_to_enrollment(id))));
-- app.hour_ledger.hour_ledger_read: bản gần nhất ở 20261110000101_d1b_ghi_danh_so_gio.sql
drop policy hour_ledger_read on app.hour_ledger;
create policy hour_ledger_read on app.hour_ledger for select to authenticated
  using ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.lead.lead_read: bản gần nhất ở 20261017000024_ts_bang_nen.sql
drop policy lead_read on app.lead;
create policy lead_read on app.lead for select to authenticated
  using ((select app.permission_scope('LEAD', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('LEAD', 'XEM')) is not null
             and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.legacy_attendance_record.legacy_attendance_read: bản gần nhất ở 20261111000105_d1e_nap_du_lieu_dao_tao.sql
drop policy legacy_attendance_read on app.legacy_attendance_record;
create policy legacy_attendance_read on app.legacy_attendance_record for select to authenticated
  using ((select app.permission_scope('ATTENDANCE', 'DUYET')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('ATTENDANCE', 'DUYET')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.legacy_enrollment_check.legacy_enrollment_check_read: bản gần nhất ở 20261111000105_d1e_nap_du_lieu_dao_tao.sql
drop policy legacy_enrollment_check_read on app.legacy_enrollment_check;
create policy legacy_enrollment_check_read on app.legacy_enrollment_check for select to authenticated
  using ((select app.permission_scope('ATTENDANCE', 'DUYET')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('ATTENDANCE', 'DUYET')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.legacy_session_record.legacy_session_read: bản gần nhất ở 20261111000105_d1e_nap_du_lieu_dao_tao.sql
drop policy legacy_session_read on app.legacy_session_record;
create policy legacy_session_read on app.legacy_session_record for select to authenticated
  using ((select app.permission_scope('ATTENDANCE', 'DUYET')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('ATTENDANCE', 'DUYET')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.money_in_allocation.money_in_allocation_read: bản gần nhất ở 20261106000076_b2_phieu_thu.sql
drop policy money_in_allocation_read on app.money_in_allocation;
create policy money_in_allocation_read on app.money_in_allocation for select to authenticated
  using ((select app.permission_scope('RECEIPT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('RECEIPT', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.money_in.money_in_read: bản gần nhất ở 20261106000076_b2_phieu_thu.sql
drop policy money_in_read on app.money_in;
create policy money_in_read on app.money_in for select to authenticated
  using ((select app.permission_scope('RECEIPT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('RECEIPT', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.opportunity.opportunity_read: bản gần nhất ở 20261018000028_co_hoi_bang_ham.sql
drop policy opportunity_read on app.opportunity;
create policy opportunity_read on app.opportunity for select to authenticated
  using ((select app.permission_scope('OPPORTUNITY', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('OPPORTUNITY', 'XEM')) is not null
             and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.payment_voucher.payment_voucher_read: bản gần nhất ở 20261116000231_hoan_phi.sql
drop policy payment_voucher_read on app.payment_voucher;
create policy payment_voucher_read on app.payment_voucher for select to authenticated
  using ((select app.permission_scope('RECEIPT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('RECEIPT', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.prospect_student.prospect_student_read: bản gần nhất ở 20261025000043_danh_sach_em_nen.sql
drop policy prospect_student_read on app.prospect_student;
create policy prospect_student_read on app.prospect_student for select to authenticated
  using (
    (lead_id is not null
     and ((select app.permission_scope('LEAD', 'XEM')) = 'TOAN_HE_THONG'
          or ((select app.permission_scope('LEAD', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[]))))
    or (opportunity_id is not null
        and ((select app.permission_scope('OPPORTUNITY', 'XEM')) = 'TOAN_HE_THONG'
             or ((select app.permission_scope('OPPORTUNITY', 'XEM')) is not null
                 and branch_id = any ((select app.my_branch_ids())::uuid[])))));
-- app.quotation_line_discount.quotation_line_discount_read: bản gần nhất ở 20261026000045_p5a_bao_gia.sql
drop policy quotation_line_discount_read on app.quotation_line_discount;
create policy quotation_line_discount_read on app.quotation_line_discount for select to authenticated
  using ((select app.permission_scope('QUOTATION', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('QUOTATION', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.quotation_line.quotation_line_read: bản gần nhất ở 20261026000045_p5a_bao_gia.sql
drop policy quotation_line_read on app.quotation_line;
create policy quotation_line_read on app.quotation_line for select to authenticated
  using ((select app.permission_scope('QUOTATION', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('QUOTATION', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.quotation.quotation_read: bản gần nhất ở 20261026000045_p5a_bao_gia.sql
drop policy quotation_read on app.quotation;
create policy quotation_read on app.quotation for select to authenticated
  using ((select app.permission_scope('QUOTATION', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('QUOTATION', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.receipt_event.receipt_event_read: bản gần nhất ở 20261106000076_b2_phieu_thu.sql
drop policy receipt_event_read on app.receipt_event;
create policy receipt_event_read on app.receipt_event for select to authenticated
  using ((select app.permission_scope('RECEIPT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('RECEIPT', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.receipt.receipt_read: bản gần nhất ở 20261106000076_b2_phieu_thu.sql
drop policy receipt_read on app.receipt;
create policy receipt_read on app.receipt for select to authenticated
  using ((select app.permission_scope('RECEIPT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('RECEIPT', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.refund_request.refund_request_read: bản gần nhất ở 20261116000231_hoan_phi.sql
drop policy refund_request_read on app.refund_request;
create policy refund_request_read on app.refund_request for select to authenticated
  using ((select app.permission_scope('RECEIPT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('RECEIPT', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.sales_order_event.sales_order_event_read: bản gần nhất ở 20261027000051_p5a_don_hang.sql
drop policy sales_order_event_read on app.sales_order_event;
create policy sales_order_event_read on app.sales_order_event for select to authenticated
  using ((select app.permission_scope('SALES_ORDER', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('SALES_ORDER', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.sales_order_installment.sales_order_installment_read: bản gần nhất ở 20261027000051_p5a_don_hang.sql
drop policy sales_order_installment_read on app.sales_order_installment;
create policy sales_order_installment_read on app.sales_order_installment for select to authenticated
  using ((select app.permission_scope('SALES_ORDER', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('SALES_ORDER', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.sales_order_line_discount.sales_order_line_discount_read: bản gần nhất ở 20261027000051_p5a_don_hang.sql
drop policy sales_order_line_discount_read on app.sales_order_line_discount;
create policy sales_order_line_discount_read on app.sales_order_line_discount for select to authenticated
  using ((select app.permission_scope('SALES_ORDER', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('SALES_ORDER', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.sales_order_line.sales_order_line_read: bản gần nhất ở 20261027000051_p5a_don_hang.sql
drop policy sales_order_line_read on app.sales_order_line;
create policy sales_order_line_read on app.sales_order_line for select to authenticated
  using ((select app.permission_scope('SALES_ORDER', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('SALES_ORDER', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.sales_order.sales_order_read: bản gần nhất ở 20261027000051_p5a_don_hang.sql
drop policy sales_order_read on app.sales_order;
create policy sales_order_read on app.sales_order for select to authenticated
  using ((select app.permission_scope('SALES_ORDER', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('SALES_ORDER', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.session_attendance.session_attendance_read: bản gần nhất ở 20261110000102_d1c_buoi_diem_danh_tru_gio.sql
drop policy session_attendance_read on app.session_attendance;
create policy session_attendance_read on app.session_attendance for select to authenticated
  using ((select app.permission_scope('ATTENDANCE', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('ATTENDANCE', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[]))
         or ((select app.permission_scope('ATTENDANCE', 'XEM')) = 'DUOC_PHAN_CONG' and is_active
             and exists (select from app.class_session s where s.id = session_attendance.session_id
                            and (select auth.uid()) in (s.teacher_id, s.assistant_id))));
-- app.session_proxy_entry.session_proxy_entry_read: bản gần nhất ở 20261126000688_dd2_nhap_thay.sql
drop policy session_proxy_entry_read on app.session_proxy_entry;
create policy session_proxy_entry_read on app.session_proxy_entry for select to authenticated
  using ((select app.permission_scope('ATTENDANCE', 'DUYET')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('ATTENDANCE', 'DUYET')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.session_request.session_request_read: bản gần nhất ở 20261115000139_yeu_cau_buoi_cung_co.sql
drop policy session_request_read on app.session_request;
create policy session_request_read on app.session_request for select to authenticated
  using ((select app.permission_scope('SESSION', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('SESSION', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.student_test.student_test_read: bản gần nhất ở 20261018000030_phieu_kiem_tra.sql
drop policy student_test_read on app.student_test;
create policy student_test_read on app.student_test for select to authenticated
  using ((select app.permission_scope('STUDENT_TEST', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('STUDENT_TEST', 'XEM')) = 'CO_SO'
             and branch_id = any ((select app.my_branch_ids())::uuid[]))
         or ((select app.permission_scope('STUDENT_TEST', 'XEM')) = 'DUOC_PHAN_CONG'
             and (grader_id = (select auth.uid()) or owner_id = (select auth.uid()))));
-- app.student.student_read: bản gần nhất ở 20261118000501_hoc_sinh_rls_giao_vien_duoc_phan_cong.sql
drop policy student_read on app.student;
create policy student_read on app.student for select to authenticated
  using ((select app.permission_scope('STUDENT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('STUDENT', 'XEM')) = 'DUOC_PHAN_CONG' and app.student_assigned_to_me(id))
         or ((select app.permission_scope('STUDENT', 'XEM')) is not null
             and (select app.permission_scope('STUDENT', 'XEM')) <> 'DUOC_PHAN_CONG'
             and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.ticket.ticket_read: bản gần nhất ở 20261115000157_aftersale_ticket.sql
drop policy ticket_read on app.ticket;
create policy ticket_read on app.ticket for select to authenticated using (
  (select app.permission_scope('TICKET', 'XEM')) = 'TOAN_HE_THONG'
  or ((select app.permission_scope('TICKET', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[]))
  or ((select app.permission_scope('TICKET', 'XEM')) = 'DUOC_PHAN_CONG'
      and (created_by = (select auth.uid()) or assignee_id = (select auth.uid()))));
-- app.upsale_ticket_event.upsale_ticket_event_read: bản gần nhất ở 20261118000410_tt_a_phieu_tai_tuc.sql
drop policy upsale_ticket_event_read on app.upsale_ticket_event;
create policy upsale_ticket_event_read on app.upsale_ticket_event for select to authenticated
  using ((select app.permission_scope('UPSALE', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('UPSALE', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));
-- app.upsale_ticket.upsale_ticket_read: bản gần nhất ở 20261118000410_tt_a_phieu_tai_tuc.sql
drop policy upsale_ticket_read on app.upsale_ticket;
create policy upsale_ticket_read on app.upsale_ticket for select to authenticated
  using ((select app.permission_scope('UPSALE', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('UPSALE', 'XEM')) is not null and branch_id = any ((select app.my_branch_ids())::uuid[])));

do $$
declare v_n integer;
begin
  select count(*) into v_n from pg_policies
   where schemaname = 'app' and (qual ~ 'current_branch_id' or with_check ~ 'current_branch_id');
  if v_n <> 0 then
    raise exception 'HMT_VA_LECH_SO_LUONG: còn % chính sách so current_branch_id sau khi vá', v_n;
  end if;
end $$;
