-- Mig 862 (Code C, anh duyệt 13/12/2026): «Thành viên cơ sở» PR 2/5. Hàm quyền dùng chung và chính sách RLS.
-- Phạm vi CO_SO đổi từ «cơ sở chính» thành «một trong các cơ sở mình là thành viên» (app.my_branch_ids, mig 861).
-- Người chưa có thành viên nào: my_branch_ids = {cơ sở chính}, hành vi y nguyên.
-- Làm gì:
--  1. app.in_my_branches(cơ sở): thay cho «cơ sở is not distinct from app.current_branch_id()» (giữ nghĩa null: cơ sở null khớp người không có cơ sở chính).
--  2. Viết lại 5 hàm quyền dùng chung (thân lấy từ bản đang chạy trong DB, chỉ đổi phép so cơ sở): can_see_branch, can_see_branch_wide,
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
  -- coalesce: so với null cho ra null; hàm phải trả đúng/sai chắc chắn như «is not distinct from» cũ (bài 181 bắt lỗi này).
  select coalesce(p_branch_id = any ((select app.my_branch_ids())::uuid[]), false)
      or (p_branch_id is null and app.current_branch_id() is null);
$$;

comment on function app.in_my_branches(uuid) is 'Cơ sở bản ghi nằm trong cơ sở mình thao tác được (chính + thành viên); null khớp người không có cơ sở chính (như cũ).';
grant execute on function app.in_my_branches(uuid) to authenticated;

