-- C-29-03 (Code C, 29/11/2026, anh Trường chốt 21:39): ai được GỬI DUYỆT phiếu thu. Luật mới R-TIEN-41 (docs/spec/04).
-- Được gửi: NGƯỜI LẬP (có quyền Phiếu thu · Tạo ở cơ sở), TRƯỞNG CƠ SỞ và KẾ TOÁN của chính cơ sở của phiếu, ADMIN. Vai khác bị chặn (HMT_KHONG_DUOC_GUI_PHIEU).
-- Áp dụng cả phiếu thu theo đơn (app.submit_receipt) và phiếu thu nợ đầu kỳ (app.submit_opening_debt_receipt, migration 251) cho thống nhất.
-- GIỮ luật hai người: người đã gửi không tự duyệt chính phiếu đó (trừ Admin, E-26-05c): không đổi, vẫn ở trigger tg_receipt_two_approvers và
-- app.approve_opening_debt_receipt (migration 683). Gửi hộ phiếu theo đơn vẫn đi tuyến duyệt của NGƯỜI LẬP (approval_route theo người lập).
-- Phiếu theo đơn (anh chốt 30/11 01:35, C-30-04): CHỈ CHẶN NGƯỜI GỬI HỘ. Người gửi KHÁC người lập thì không duyệt bước quản lý hay bước kế toán
-- của phiếu đó, trừ Admin (approve_receipt_manager, approve_receipt_accounting). Người lập tự gửi giữ như cũ (Kế toán tự lập, tự gửi vẫn tự duyệt
-- được bước kế toán). Phiếu nợ đầu kỳ giữ luật hai người cũ: người lập hoặc người gửi không tự duyệt, trừ Admin (N1, E-26-05).
-- Bước quản lý tự động khi Trưởng cơ sở tự lập, tự gửi (TU_DUYET, trong submit_receipt) không đổi.
-- Giao diện: nút Gửi lấy từ get_receipt.actions ('gui'), nên chỉ sửa ở đây; ô sửa ('sua') vẫn chỉ người lập.
select set_config('hmt.migration', 'on', false);

-- app.can_submit_receipt(phiếu) -> có được gửi duyệt không (luật R-TIEN-41). Dùng chung cho hai hàm gửi và get_receipt.actions. Không cấp cho người dùng.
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
      or (p_receipt.branch_id is not distinct from app.current_branch_id()
          and app.has_role_or_admin(array['BRANCH_MANAGER', 'ACCOUNTANT'])
          and app.can_see_branch_wide('RECEIPT', 'XEM', p_receipt.branch_id))
    );
$$;
revoke execute on function app.can_submit_receipt(app.receipt) from public, anon, authenticated;

-- app.assert_can_submit_receipt(phiếu): chặn bằng mã lỗi và câu tiếng Việt khi không được gửi (R-TIEN-41). Không cấp cho người dùng.
create or replace function app.assert_can_submit_receipt(p_receipt app.receipt)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not app.can_submit_receipt(p_receipt) then
    perform app.raise_error('HMT_KHONG_DUOC_GUI_PHIEU',
      'Chỉ người lập, Trưởng cơ sở, Kế toán của cơ sở này hoặc Admin được gửi duyệt phiếu thu.');
  end if;
end;
$$;
revoke execute on function app.assert_can_submit_receipt(app.receipt) from public, anon, authenticated;

