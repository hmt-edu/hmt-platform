-- Migration 787 (Code D, 02/12/2026, thẻ D1(b), Chat duyệt và cấp số 10:20, rủi ro CAO): chọn lớp và ngày vào lớp NGAY khi tạo đơn từ báo giá.
-- Hàm mới app.create_order_from_quotation(báo giá, số dòng, điều khoản, p_line_classes jsonb): thân chép từ bản 712, thêm
--   • p_line_classes = [{line_no (số dòng BÁO GIÁ), class_id, enrol_start_date}]; chọn lớp thì cần ngày (HMT_THIEU_NGAY_VAO_LOP);
--     lớp kiểm bằng app.check_order_line_class, ngày bằng app.assert_enrol_start_date (cùng luật mig 778 ở đường cơ hội, R-GD-06, R-GD-08);
--   • chỉ dòng ghi danh (ENROL); đơn tái tục (phiếu) xếp đúng lớp của phiếu nên không nhận lớp chọn tay; dòng không thuộc báo giá bị chặn.
-- Chữ ký CŨ (3 tham số) giữ làm lớp mỏng gọi hàm mới với p_line_classes = null, nên lời gọi cũ chạy y như trước (create or replace giữ quyền gọi).
-- KHÔNG đổi bảng, cột, quyền. Hàm mới thu quyền với mọi vai ngoài người dùng đã đăng nhập, như hàm cũ.

