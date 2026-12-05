-- C-1205-02 (anh Trường chốt 05/12/2026; rủi ro CAO: luật lõi bán hàng, dữ liệu cũ). L8 của CƠ HỘI đổi sang THUẦN tiến độ đơn hàng, giống L8 của phiếu tái tục
-- (migration 713). Bỏ nghĩa tiền «đặt cọc, trả góp, đóng đủ» và hộp chọn tay; hệ thống tự đặt:
--   L8A Chưa lên đơn · L8B Đã lên đơn, chờ duyệt (có đơn Nháp, Đã trình hoặc Chờ duyệt) · L8C Đơn đã duyệt (mọi đơn còn sống, khác Huỷ, đều Đã duyệt).
-- Thay R-CRM-16 (chọn nhóm con và xác nhận), R-CRM-17 (tự lên L8C khi thu đủ) và bỏ R-CRM-18 (cảnh báo lệch khi đặt tay L8C thiếu tiền).
-- Không đụng danh mục UPSALE_SUBSTAGE của tái tục.
select set_config('hmt.migration', 'on', false);

-- (1) Nhãn mới của OPP_SUBSTAGE (mã giữ nguyên, vẫn khoá).
update app.catalog_item set name = v.name
  from (values ('L8A', 'Chưa lên đơn'), ('L8B', 'Đã lên đơn, chờ duyệt'), ('L8C', 'Đơn đã duyệt')) v (code, name)
 where catalog_item.catalog_code = 'OPP_SUBSTAGE' and catalog_item.code = v.code;

