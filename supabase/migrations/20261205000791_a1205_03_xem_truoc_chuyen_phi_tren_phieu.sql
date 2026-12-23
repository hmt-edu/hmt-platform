-- A-1205-03 phần 3 (Code A, 05/12/2026; Ra soát RS-1205-02 câu 2, anh Trường duyệt PA1): người duyệt phiếu Chuyển phí phải thấy bảng tính trên màn phiếu, không duyệt mù tiền.
-- Làm gì: thêm app.preview_fee_transfer_task(phiếu): bảng tính Chuyển phí lấy từ dữ liệu ĐÃ CHỤP trong phiếu (ghi danh, phụ huynh nhận, đơn nhận), chỉ đọc.
-- Vì sao hàm mới: app.preview_fee_transfer (migration 621) đòi quyền Sửa ticket nên Kế toán, Quản lý cơ sở duyệt không gọi được; hàm này theo mẫu app.preview_stop_task_money (chỉ cần xem phiếu).
-- Luật: R-GD-10 mục 9, R-TIEN-33 (số dư = giờ mua còn lại × giá sau ưu đãi, không trừ phí), R-GV-25 (người chỉ là giáo viên không xem phiếu xử lý ticket).
-- Chỉ mục: không thêm (đọc một phiếu theo khoá chính).

-- app.preview_fee_transfer_task(p_task_id): bảng tính tham khảo của phiếu Chuyển phí; tính lại lúc thực hiện. Ai gọi: người xem được phiếu ở cơ sở của phiếu (Ticket · Xem), trừ người chỉ là giáo viên.
-- Kết quả jsonb: các khoá của app.compute_fee_transfer (hours_bought, hours_used, unit_price_net, paid_amount, transfer_value, hours_gift_cancelled, order_total, extra_to_pay) và `error` (null khi tính được;
--   khi luật nghiệp vụ chặn, vd đơn nhận nhỏ hơn giá trị chuyển, trả {error: mã} thay vì làm hỏng trang phiếu). Lỗi: HMT_KHONG_TIM_THAY, HMT_KHONG_CO_QUYEN, HMT_PHIEU_DU_LIEU_SAI.
create or replace function app.preview_fee_transfer_task(p_task_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  k app.ticket_task;
  v_enr uuid;
  v_to uuid;
  v_order uuid;
  v_err text;
begin
  select * into k from app.ticket_task where id = p_task_id;
  if k.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu.');
  end if;
  -- Luật R-GV-25: người chỉ là giáo viên không xem phiếu xử lý của ticket.
  if app.ticket_viewer_is_teacher_only() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem phiếu xử lý.');
  end if;
  -- Luật quyền: xem được phiếu của cơ sở mình (cùng mức với đọc phiếu).
  perform app.assert_can('TICKET', 'XEM', k.branch_id);
  if k.task_type <> 'CHUYEN_PHI' then
    perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Chỉ phiếu Chuyển phí có bảng tính chuyển phí.');
  end if;
  v_enr := nullif(k.payload ->> 'enrollment_id', '')::uuid;
  if v_enr is null then
    perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Phiếu thiếu ghi danh.');
  end if;
  v_to := nullif(k.payload ->> 'to_parent_id', '')::uuid;
  v_order := nullif(k.payload ->> 'order_id', '')::uuid;
  -- Luật nghiệp vụ (vd đơn nhận nhỏ hơn giá trị chuyển) trả về dạng mã để trang phiếu hiện câu, không báo lỗi trang.
  begin
    return app.compute_fee_transfer(v_enr, v_to, v_order) || jsonb_build_object('error', null);
  exception when others then
    get stacked diagnostics v_err = pg_exception_hint;
    return jsonb_build_object('error', coalesce(nullif(v_err, ''), 'HMT_LOI_HE_THONG'));
  end;
end;
$$;
revoke execute on function app.preview_fee_transfer_task(uuid) from public, anon;
grant execute on function app.preview_fee_transfer_task(uuid) to authenticated;