create or replace function app.create_order_from_quotation(p_quotation_id uuid, p_line_nos integer[], p_payment_term_id uuid, p_line_classes jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_q app.quotation;
  v_opp app.opportunity;
  v_branch_code text;
  v_code text;
  v_id uuid;
  v_n integer := 0;
  l app.quotation_line;
  v_new_line uuid;
  v_picked integer := 0;
  v_constraint text;
  t app.upsale_ticket;
  v_mode text;
  v_start date;
  v_class uuid;
  v_pick jsonb;
  v_pick_start date;
  c jsonb;
begin
  select * into v_q from app.quotation where id = p_quotation_id for update;
  if v_q.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy báo giá.');
  end if;
  perform app.assert_can('SALES_ORDER', 'TAO', v_q.branch_id);
  perform app.require_feature('BAN_HANG', v_q.branch_id); -- Luật Đ173
  -- Báo giá của phiếu tái tục: cần thêm Phiếu tái tục · Sửa; không áp luật giai đoạn của cơ hội.
  if v_q.upsale_ticket_id is not null then
    t := app.assert_upsale_sales_access(v_q.upsale_ticket_id);
    -- Luật R-GD-13 (28/11): đơn từ báo giá của phiếu cũng chỉ khi phiếu ở L8.
    perform app.assert_upsale_stage_for_order(t.stage_code);
  end if;
  select * into v_opp from app.opportunity where id = v_q.opportunity_id;
  if v_opp.record_status = 'DA_GOP' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Cơ hội này đã gộp vào bản khác, không tạo đơn được.');
  end if;
  -- Luật R-TIEN-14: chỉ báo giá Đã gửi chuyển được đơn.
  if v_q.status_code <> 'DA_GUI' then
    perform app.raise_error('HMT_BAO_GIA_CHUA_GUI', 'Chỉ báo giá Đã gửi mới chuyển được thành đơn.');
  end if;
  -- Luật R-CRM-16: chưa ở L8 thì không tạo được đơn từ cơ hội.
  if t.id is null and v_opp.stage_code <> 'L8' then
    perform app.raise_error('HMT_CHUA_O_L8', 'Cơ hội cần ở L8 (phụ huynh đã thanh toán) mới tạo được đơn hàng.');
  end if;
  if p_line_nos is not null and exists (
       select from unnest(p_line_nos) n where not exists (select from app.quotation_line x where x.quotation_id = v_q.id and x.line_no = n)) then
    perform app.raise_error('HMT_DONG_KHONG_CO', 'Có dòng không thuộc báo giá này.');
  end if;
  -- 787: lớp và ngày vào lớp chọn ngay lúc tạo, theo SỐ DÒNG BÁO GIÁ ({line_no, class_id, enrol_start_date}). Chỉ nhận mảng; dòng không thuộc báo giá bị chặn.
  if p_line_classes is not null and jsonb_typeof(p_line_classes) <> 'array' then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Lớp chọn cho dòng đơn phải là danh sách.');
  end if;
  for c in select * from jsonb_array_elements(coalesce(p_line_classes, '[]'::jsonb)) loop
    if not exists (select from app.quotation_line x where x.quotation_id = v_q.id and x.line_no = nullif(c ->> 'line_no', '')::integer) then
      perform app.raise_error('HMT_DONG_KHONG_CO', 'Có dòng chọn lớp không thuộc báo giá này.');
    end if;
    -- Đơn tái tục xếp đúng lớp của phiếu (R-GD-13): không nhận lớp chọn tay.
    if t.id is not null then
      perform app.raise_error('HMT_THAM_SO_SAI', 'Đơn tái tục xếp đúng lớp của phiếu, không chọn lớp ở đây.');
    end if;
  end loop;
  select code into v_branch_code from app.branch where id = v_q.branch_id;
  v_code := app.issue_document_number('DH', v_branch_code);
  if t.id is not null then
    select c.start_date into v_start from app.upsale_order_context(t, null) c;
  end if;
  insert into app.sales_order (code, branch_id, opportunity_id, renewal_ticket_id, parent_id, quotation_id, priced_on)
  values (v_code, v_q.branch_id, v_q.opportunity_id, v_q.upsale_ticket_id, v_q.parent_id, v_q.id, v_q.priced_on)
  returning id into v_id;
  for l in select * from app.quotation_line x
            where x.quotation_id = v_q.id and (p_line_nos is null or x.line_no = any (p_line_nos)) order by x.line_no loop
    -- Luật R-TIEN-02: dòng đã nằm trong đơn đang sống thì chặn (lệnh chọn tay) hoặc bỏ qua (chọn mọi dòng).
    if exists (select from app.sales_order_line o where o.quotation_line_id = l.id and o.is_live) then
      if p_line_nos is not null then
        perform app.raise_error('HMT_DONG_DA_CO_DON', format('Dòng %s của báo giá đã nằm trong một đơn đang xử lý.', l.line_no));
      end if;
      continue;
    end if;
    v_n := v_n + 1;
    -- Đơn tái tục: dòng ghi danh vào đúng lớp của phiếu (R-GD-13).
    v_class := case when l.line_kind = 'ENROL' then t.class_id end;
    v_pick_start := null;
    if v_class is not null then
      perform app.check_order_line_class(v_n, v_class, l.package_id, v_q.branch_id);
    else
      -- 787: lớp và ngày vào lớp do người tạo chọn cho dòng này (nếu có).
      select e into v_pick from jsonb_array_elements(coalesce(p_line_classes, '[]'::jsonb)) e
       where (e ->> 'line_no')::integer = l.line_no limit 1;
      if v_pick is not null then
        if l.line_kind <> 'ENROL' then
          perform app.raise_error('HMT_THAM_SO_SAI', format('Dòng %s không phải dòng ghi danh nên không chọn lớp.', v_n));
        end if;
        v_class := nullif(v_pick ->> 'class_id', '')::uuid;
        v_pick_start := nullif(v_pick ->> 'enrol_start_date', '')::date;
        if v_class is not null then
          -- Luật R-GD-06: chọn lớp thì cần ngày vào lớp, và là ngày học được của lớp đó (cùng luật mig 778 ở đường cơ hội).
          if v_pick_start is null then
            perform app.raise_error('HMT_THIEU_NGAY_VAO_LOP', format('Dòng %s: chọn lớp thì cần ngày vào lớp.', v_n));
          end if;
          perform app.check_order_line_class(v_n, v_class, l.package_id, v_q.branch_id);
          perform app.assert_enrol_start_date(v_class, v_pick_start, format('Dòng %s', v_n));
        end if;
      end if;
    end if;
    insert into app.sales_order_line (
      order_id, line_no, line_kind, quotation_line_id, prospect_student_id, student_id, package_id, package_code, package_name,
      package_type_code, delivery_mode_code, unit_code, quantity, gifted_quantity, unit_price, gross_amount, discount_percent,
      gift_percent, discount_amount, line_total, over_cap, needs_acknowledgement, gift_policy_id, class_id, enrol_start_date)
    values (
      v_id, v_n, l.line_kind, l.id, l.prospect_student_id, l.student_id, l.package_id, l.package_code, l.package_name,
      l.package_type_code, l.delivery_mode_code, l.unit_code, l.quantity, l.gifted_quantity, l.unit_price, l.gross_amount,
      l.discount_percent, l.gift_percent, l.discount_amount, l.line_total, l.over_cap, l.needs_acknowledgement, l.gift_policy_id,
      v_class, case when t.id is not null and v_class is not null then v_start when v_class is not null then v_pick_start end)
    returning id into v_new_line;
    insert into app.sales_order_line_discount (line_id, policy_id, policy_code, policy_name, kind, applied_value, requires_approval)
    select v_new_line, d.policy_id, d.policy_code, d.policy_name, d.kind, d.applied_value, d.requires_approval
      from app.quotation_line_discount d where d.line_id = l.id;
    v_picked := v_picked + 1;
  end loop;
  if v_picked = 0 then
    perform app.raise_error('HMT_KHONG_CO_DONG_DE_CHUYEN', 'Không còn dòng nào của báo giá để chuyển thành đơn.');
  end if;
  -- Luật Đ260, R-CRM-19: điều khoản thanh toán áp ngay trong cùng giao dịch tạo đơn; điều khoản sai thì cả giao dịch lùi (không có đơn Nháp rác, mã không nhảy số).
  if p_payment_term_id is not null then
    perform app.order_apply_term(v_id, p_payment_term_id);
  end if;
  perform app.order_refresh_totals(v_id);
  -- Nhật ký (Q-145): dòng ưu đãi linh hoạt được nhập ở báo giá, kèm mã báo giá.
  perform app.order_add_event(v_id, 'TAO', null, 'NHAP', null, null, app.order_flexible_note(v_id, true));
  return jsonb_build_object('id', v_id, 'code', v_code, 'total_amount', (select total_amount from app.sales_order where id = v_id));
exception
  when unique_violation then
    -- Chỉ lỗi trùng đúng chỉ mục "một dòng báo giá không nằm trong hai đơn sống" mới đổi thành lỗi có mã; lỗi trùng khác ném lại.
    get stacked diagnostics v_constraint = constraint_name;
    if v_constraint = 'sales_order_line_quotation_live_uidx' then
      perform app.raise_error('HMT_DONG_DA_CO_DON', 'Có dòng của báo giá đã nằm trong một đơn đang xử lý.');
    end if;
    raise;
end;
$$;

-- Chữ ký cũ: lớp mỏng gọi hàm mới, không truyền lớp (đơn tạo không chọn lớp như trước).
create or replace function app.create_order_from_quotation(p_quotation_id uuid, p_line_nos integer[] default null, p_payment_term_id uuid default null)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select app.create_order_from_quotation(p_quotation_id, p_line_nos, p_payment_term_id, null::jsonb)
$$;

revoke execute on function app.create_order_from_quotation(uuid, integer[], uuid, jsonb) from public, anon;
grant execute on function app.create_order_from_quotation(uuid, integer[], uuid, jsonb) to authenticated;
