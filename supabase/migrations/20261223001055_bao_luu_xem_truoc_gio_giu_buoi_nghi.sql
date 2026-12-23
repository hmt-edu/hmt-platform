-- Migration 1055 (Code A, 23/12/2026, Chat cấp số 16:04): xem trước phiếu Bảo lưu ở hộp Tạo phiếu (Soi UX CS dòng 29, CS-04).
-- Hộp Tạo phiếu Bảo lưu hiện «Giữ X giờ, nghỉ N buổi dd/mm–dd/mm» ngay khi nhập ngày bắt đầu và ngày học lại, để CSKH và người duyệt thấy trước.
-- CHỈ ĐỌC: một hàm mới, không bảng, không cột, không đổi dữ liệu, không thay hàm cũ.
-- Luật: R-GD-09 (bảo lưu giữ giờ), Q-135 (bảo lưu theo ngày: từ ngày bắt đầu tới trước ngày học lại, mig 968), R-V2-24.
-- Chỉ mục: không thêm. Đọc enrollment_class theo enrollment_id, class_session theo (class_id, session_date), hour_ledger theo enrollment_id: đều đã có chỉ mục.
select set_config('hmt.migration', 'on', false);

-- app.preview_enrollment_hold: số giờ còn giữ và các buổi em sẽ nghỉ trong khoảng bảo lưu.
-- Ai gọi: người có Ticket · Sửa ở cơ sở của ghi danh (như preview_fee_transfer); người chỉ là giáo viên bị chặn (R-GV-25). Lỗi: HMT_KHONG_TIM_THAY, HMT_KHONG_CO_QUYEN, HMT_BAO_LUU_NGAY_SAI.
-- Đầu vào: ghi danh, ngày bắt đầu (gia hạn: ngày học lại của bảo lưu đang chạy), ngày học lại.
-- Kết quả jsonb: hours_kept (giờ còn lại của ghi danh), sessions_skipped (số buổi), first_date, last_date (buổi đầu, cuối trong khoảng),
--   schedule_until (buổi cuối đã có lịch của lớp; ngày học lại sau mốc này thì số buổi chỉ tính tới lịch đã có).
create or replace function app.preview_enrollment_hold(p_enrollment_id uuid, p_start date, p_return date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid;
  v_hours numeric;
  v_n integer;
  v_first date;
  v_last date;
  v_until date;
begin
  select branch_id into v_branch from app.enrollment where id = p_enrollment_id;
  if v_branch is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  -- Luật R-GV-25: người chỉ là giáo viên không xem phiếu xử lý của ticket (như preview_refund_task, mig 1043).
  if app.ticket_viewer_is_teacher_only() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem phiếu xử lý.');
  end if;
  -- Luật quyền: cùng mức với tạo phiếu (app.create_ticket_task): Ticket · Sửa ở cơ sở của ghi danh.
  perform app.assert_can('TICKET', 'SUA', v_branch);

  -- Luật Q-135: bảo lưu là khoảng [ngày bắt đầu, ngày học lại); ngày học lại phải sau ngày bắt đầu.
  if p_start is null or p_return is null or p_return <= p_start then
    perform app.raise_error('HMT_BAO_LUU_NGAY_SAI', 'Ngày học lại phải sau ngày bắt đầu.');
  end if;

  -- Luật R-GD-09: bảo lưu giữ nguyên quỹ giờ; giờ giữ = giờ còn lại của ghi danh (cùng hàm quỹ giờ dùng ở mọi màn).
  v_hours := app.enrollment_hours_balance(p_enrollment_id);

  -- Buổi bị nghỉ: buổi của lớp em đang học (xếp lớp chưa kết thúc), ngày trong khoảng bảo lưu và không trước ngày vào lớp.
  -- Bỏ buổi đã huỷ hoặc đã được thay (HUY_CO_PHI, HUY_KHONG_PHI, DA_THAY): em không học các buổi đó dù có bảo lưu hay không.
  select count(*)::integer, min(s.session_date), max(s.session_date)
    into v_n, v_first, v_last
    from app.enrollment_class ec
    join app.class_session s on s.class_id = ec.class_id
   where ec.enrollment_id = p_enrollment_id and ec.end_date is null
     and s.session_date >= greatest(p_start, ec.start_date) and s.session_date < p_return
     and s.status_code not in ('HUY_CO_PHI', 'HUY_KHONG_PHI', 'DA_THAY');

  -- Mốc lịch đã có: buổi cuối của lớp; giao diện báo khi ngày học lại sau mốc này.
  select max(s.session_date) into v_until
    from app.enrollment_class ec
    join app.class_session s on s.class_id = ec.class_id
   where ec.enrollment_id = p_enrollment_id and ec.end_date is null
     and s.status_code not in ('HUY_CO_PHI', 'HUY_KHONG_PHI', 'DA_THAY');

  return jsonb_build_object('hours_kept', v_hours, 'sessions_skipped', v_n, 'first_date', v_first,
    'last_date', v_last, 'schedule_until', v_until);
end;
$$;
revoke execute on function app.preview_enrollment_hold(uuid, date, date) from public, anon;
grant execute on function app.preview_enrollment_hold(uuid, date, date) to authenticated;
