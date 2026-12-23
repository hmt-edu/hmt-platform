-- Mig 1043 (Soi UX CSKH dòng 36, thư Chat 13:33 23/12): hộp «Tạo phiếu Hoàn học phí» chỉ ghi «Số tiền do máy chủ
-- tính… lúc thực hiện». CSKH không báo được phụ huynh sẽ nhận bao nhiêu. Ghi danh không có dòng đơn (thiếu giá) thì
-- phải điền hết rồi bấm Tạo mới biết.
--
-- app.preview_refund_task(p_ticket_id, p_enrollment_id, p_kind, p_hours): xem trước tiền hoàn TRƯỚC khi có phiếu.
--   Chỉ đọc (stable). Gọi đúng hàm tính tiền thật app.compute_refund, không viết lại công thức. Kết quả cùng dạng
--   nhánh HOAN_PHI của app.preview_stop_task_money (mig 658, 740), nên giao diện dùng chung một bảng.
--   Ai gọi: người tạo được phiếu của ticket, tức TICKET · Sửa ở cơ sở của ticket (như app.create_ticket_task).
--     Người chỉ là giáo viên bị chặn (R-GV-25).
--   Đầu vào: ticket, ghi danh, loại hoàn (TOAN_BO | MOT_PHAN), số giờ hoàn (MOT_PHAN).
--   Kết quả: jsonb gồm paid_amount, fee_percent, fee_amount, unit_price_net, refund_amount, refund_kind,
--     hours_refund, base_amount, used_amount, prior_refund_amount. Không tính được thì refund_amount null, kèm
--     refund_error (mã HMT_*) và refund_error_message (câu của hàm tính tiền, để giao diện hiện thẳng).
--   Luật: R-TIEN-28 (công thức trong compute_refund); phạm vi ghi danh như trigger kiểm phiếu (mig 663): đúng học
--     sinh, đúng cơ sở của ticket, ghi danh còn hiệu lực.
-- Không đổi bảng, không đổi hàm có sẵn.

create or replace function app.preview_refund_task(
  p_ticket_id uuid,
  p_enrollment_id uuid,
  p_kind text,
  p_hours numeric default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  e app.enrollment;
  v_ref jsonb;
  v_err text;
  v_msg text;
begin
  select * into t from app.ticket where id = p_ticket_id;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  -- Luật R-GV-25: người chỉ là giáo viên không xem phiếu xử lý của ticket.
  if app.ticket_viewer_is_teacher_only() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem phiếu xử lý.');
  end if;
  -- Luật quyền: cùng mức với tạo phiếu (app.create_ticket_task): TICKET · Sửa ở cơ sở của ticket.
  perform app.assert_can('TICKET', 'SUA', t.branch_id);

  -- Luật phạm vi (như trigger kiểm phiếu, mig 663): ghi danh của đúng học sinh gắn với ticket, cùng cơ sở.
  select * into e from app.enrollment where id = p_enrollment_id;
  if e.id is null or t.student_id is null or e.student_id is distinct from t.student_id
     or e.branch_id is distinct from t.branch_id then
    perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Chọn ghi danh của học sinh gắn với ticket (cùng cơ sở).');
  end if;
  -- Luật trạng thái (như trigger kiểm phiếu): ghi danh còn hiệu lực.
  if e.status_code not in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU') then
    perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Ghi danh này không còn hiệu lực.');
  end if;

  -- Luật R-TIEN-28: tiền hoàn do đúng hàm thật tính. Lỗi nghiệp vụ (thiếu giá, giờ hoàn sai…) trả về mã và câu,
  -- không làm hỏng hộp thoại, để người dùng biết ngay khi chọn ghi danh.
  begin
    v_ref := app.compute_refund(e.id, p_kind, p_hours);
  exception when others then
    get stacked diagnostics v_err = pg_exception_hint, v_msg = message_text;
    v_ref := null;
  end;

  -- Các dòng để bảng cộng khớp: cùng cách suy với nhánh HOAN_PHI của app.preview_stop_task_money (mig 658).
  return jsonb_build_object(
    'task_type', 'HOAN_PHI',
    'paid_amount', v_ref -> 'paid_amount',
    'fee_percent', v_ref -> 'fee_percent',
    'fee_amount', v_ref -> 'fee_amount',
    'unit_price_net', v_ref -> 'unit_price_net',
    'refund_amount', v_ref -> 'refund_amount',
    'refund_error', case when v_ref is null then coalesce(nullif(v_err, ''), 'HMT_HOAN_PHI_KHONG_CON_TIEN') end,
    'refund_error_message', case when v_ref is null then v_msg end,
    'refund_kind', p_kind,
    'hours_refund', v_ref -> 'hours_refund',
    'base_amount', v_ref -> 'base_amount',
    'used_amount', case when p_kind = 'TOAN_BO' and v_ref is not null
      then round((v_ref ->> 'hours_used')::numeric * (v_ref ->> 'unit_price_base')::numeric)::bigint end,
    'prior_refund_amount', case when p_kind = 'TOAN_BO' and v_ref is not null
      then greatest((v_ref ->> 'paid_amount')::bigint
        - round((v_ref ->> 'hours_used')::numeric * (v_ref ->> 'unit_price_base')::numeric)::bigint
        - (v_ref ->> 'base_amount')::bigint, 0)
      else 0 end);
end;
$$;

comment on function app.preview_refund_task(uuid, uuid, text, numeric) is
  'Xem trước tiền hoàn khi tạo phiếu Hoàn học phí (chỉ đọc, gọi app.compute_refund). Mig 1043.';
revoke execute on function app.preview_refund_task(uuid, uuid, text, numeric) from public, anon;
grant execute on function app.preview_refund_task(uuid, uuid, text, numeric) to authenticated;