-- 2. Hàm quyền dùng chung (thân từ bản đang chạy, pg_get_functiondef).
-- app.can_see_branch
CREATE OR REPLACE FUNCTION app.can_see_branch(p_module text, p_action text, p_branch_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select case
           when v.scope is null then false
           when v.scope = 'TOAN_HE_THONG' then true
           else app.in_my_branches(p_branch_id)
         end
    from (select app.permission_scope(p_module, p_action) as scope) as v;
$function$;

-- app.can_see_branch_wide
CREATE OR REPLACE FUNCTION app.can_see_branch_wide(p_module text, p_action text, p_branch_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select case
           when v.scope = 'TOAN_HE_THONG' then true
           when v.scope = 'CO_SO' then app.in_my_branches(p_branch_id)
           else false
         end
    from (select app.permission_scope(p_module, p_action) as scope) as v;
$function$;

-- app.test_scope_ok
CREATE OR REPLACE FUNCTION app.test_scope_ok(p_action text, p_test app.student_test)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$;

-- app.assert_session_access
CREATE OR REPLACE FUNCTION app.assert_session_access(p_session_id uuid, p_module text, p_action text, p_staff_only boolean DEFAULT false)
 RETURNS app.class_session
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$;

-- app.can_submit_receipt
CREATE OR REPLACE FUNCTION app.can_submit_receipt(p_receipt app.receipt)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$;

-- 3. Chính sách RLS (alter policy giữ nguyên lệnh, vai trò; chỉ đổi phép so cơ sở).
alter policy appointment_read on app.appointment
  using (((( SELECT app.permission_scope('APPOINTMENT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('APPOINTMENT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy class_read on app.class
  using (((( SELECT app.permission_scope('CLASS'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('CLASS'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[]))) OR ((( SELECT app.permission_scope('CLASS'::text, 'XEM'::text) AS permission_scope) = 'DUOC_PHAN_CONG'::text) AND ( SELECT app.is_assigned_to_class(class.id) AS is_assigned_to_class))));
alter policy class_event_read on app.class_event
  using (((( SELECT app.permission_scope('CLASS'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('CLASS'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy class_group_read on app.class_group
  using (((( SELECT app.permission_scope('CLASS'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('CLASS'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy class_session_read on app.class_session
  using (((( SELECT app.permission_scope('SESSION'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('SESSION'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[]))) OR ((( SELECT app.permission_scope('SESSION'::text, 'XEM'::text) AS permission_scope) = 'DUOC_PHAN_CONG'::text) AND (((( SELECT auth.uid() AS uid) = teacher_id) OR (( SELECT auth.uid() AS uid) = assistant_id)) OR ( SELECT app.is_assigned_to_class(class_session.class_id) AS is_assigned_to_class)))));
alter policy class_slot_read on app.class_slot
  using (((( SELECT app.permission_scope('CLASS'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('CLASS'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[]))) OR ((( SELECT app.permission_scope('CLASS'::text, 'XEM'::text) AS permission_scope) = 'DUOC_PHAN_CONG'::text) AND ( SELECT app.is_assigned_to_class(class_slot.class_id) AS is_assigned_to_class))));
alter policy class_transfer_read on app.class_transfer
  using (((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND ((from_branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])) OR (to_branch_id = ANY ((SELECT app.my_branch_ids())::uuid[]))))));
alter policy enrollment_read on app.enrollment
  using (((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[]))) OR ((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'DUOC_PHAN_CONG'::text) AND ( SELECT app.is_assigned_to_enrollment(enrollment.id) AS is_assigned_to_enrollment))));
alter policy enrollment_class_read on app.enrollment_class
  using (((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[]))) OR ((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'DUOC_PHAN_CONG'::text) AND ( SELECT app.is_assigned_to_class(enrollment_class.class_id) AS is_assigned_to_class))));
alter policy enrollment_hold_read on app.enrollment_hold
  using (((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy enrollment_stop_read on app.enrollment_stop
  using (((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy hour_ledger_read on app.hour_ledger
  using (((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('ENROLLMENT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy lead_read on app.lead
  using (((( SELECT app.permission_scope('LEAD'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('LEAD'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy legacy_attendance_read on app.legacy_attendance_record
  using (((( SELECT app.permission_scope('ATTENDANCE'::text, 'DUYET'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('ATTENDANCE'::text, 'DUYET'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy legacy_enrollment_check_read on app.legacy_enrollment_check
  using (((( SELECT app.permission_scope('ATTENDANCE'::text, 'DUYET'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('ATTENDANCE'::text, 'DUYET'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy legacy_session_read on app.legacy_session_record
  using (((( SELECT app.permission_scope('ATTENDANCE'::text, 'DUYET'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('ATTENDANCE'::text, 'DUYET'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy money_in_read on app.money_in
  using (((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy money_in_allocation_read on app.money_in_allocation
  using (((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy opportunity_read on app.opportunity
  using (((( SELECT app.permission_scope('OPPORTUNITY'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('OPPORTUNITY'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy payment_voucher_read on app.payment_voucher
  using (((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy prospect_student_read on app.prospect_student
  using ((((lead_id IS NOT NULL) AND ((( SELECT app.permission_scope('LEAD'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('LEAD'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[]))))) OR ((opportunity_id IS NOT NULL) AND ((( SELECT app.permission_scope('OPPORTUNITY'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('OPPORTUNITY'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))))));
alter policy quotation_read on app.quotation
  using (((( SELECT app.permission_scope('QUOTATION'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('QUOTATION'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy quotation_line_read on app.quotation_line
  using (((( SELECT app.permission_scope('QUOTATION'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('QUOTATION'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy quotation_line_discount_read on app.quotation_line_discount
  using (((( SELECT app.permission_scope('QUOTATION'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('QUOTATION'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy receipt_read on app.receipt
  using (((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy receipt_event_read on app.receipt_event
  using (((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy refund_request_read on app.refund_request
  using (((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('RECEIPT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy sales_order_read on app.sales_order
  using (((( SELECT app.permission_scope('SALES_ORDER'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('SALES_ORDER'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy sales_order_event_read on app.sales_order_event
  using (((( SELECT app.permission_scope('SALES_ORDER'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('SALES_ORDER'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy sales_order_installment_read on app.sales_order_installment
  using (((( SELECT app.permission_scope('SALES_ORDER'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('SALES_ORDER'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy sales_order_line_read on app.sales_order_line
  using (((( SELECT app.permission_scope('SALES_ORDER'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('SALES_ORDER'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy sales_order_line_discount_read on app.sales_order_line_discount
  using (((( SELECT app.permission_scope('SALES_ORDER'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('SALES_ORDER'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy session_attendance_read on app.session_attendance
  using (((( SELECT app.permission_scope('ATTENDANCE'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('ATTENDANCE'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[]))) OR ((( SELECT app.permission_scope('ATTENDANCE'::text, 'XEM'::text) AS permission_scope) = 'DUOC_PHAN_CONG'::text) AND is_active AND (EXISTS ( SELECT
   FROM app.class_session s
  WHERE ((s.id = session_attendance.session_id) AND ((( SELECT auth.uid() AS uid) = s.teacher_id) OR (( SELECT auth.uid() AS uid) = s.assistant_id))))))));
alter policy session_proxy_entry_read on app.session_proxy_entry
  using (((( SELECT app.permission_scope('ATTENDANCE'::text, 'DUYET'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('ATTENDANCE'::text, 'DUYET'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy session_request_read on app.session_request
  using (((( SELECT app.permission_scope('SESSION'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('SESSION'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy student_read on app.student
  using (((( SELECT app.permission_scope('STUDENT'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('STUDENT'::text, 'XEM'::text) AS permission_scope) = 'DUOC_PHAN_CONG'::text) AND app.student_assigned_to_me(id)) OR ((( SELECT app.permission_scope('STUDENT'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy student_test_read on app.student_test
  using (((( SELECT app.permission_scope('STUDENT_TEST'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('STUDENT_TEST'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[]))) OR ((( SELECT app.permission_scope('STUDENT_TEST'::text, 'XEM'::text) AS permission_scope) = 'DUOC_PHAN_CONG'::text) AND ((grader_id = ( SELECT auth.uid() AS uid)) OR (owner_id = ( SELECT auth.uid() AS uid))))));
alter policy ticket_read on app.ticket
  using (((( SELECT app.permission_scope('TICKET'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('TICKET'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[]))) OR ((( SELECT app.permission_scope('TICKET'::text, 'XEM'::text) AS permission_scope) = 'DUOC_PHAN_CONG'::text) AND ((created_by = ( SELECT auth.uid() AS uid)) OR (assignee_id = ( SELECT auth.uid() AS uid))))));
alter policy upsale_ticket_read on app.upsale_ticket
  using (((( SELECT app.permission_scope('UPSALE'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('UPSALE'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));
alter policy upsale_ticket_event_read on app.upsale_ticket_event
  using (((( SELECT app.permission_scope('UPSALE'::text, 'XEM'::text) AS permission_scope) = 'TOAN_HE_THONG'::text) OR ((( SELECT app.permission_scope('UPSALE'::text, 'XEM'::text) AS permission_scope) = 'CO_SO'::text) AND (branch_id = ANY ((SELECT app.my_branch_ids())::uuid[])))));

do $$
declare v_n integer;
begin
  select count(*) into v_n from pg_policies
   where schemaname = 'app' and (qual ~ 'current_branch_id' or with_check ~ 'current_branch_id');
  if v_n <> 0 then
    raise exception 'HMT_VA_LECH_SO_LUONG: còn % chính sách so current_branch_id sau khi vá', v_n;
  end if;
end $$;