-- (2) app.opp_l8_substage(cơ hội): nhóm con L8 theo đơn của cơ hội. Luật R-CRM-17 (05/12): không có đơn còn sống (khác Huỷ) là L8A; mọi đơn còn sống đã duyệt là
-- L8C; còn lại là L8B. Nội bộ.
create function app.opp_l8_substage(p_opportunity_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when count(*) = 0 then 'L8A' when bool_and(o.status_code = 'DA_DUYET') then 'L8C' else 'L8B' end
    from app.sales_order o where o.opportunity_id = p_opportunity_id and o.status_code <> 'HUY';
$$;
revoke execute on function app.opp_l8_substage(uuid) from public, anon, authenticated;

-- (3) app.opp_sync_l8(cơ hội): cơ hội đang ở L8 thì đặt nhóm con theo đơn. Chỉ đi tới (L8A, L8B, L8C), không lùi khi huỷ đơn; ghi dòng «Hệ thống chuyển L8B/L8C»
-- vào Ghi chú và hoạt động. Nội bộ: gọi từ trigger của đơn hàng, cùng giao dịch lúc tạo, trình, duyệt, huỷ đơn.
create function app.opp_sync_l8(p_opportunity_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  o app.opportunity;
  v_sub text;
begin
  select * into o from app.opportunity where id = p_opportunity_id for update;
  if o.id is null or o.stage_code <> 'L8' then
    return;
  end if;
  v_sub := app.opp_l8_substage(o.id);
  if v_sub <= coalesce(o.substage_code, '') then
    return;
  end if;
  update app.opportunity set substage_code = v_sub where id = o.id;
  perform app.add_system_note('OPPORTUNITY', o.id, 'Hệ thống chuyển ' || v_sub || ' theo tiến độ đơn hàng.');
end;
$$;
revoke execute on function app.opp_sync_l8(uuid) from public, anon, authenticated;

-- (4) Trigger trên đơn hàng: mọi đường tạo hoặc đổi trạng thái đơn gắn cơ hội (tạo từ cơ hội, từ báo giá, nhập tay) đều đồng bộ L8.
create function app.tg_sales_order_opp_l8()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app.opp_sync_l8(new.opportunity_id);
  return null;
end;
$$;
revoke execute on function app.tg_sales_order_opp_l8() from public, anon, authenticated;
create trigger sales_order_opp_l8 after insert or update of status_code, opportunity_id on app.sales_order
  for each row when (new.opportunity_id is not null) execute function app.tg_sales_order_opp_l8();

-- (5) app.change_opportunity_stage: sang L8 đặt nhóm con theo đơn (không hỏi, bỏ qua nhóm con gửi lên); không đổi tay nhóm con L8. Phần còn lại chép nguyên bản
-- migration 072 (R-CRM-02 chỉ đi tới và «L8 không hoàn tác» vẫn giữ).
create or replace function app.change_opportunity_stage(p_id uuid, p_stage_code text, p_substage_code text DEFAULT NULL::text, p_skip_reason_code text DEFAULT NULL::text, p_skip_note text DEFAULT NULL::text, p_confirm_l8 boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_opp app.opportunity;
  v_old_order integer;
  v_new_order integer;
  v_l5_order integer;
  v_state record;
  v_missing text[] := array[]::text[];
  v_first app.prospect_student_v;
  v_skip_code text;
  v_skip_note text;
  v_substage text := p_substage_code;
begin
  select * into v_opp from app.opportunity where id = p_id for update;
  if v_opp.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ hội.');
  end if;
  perform app.assert_can('OPPORTUNITY', 'SUA', v_opp.branch_id);
  if v_opp.record_status = 'DA_GOP' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Cơ hội này đã gộp vào bản khác, chỉ xem được.');
  end if;
  perform app.assert_catalog_code_active('OPP_STAGE', p_stage_code);
  if p_substage_code is not null then
    perform app.assert_catalog_code_active('OPP_SUBSTAGE', p_substage_code);
  end if;

  -- Luật (anh chốt 05/11): cơ hội nạp từ dữ liệu cũ còn thiếu tên hoặc năm sinh em phải bổ sung trước các bước tiến tới ghi danh.
  -- Đóng cơ hội (khách không mua, ngừng chăm sóc: nhóm con L7M đến L7S, PH từ chối, không còn nhu cầu, con không muốn học) luôn được, kể cả còn dấu.
  if v_opp.student_info_missing and not (p_stage_code = 'L7' and p_substage_code in ('L7M', 'L7N', 'L7O', 'L7P', 'L7Q', 'L7R', 'L7S')) then
    select * into v_first from app.prospect_student_v where opportunity_id = v_opp.id order by position limit 1;
    if v_first.full_name is null or v_first.birth_year is null then
      perform app.raise_error('HMT_THIEU_THONG_TIN_EM',
        'Cơ hội nạp từ dữ liệu cũ còn thiếu tên hoặc năm sinh em. Bổ sung trước khi tiến tới ghi danh (đóng cơ hội thì không cần).');
    end if;
  end if;

  select sort_order into v_old_order from app.catalog_item where catalog_code = 'OPP_STAGE' and code = v_opp.stage_code;
  select sort_order into v_new_order from app.catalog_item where catalog_code = 'OPP_STAGE' and code = p_stage_code;
  select sort_order into v_l5_order from app.catalog_item where catalog_code = 'OPP_STAGE' and code = 'L5';

  -- Luật R-CRM-02: giai đoạn chỉ đi tới.
  if v_new_order < v_old_order then
    perform app.raise_error('HMT_CO_HOI_KHONG_LUI', 'Giai đoạn cơ hội chỉ đi tới, không lùi lại.');
  end if;

  -- ===== Cùng giai đoạn: chỉ đổi nhóm con =====
  if p_stage_code = v_opp.stage_code then
    -- Luật R-CRM-17 (anh chốt 05/12): nhóm con L8 do hệ thống đặt theo đơn hàng, không đổi tay.
    if p_stage_code = 'L8' then
      perform app.raise_error('HMT_NHOM_CON_L8_HE_THONG', 'Nhóm con của L8 do hệ thống tự đặt theo đơn hàng, không đổi tay.');
    end if;
    if p_substage_code is null then
      perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn nhóm con mới của giai đoạn này.');
    end if;
    if p_substage_code is not distinct from v_opp.substage_code then
      perform app.raise_error('HMT_KHONG_THAY_DOI', 'Cơ hội đã ở nhóm con này.');
    end if;
    -- Luật R-CRM-15: nhóm con L5 do hệ thống gắn theo các phiếu kiểm tra, không đổi tay.
    if p_stage_code = 'L5' then
      perform app.raise_error('HMT_NHOM_CON_L5_HE_THONG', 'Nhóm con của L5 do hệ thống tự gắn theo phiếu kiểm tra, không đổi tay.');
    end if;
    -- Luật R-CRM-13 (04/11): không tay đổi về L6A, L6B (hệ thống gắn: L6A khi đã làm bài chờ chấm, L6B khi phiếu Hoàn thành).
    if p_substage_code in ('L6A', 'L6B') then
      perform app.raise_error('HMT_L6A_HE_THONG', 'Nhóm con L6A, L6B do hệ thống tự gắn theo phiếu kiểm tra, không đổi tay.');
    end if;
    update app.opportunity set substage_code = p_substage_code where id = p_id;
    return;
  end if;

  -- ===== Sang giai đoạn phía trước =====
  -- Luật R-CRM-13: L6 chỉ do hệ thống chuyển (khi phiếu kiểm tra Hoàn thành), người dùng không bấm tay.
  if p_stage_code = 'L6' then
    perform app.raise_error('HMT_L6_HE_THONG', 'Giai đoạn L6 do hệ thống tự chuyển khi phiếu kiểm tra hoàn thành, không bấm tay.');
  end if;
  -- Luật R-CRM-15: vào L5 thì nhóm con do hệ thống gắn; người dùng không chọn.
  if p_stage_code = 'L5' then
    if p_substage_code is not null then
      perform app.raise_error('HMT_NHOM_CON_L5_HE_THONG', 'Nhóm con của L5 do hệ thống tự gắn theo phiếu kiểm tra, không chọn tay.');
    end if;
    v_substage := app.opportunity_l5_substage(p_id);
  end if;

  -- Luật R-CRM-03: từ L5 trở lên bắt buộc tên và năm sinh học sinh, kể cả khi bấm thẳng L7, L8. Cơ hội nạp dữ liệu cũ có dấu thiếu thông tin em
  -- được miễn ở đây: các bước tiến tới ghi danh đã bị chặn riêng ở trên, còn đóng cơ hội (L7M đến L7S) luôn được.
  if v_new_order >= v_l5_order and not v_opp.student_info_missing then
    -- Em đầu của danh sách em (hành vi cũ; "ít nhất một em đủ tên và năm sinh" làm ở DB-2).
    select * into v_first from app.prospect_student_v where opportunity_id = p_id order by position limit 1;
    if v_first.full_name is null then
      v_missing := array_append(v_missing, 'tên học sinh');
    end if;
    if v_first.birth_year is null then
      v_missing := array_append(v_missing, 'năm sinh học sinh');
    end if;
    if cardinality(v_missing) > 0 then
      perform app.raise_error('HMT_THIEU_HOC_SINH',
        format('Chưa chuyển được: cơ hội còn thiếu %s.', array_to_string(v_missing, ' và ')));
    end if;
  end if;

  if p_stage_code in ('L7', 'L8') then
    select * into v_state from app.opportunity_test_state(p_id);
    -- Luật R-CRM-12: còn phiếu dang dở thì không sang L7, L8; nêu rõ mã phiếu.
    if v_state.in_progress > 0 then
      perform app.raise_error('HMT_PHIEU_DANG_DO',
        format('Cơ hội còn phiếu kiểm tra đang dở: %s. Hoàn thành hoặc huỷ phiếu trước.',
               array_to_string(v_state.in_progress_codes, ', ')));
    end if;
    -- Luật R-CRM-14: không có phiếu Hoàn thành (không có phiếu, hoặc mọi phiếu đều Huỷ) thì bắt lý do bỏ qua test.
    if v_state.completed = 0 then
      v_skip_code := coalesce(p_skip_reason_code, v_opp.skip_reason_code);
      v_skip_note := case when p_skip_reason_code is not null then nullif(btrim(coalesce(p_skip_note, '')), '')
                          else v_opp.skip_note end;
      if v_skip_code is null then
        perform app.raise_error('HMT_THIEU_LY_DO', 'Cơ hội chưa có phiếu kiểm tra hoàn thành: chọn lý do bỏ qua test.');
      end if;
      perform app.assert_catalog_code_active('TEST_SKIP_REASON', v_skip_code);
      if (select requires_note from app.catalog_item where catalog_code = 'TEST_SKIP_REASON' and code = v_skip_code)
         and v_skip_note is null then
        perform app.raise_error('HMT_THIEU_GHI_CHU', 'Chọn "Khác" thì phải ghi chú lý do bỏ qua test.');
      end if;
    end if;
  end if;

  -- Luật R-CRM-16 (anh chốt 05/12): sang L8 không còn chọn nhóm con; hệ thống đặt theo đơn (chưa có đơn là L8A). Nhóm con người gọi gửi lên được bỏ qua.
  -- Vẫn bắt xác nhận vì chuyển giai đoạn L8 không hoàn tác được (R-CRM-02).
  if p_stage_code = 'L8' then
    if not coalesce(p_confirm_l8, false) then
      perform app.raise_error('HMT_L8_CAN_XAC_NHAN', 'Chuyển sang L8 không hoàn tác được: xác nhận để tiếp tục.');
    end if;
    v_substage := app.opp_l8_substage(p_id);
  end if;

  update app.opportunity
     set stage_code = p_stage_code, substage_code = v_substage,
         skip_reason_code = v_skip_code, skip_note = v_skip_note
   where id = p_id;
end;
$function$;

-- (6) app.approve_receipt_accounting: chép bản migration 730, bỏ khối R-CRM-17 cũ (tự lên L8C khi thu đủ). Nhóm con L8 nay theo đơn, do trigger ở (4) đặt.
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
  -- Luật R-CRM-17 (anh chốt 05/12): nhóm con L8 của cơ hội theo tiến độ đơn, do trigger của đơn hàng đặt (app.opp_sync_l8); không còn xét tiền đã thu.
  return jsonb_build_object('id', p_id, 'money_in_id', v_money, 'money_in_code', v_code,
                            'paid', app.order_paid_amount(v_o.id), 'remaining', v_o.total_amount - app.order_paid_amount(v_o.id));
end;
$$;

-- (7) Dữ liệu cũ: cơ hội đang ở L8 (nhóm con cũ nghĩa tiền) tính lại theo đơn thật. Không có đơn thì về L8A (anh chốt 05/12 «chạy lại cho từng cơ hội»).
update app.opportunity o set substage_code = app.opp_l8_substage(o.id)
 where o.stage_code = 'L8' and o.substage_code is distinct from app.opp_l8_substage(o.id);

select set_config('hmt.migration', '', false);
