-- Migration 1067 (code-c, 24/12/2026; Soi UX CSKH dòng 30, Chat cấp số 07:08): CS-06 phiếu Bảo lưu cho người duyệt thấy khoảng ngày và giờ còn giữ.
-- Tester 24/12 (staging 0261cdd1): phiếu PNV-0004 có Lớp, Nhóm lý do, Số tháng nhưng chưa có ngày bắt đầu, ngày học lại, giờ còn giữ.
-- Thêm một hàm chỉ đọc, không thêm bảng hay cột. Giờ tính ở DB (CLAUDE.md: không tính giờ ở trình duyệt), dùng app.enrollment_hours_balance.
-- Chỉ mục dùng lại: ticket_task khoá chính, enrollment_hold khoá chính, hour_ledger theo enrollment_id (mig 101). SQL động: không.

-- app.hold_task_summary(phiếu): tóm tắt phiếu Bảo lưu cho người duyệt.
-- Ai gọi: người xem được ticket ở cơ sở của phiếu (TICKET · Xem), như app.hold_task_backdate_sessions (968).
-- Kết quả: {start_date, return_date, source, hold_status, months, remaining_hours}
--   source = 'BAN_GHI' (phiếu đã thực hiện: ngày lấy từ bản bảo lưu thật, result.hold_id)
--          | 'PHIEU'   (phiếu mang ngày, Q-135, mig 968)
--          | 'SO_THANG' (phiếu cũ chỉ có số tháng: ngày bắt đầu là ngày thực hiện phiếu, chưa biết trước).
--   remaining_hours: số giờ còn của ghi danh (giữ nguyên trong thời gian bảo lưu, R-GD-09).
-- Luật: R-V2-24 (người duyệt phiếu thấy đủ nội dung để quyết), R-GD-09 (bảo lưu giữ giờ), Q-135 (bảo lưu theo ngày).
create or replace function app.hold_task_summary(p_task_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  k app.ticket_task;
  h app.enrollment_hold;
  v_enrollment uuid;
begin
  select * into k from app.ticket_task where id = p_task_id;
  if k.id is null or k.task_type <> 'BAO_LUU' then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu bảo lưu.');
  end if;
  -- Quyền: như xem ticket ở cơ sở của phiếu.
  perform app.assert_can('TICKET', 'XEM', k.branch_id);
  v_enrollment := nullif(k.payload ->> 'enrollment_id', '')::uuid;

  -- Phiếu đã thực hiện: ngày thật ở bản ghi bảo lưu (có thể đã đổi do lịch hằng ngày hay Tiếp tục học).
  if k.result ? 'hold_id' then
    select * into h from app.enrollment_hold where id = (k.result ->> 'hold_id')::uuid;
  end if;

  return jsonb_build_object(
    'source', case when h.id is not null then 'BAN_GHI' when k.payload ? 'return_date' then 'PHIEU' else 'SO_THANG' end,
    'start_date', case when h.id is not null then h.start_date else app.enrollment_hold_payload_date(k.payload, 'start_date') end,
    'return_date', case when h.id is not null then h.end_date else app.enrollment_hold_payload_date(k.payload, 'return_date') end,
    'hold_status', h.status_code,
    'months', coalesce(h.months, nullif(k.payload ->> 'months', '')::integer),
    'remaining_hours', case when v_enrollment is null then null else app.enrollment_hours_balance(v_enrollment) end);
end;
$$;
revoke execute on function app.hold_task_summary(uuid) from public, anon;
grant execute on function app.hold_task_summary(uuid) to authenticated;