-- submit_receipt: chép bản 20261116000252, chỉ thay luật «chỉ người lập gửi» (assert_can Tạo + HMT_KHONG_PHAI_NGUOI_LAP) bằng R-TIEN-41.
create or replace function app.submit_receipt(p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.receipt;
  v_o app.sales_order;
  v_route text;
  v_approver uuid;
  v_auto boolean;
begin
  select * into r from app.receipt where id = p_id for update;
  if r.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu thu.');
  end if;
  -- R-V2-15 (TC-02): phiếu thu nợ đầu kỳ gửi thẳng Kế toán, KHÔNG qua quản lý trực tiếp; hàm riêng làm việc này.
  if r.is_opening_debt then
    perform app.submit_opening_debt_receipt(p_id);
    return jsonb_build_object('id', p_id, 'approver_id', null, 'route', null, 'status', 'CHO_KE_TOAN', 'auto_approved', false);
  end if;
  -- Luật R-TIEN-41 (29/11 anh chốt): người lập, Trưởng cơ sở, Kế toán của cơ sở, Admin được gửi; vai khác bị chặn.
  perform app.assert_can_submit_receipt(r);
  perform app.require_feature('BAN_HANG', r.branch_id);
  if r.status_code <> 'NHAP' then
    perform app.raise_error('HMT_SAI_TRANG_THAI', 'Chỉ gửi được phiếu thu Nháp.');
  end if;
  select * into v_o from app.sales_order where id = r.order_id;
  if v_o.status_code <> 'DA_DUYET' then
    perform app.raise_error('HMT_DON_CHUA_DUYET', 'Đơn hàng không còn ở trạng thái đã duyệt.');
  end if;
  -- Kiểm lại số tiền với phần còn thu được (các phiếu khác có thể đã gửi từ lúc lập).
  perform app.receipt_normalize(v_o, jsonb_build_object('amount', r.amount, 'payment_method_code', r.payment_method_code,
            'paid_on', r.paid_on, 'collect_branch_id', r.collect_branch_id, 'receiver_id', r.receiver_id, 'target_line_id', r.target_line_id), r.id);
  select x.route, x.approver_id into v_route, v_approver from app.approval_route(r.created_by, r.branch_id, 'PHIEU_THU') x;
  -- Luật Q-63 (anh chốt 07/11): người duyệt đã chốt đang bị KHOÁ thì nói rõ, KHÁC với người duyệt thiếu quyền (câu bên dưới giữ nguyên).
  if v_approver is not null and exists (select from app.user_account a where a.id = v_approver and a.is_locked) then
    perform app.raise_error('HMT_NGUOI_DUYET_BI_KHOA',
      'Quản lý trực tiếp của người lập đang bị khoá nên chưa trình được. Nhờ Admin mở khoá hoặc đặt lại Quản lý trực tiếp.');
  end if;
  if v_route <> 'TRUONG_CS' and not app.user_can_at_branch(v_approver, 'RECEIPT', 'DUYET', r.branch_id) then
    perform app.raise_error('HMT_NGUOI_DUYET_THIEU_QUYEN',
      'Quản lý trực tiếp của người lập chưa có quyền Duyệt phiếu thu ở cơ sở này nên chưa gửi được. Nhờ Admin đặt lại Quản lý trực tiếp hoặc cấp quyền.');
  end if;
  update app.receipt set status_code = 'DA_GUI', approval_route = v_route, assigned_approver_id = v_approver,
         submitted_at = now(), submitted_by = auth.uid() where id = p_id;
  -- Luật Q-58 (anh chốt 07/11, giống đơn Q-29): gửi lại mà chưa sửa gì từ lần bị từ chối thì sự kiện Gửi ghi rõ (không chặn, hộp xác nhận ở giao diện).
  perform app.receipt_add_event(p_id, 'GUI', 'NHAP', 'DA_GUI',
                                case when app.receipt_resubmitted_unedited(p_id) then 'Gửi lại, chưa sửa từ lần bị từ chối' end);
  -- Trưởng cơ sở lập và chính họ gửi: tự duyệt bước quản lý ngay, trong cùng giao dịch.
  v_auto := v_route = 'TU_DUYET' and r.created_by is not distinct from auth.uid();
  if v_auto then
    perform app.receipt_manager_step_done(p_id, 'TU_DUYET_QL');
  end if;
  return jsonb_build_object('id', p_id, 'approver_id', v_approver, 'route', v_route,
                            'status', case when v_auto then 'CHO_KE_TOAN' else 'DA_GUI' end, 'auto_approved', v_auto);
end;
$$;

-- submit_opening_debt_receipt: chép bản 20261116000251, chỉ thay assert_can Tạo bằng R-TIEN-41 (trước đây ai có Phiếu thu · Tạo ở cơ sở cũng gửi hộ được).
create or replace function app.submit_opening_debt_receipt(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.receipt;
begin
  select * into r from app.receipt where id = p_id for update;
  if r.id is null or not r.is_opening_debt then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu thu nợ đầu kỳ.');
  end if;
  -- Luật R-TIEN-41 (29/11 anh chốt): người lập, Trưởng cơ sở, Kế toán của cơ sở, Admin được gửi; vai khác bị chặn.
  perform app.assert_can_submit_receipt(r);
  perform app.require_feature('BAN_HANG', r.branch_id);
  if not app.get_setting_bool('opening_debt_receipt_enabled', r.branch_id) then
    perform app.raise_error('HMT_TINH_NANG_TAT', 'Thu nợ đầu kỳ chưa được bật cho cơ sở này.');
  end if;
  if r.status_code <> 'NHAP' then
    perform app.raise_error('HMT_SAI_TRANG_THAI', 'Chỉ gửi được phiếu thu Nháp.');
  end if;
  -- Luật R-V2-15: kiểm lại không vượt nợ còn lại (nợ có thể đã đổi từ lúc tạo).
  if r.amount > app.opening_debt_remaining(r.parent_id, r.id) then
    perform app.raise_error('HMT_SO_TIEN_VUOT', 'Số tiền vượt nợ đầu kỳ còn lại của phụ huynh.');
  end if;
  -- approval_route để trống: không có bước quản lý (R-V2-15), không có người duyệt chốt.
  update app.receipt set status_code = 'CHO_KE_TOAN', submitted_at = now(), submitted_by = auth.uid() where id = p_id;
  perform app.receipt_add_event(p_id, 'GUI', 'NHAP', 'CHO_KE_TOAN', 'Thu nợ đầu kỳ: gửi thẳng Kế toán');
end;
$$;

-- app.receipt_is_own_submission(phiếu) -> người đang gọi không được duyệt phiếu này vì chính mình gửi (không phải Admin):
--   phiếu theo đơn: người đang gọi là người GỬI HỘ (người gửi khác người lập; R-TIEN-41, anh chốt 30/11 01:35);
--   phiếu nợ đầu kỳ: người đang gọi là người lập hoặc người gửi (R-V2-15 N1, E-26-05c). Không cấp cho người dùng.
create or replace function app.receipt_is_own_submission(p_receipt app.receipt)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
           when p_receipt.is_opening_debt then
             p_receipt.submitted_by is not distinct from (select auth.uid()) or p_receipt.created_by is not distinct from (select auth.uid())
           else
             p_receipt.submitted_by is not distinct from (select auth.uid()) and p_receipt.submitted_by is distinct from p_receipt.created_by
         end
     and not app.has_role_or_admin('{}');
$$;
revoke execute on function app.receipt_is_own_submission(app.receipt) from public, anon, authenticated;

-- app.assert_not_own_submission(phiếu): chặn người gửi hộ (phiếu nợ đầu kỳ: người lập, người gửi) tự duyệt (R-TIEN-41). Không cấp cho người dùng.
create or replace function app.assert_not_own_submission(p_receipt app.receipt)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if app.receipt_is_own_submission(p_receipt) then
    perform app.raise_error('HMT_CUNG_NGUOI_DUYET_HAI_BUOC',
      'Người gửi hộ phiếu thu không tự duyệt phiếu đó. Nhờ người khác duyệt.');
  end if;
end;
$$;
revoke execute on function app.assert_not_own_submission(app.receipt) from public, anon, authenticated;

-- approve_receipt_manager: chép bản 20261126000683, chỉ thêm chặn người gửi hộ tự duyệt (R-TIEN-41).
create or replace function app.approve_receipt_manager(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.receipt;
begin
  select * into r from app.receipt where id = p_id for update;
  if r.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu thu.');
  end if;
  perform app.assert_can('RECEIPT', 'DUYET', r.branch_id);
  if r.status_code <> 'DA_GUI' then
    perform app.raise_error('HMT_SAI_TRANG_THAI', 'Chỉ duyệt bước quản lý được phiếu thu Đã gửi.');
  end if;
  if not app.can_approve_as_manager(r.created_by, 'PHIEU_THU', r.assigned_approver_id, r.approval_route, r.branch_id) then
    perform app.raise_error('HMT_KHONG_PHAI_NGUOI_DUYET', 'Phiếu thu này do người duyệt đã chốt lúc gửi duyệt (hoặc Admin duyệt thay).');
  end if;
  -- Luật R-TIEN-41 (30/11 01:35): người gửi hộ (khác người lập) không duyệt bước quản lý của chính phiếu đó, trừ Admin.
  perform app.assert_not_own_submission(r);
  perform app.receipt_manager_step_done(p_id, 'DUYET_QL');
end;
$$;

-- approve_receipt_accounting: chép bản 20261116000252, chỉ thêm chặn người gửi hộ tự duyệt (R-TIEN-41). Phiếu nợ đầu kỳ vẫn chuyển sang hàm riêng (đã chặn N1).
create or replace function app.approve_receipt_accounting(p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.receipt;
  v_o app.sales_order;
  v_code text;
  v_money uuid;
  v_branch_code text;
  v_up uuid;
begin
  select * into r from app.receipt where id = p_id for update;
  if r.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu thu.');
  end if;
  -- R-V2-15 (TC-02): phiếu thu nợ đầu kỳ (không đơn) do hàm riêng duyệt: khoản KTV không đơn, giảm nợ đầu kỳ, không cấp giờ.
  if r.is_opening_debt then
    return app.approve_opening_debt_receipt(p_id);
  end if;
  perform app.assert_can('ACCOUNTING', 'DUYET', r.branch_id);
  if r.status_code <> 'CHO_KE_TOAN' then
    perform app.raise_error('HMT_SAI_TRANG_THAI', 'Chỉ duyệt được phiếu thu Chờ kế toán.');
  end if;
  -- Luật R-TIEN-41 (30/11 01:35): người gửi hộ (khác người lập) không duyệt bước kế toán của chính phiếu đó, trừ Admin.
  perform app.assert_not_own_submission(r);
  select * into v_o from app.sales_order where id = r.order_id for update;
  if r.amount > v_o.total_amount - app.order_paid_amount(v_o.id) then
    perform app.raise_error('HMT_SO_TIEN_VUOT', 'Số tiền phiếu vượt phần còn lại của đơn.');
  end if;
  select code into v_branch_code from app.branch where id = r.branch_id;
  v_code := app.issue_document_number('KTV', v_branch_code);
  insert into app.money_in (code, receipt_id, order_id, parent_id, branch_id, amount)
  values (v_code, r.id, r.order_id, r.parent_id, r.branch_id, r.amount)
  returning id into v_money;
  perform app.allocate_money_in(v_money, r.order_id, r.amount, r.target_line_id, r.branch_id);
  update app.receipt set status_code = 'DA_DUYET', accountant_approved_at = now(), accountant_approved_by = auth.uid() where id = p_id;
  perform app.receipt_add_event(p_id, 'DUYET_KT', 'CHO_KE_TOAN', 'DA_DUYET');
  perform app.create_enrollments_for_order(r.order_id);
  -- Luật R-CRM-17: cơ hội L8A/L8B có ít nhất một đơn Đã duyệt và KHÔNG còn đơn Đã duyệt nào chưa thu đủ thì lên L8C.
  if v_o.opportunity_id is not null then
    update app.opportunity op
       set substage_code = 'L8C'
     where op.id = v_o.opportunity_id
       and op.stage_code = 'L8'
       and op.substage_code in ('L8A', 'L8B')
       and exists (select from app.sales_order s where s.opportunity_id = op.id and s.status_code = 'DA_DUYET')
       and not exists (select from app.sales_order s
                        where s.opportunity_id = op.id and s.status_code = 'DA_DUYET'
                          and app.order_paid_amount(s.id) < s.total_amount)
    returning op.id into v_up;
    -- Sửa lệch luật (a): lên L8C do hệ thống thì ghi một dòng vào Ghi chú và hoạt động của cơ hội (ngoài nhật ký thao tác).
    if v_up is not null then
      perform app.add_system_note('OPPORTUNITY', v_up, 'Hệ thống chuyển L8C: mọi đơn đã duyệt của cơ hội đều thu đủ.');
    end if;
  end if;
  return jsonb_build_object('id', p_id, 'money_in_id', v_money, 'money_in_code', v_code,
                            'paid', app.order_paid_amount(v_o.id), 'remaining', v_o.total_amount - app.order_paid_amount(v_o.id));
end;
$$;

-- get_receipt: chép bản 20261121000582, chỉ tách 'gui' khỏi 'sua': 'sua' vẫn chỉ người lập, 'gui' theo R-TIEN-41.
create or replace function app.get_receipt(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r app.receipt;
  v_o app.sales_order;
  v_actions text[] := array[]::text[];
  v_me uuid := auth.uid();
begin
  select * into r from app.receipt where id = p_id;
  if r.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu thu.');
  end if;
  perform app.assert_can_wide('RECEIPT', 'XEM', r.branch_id);
  if r.order_id is not null then
    select * into v_o from app.sales_order where id = r.order_id;
  end if;
  if r.status_code = 'NHAP' and r.created_by is not distinct from v_me and app.can_see_branch_wide('RECEIPT', 'TAO', r.branch_id) then
    v_actions := v_actions || array['sua'];
  end if;
  -- Luật R-TIEN-41: nút Gửi cho người lập, Trưởng cơ sở, Kế toán của cơ sở, Admin.
  if r.status_code = 'NHAP' and app.can_submit_receipt(r) then
    v_actions := v_actions || array['gui'];
  end if;
  -- Luật R-TIEN-41, R-V2-15 N1: người gửi hộ không thấy nút duyệt phiếu đó (trừ Admin); phiếu nợ đầu kỳ: người lập, người gửi.
  if r.status_code = 'DA_GUI' and app.can_see_branch_wide('RECEIPT', 'DUYET', r.branch_id)
     and app.can_approve_as_manager(r.created_by, 'PHIEU_THU', r.assigned_approver_id, r.approval_route, r.branch_id) then
    -- Người gửi hộ không duyệt, nhưng vẫn Từ chối được (đưa phiếu về Nháp; reject_receipt cho phép), Ra soát RS-30-02.
    if not app.receipt_is_own_submission(r) then
      v_actions := v_actions || array['duyet_quan_ly'];
    end if;
    v_actions := v_actions || array['tu_choi'];
  end if;
  if r.status_code = 'CHO_KE_TOAN' and app.can_see_branch_wide('ACCOUNTING', 'DUYET', r.branch_id) then
    if not app.receipt_is_own_submission(r) then
      v_actions := v_actions || array['duyet_ke_toan'];
    end if;
    v_actions := v_actions || array['tu_choi'];
  end if;
  if r.status_code in ('NHAP', 'DA_GUI', 'CHO_KE_TOAN')
     and (r.created_by is not distinct from v_me and app.can_see_branch_wide('RECEIPT', 'TAO', r.branch_id) or app.can_see_branch_wide('RECEIPT', 'HUY', r.branch_id)) then
    v_actions := v_actions || array['huy'];
  end if;
  return jsonb_build_object(
    'id', r.id, 'code', r.code, 'status_code', r.status_code,
    'status', (select c.name from app.catalog_item c where c.catalog_code = 'RECEIPT_STATUS' and c.code = r.status_code),
    'is_opening_debt', r.is_opening_debt,
    'opening_student', (select jsonb_build_object('id', s.id, 'code', s.code, 'name', s.full_name) from app.student s where s.id = r.opening_debt_student_id),
    'order', case when r.order_id is null then null else jsonb_build_object('id', v_o.id, 'code', v_o.code, 'total_amount', v_o.total_amount, 'status_code', v_o.status_code) end,
    'parent', (select jsonb_build_object('id', p.id, 'code', p.code, 'name', p.full_name, 'phone', p.phone) from app.parent p where p.id = r.parent_id),
    'amount', r.amount, 'payment_method_code', r.payment_method_code,
    'payment_method', (select c.name from app.catalog_item c where c.catalog_code = 'PAYMENT_METHOD' and c.code = r.payment_method_code),
    'txn_ref', r.txn_ref, 'paid_on', r.paid_on, 'note', r.note, 'target_line_id', r.target_line_id,
    -- C91 (TC-17): tài khoản nhận tiền (danh mục RECEIVING_ACCOUNT, tuỳ chọn) và tên hiển thị.
    'receiving_account_code', r.receiving_account_code,
    'receiving_account', (select c.name from app.catalog_item c where c.catalog_code = 'RECEIVING_ACCOUNT' and c.code = r.receiving_account_code),
    'branch_code', (select code from app.branch where id = r.branch_id), 'collect_branch_id', r.collect_branch_id,
    'collect_branch_code', (select code from app.branch where id = r.collect_branch_id),
    'receiver_id', r.receiver_id, 'receiver_name', app.staff_display_name(r.receiver_id),
    'created_at', r.created_at, 'created_by', r.created_by, 'created_by_name', app.staff_display_name(r.created_by),
    'approver_name', app.staff_display_name(r.assigned_approver_id), 'approval_route', r.approval_route,
    'submitted_at', r.submitted_at, 'manager_approved_at', r.manager_approved_at, 'accountant_approved_at', r.accountant_approved_at,
    'cancel_reason', (select c.name from app.catalog_item c where c.catalog_code = 'RECEIPT_CANCEL_REASON' and c.code = r.cancel_reason_code),
    'cancel_note', r.cancel_note, 'cancelled_at', r.cancelled_at,
    'payment', case when r.order_id is null then jsonb_build_object('opening_debt_remaining', app.opening_debt_remaining(r.parent_id, r.id)) else app.order_payment_summary(r.order_id) end,
    'actions', to_jsonb(v_actions),
    'events', coalesce((select jsonb_agg(jsonb_build_object('event_code', e.event_code, 'from_status', e.from_status, 'to_status', e.to_status,
                                                            'note', e.note, 'at', e.created_at, 'by_name', app.staff_display_name(e.created_by))
                                         order by e.seq) from app.receipt_event e where e.receipt_id = r.id), '[]'::jsonb),
    'money_in', (select jsonb_build_object('code', m.code, 'amount', m.amount,
                   'allocations', (select coalesce(jsonb_agg(jsonb_build_object('line_no', l.line_no, 'package_name', l.package_name, 'amount', a.amount)
                                                             order by l.line_no), '[]'::jsonb)
                                     from app.money_in_allocation a join app.sales_order_line l on l.id = a.order_line_id where a.money_in_id = m.id))
                   from app.money_in m where m.receipt_id = r.id));
end;
$$;
select set_config('hmt.migration', '', false);
