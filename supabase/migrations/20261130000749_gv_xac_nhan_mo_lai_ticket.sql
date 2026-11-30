-- Migration 749 (Code C, 30/11/2026, thẻ C-30-18 phần GV2-06 c; Chat chốt 12:20): trang Chi tiết ticket ở cổng Giáo viên (khung GV2-06_chi_tiet_ticket).
-- Đọc chi tiết đã có: app.get_ticket (migration 740, R-GV-25: người chỉ là giáo viên không thấy ghi chú nội bộ, chữ trên dòng lịch sử khác, ô khiếu nại).
-- Ghi trao đổi đã có: app.add_ticket_note(…, 'GIAO_VIEN'). Migration này thêm ba thao tác của người tạo yêu cầu ở cổng Giáo viên:
--   app.teacher_reply_ticket(ticket, chữ): «Gửi phản hồi» = một dòng Trao đổi; ticket đang Chờ thông tin thì quay về Đang xử lý
--     (khung: «giáo viên trả lời thì quay về Đang xử lý»), hạn dời bằng thời gian đã chờ (AS-07).
--   app.teacher_confirm_ticket(ticket): «Xác nhận đã ổn»: Đã xử lý → Đã đóng.
--   app.teacher_reopen_ticket(ticket, lý do): «Chưa ổn, mở lại»: Đã xử lý → Đang xử lý, bắt buộc lý do; lý do ghi thành dòng Trao đổi
--     để cả giáo viên và người xử lý cùng thấy (dòng đổi trạng thái không kèm chữ cho giáo viên, R-GV-25).
-- Ai gọi: giáo viên, trợ giảng đã TẠO ticket (Ticket · Xem trong phạm vi được phân công thấy được ticket). Trả lời: người tạo hoặc người
-- được giao. Nhân viên xử lý vẫn dùng app.change_ticket_status, app.add_ticket_note như cũ. Khiếu nại (KN) không xác nhận ở đây (đóng KN
-- cần điểm hài lòng phụ huynh, AS-04).

-- Đổi trạng thái nội bộ cho ba hàm trên (nơi gọi đã kiểm quyền và cặp chuyển). Cùng công thức cột với app.change_ticket_status (migration 157):
-- ra khỏi Chờ thông tin thì dời hạn bằng thời gian đã chờ (AS-07); Đang xử lý xoá mốc xử lý xong, đóng; Đã đóng ghi mốc đóng.
create or replace function app.ticket_move_status(p_id uuid, p_to text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  v_pause interval;
begin
  select * into t from app.ticket where id = p_id for update;
  if t.status_code = 'CHO_THONG_TIN' and t.paused_at is not null then
    v_pause := now() - t.paused_at;
  end if;
  update app.ticket set
    status_code = p_to,
    first_response_at = case when p_to = 'DANG_XU_LY' and first_response_at is null then now() else first_response_at end,
    paused_at = null,
    response_due_at = case when v_pause is not null and first_response_at is null then response_due_at + v_pause else response_due_at end,
    resolve_due_at = case when v_pause is not null then resolve_due_at + v_pause else resolve_due_at end,
    resolved_at = case when p_to = 'DANG_XU_LY' then null else resolved_at end,
    closed_at = case when p_to = 'DA_DONG' then now() when p_to = 'DANG_XU_LY' then null else closed_at end
   where id = p_id;
  insert into app.ticket_event (ticket_id, branch_id, event_type, from_status, to_status, note)
  values (p_id, t.branch_id, 'DOI_TRANG_THAI', t.status_code, p_to, null);
end;
$$;
revoke execute on function app.ticket_move_status(uuid, text) from public, anon, authenticated;

-- Ticket của người tạo ở cổng Giáo viên: khoá dòng, kiểm thấy được (cùng điều kiện ticket_read) và người gọi là người tạo
-- (hoặc người được giao nếu p_allow_assignee). Lỗi trả cùng một mã cho «không có» và «không phải của mình».
-- Thao tác của người tạo (p_allow_assignee = false: xác nhận, mở lại) chỉ cho ticket loại GV.
create or replace function app.teacher_ticket_for_action(p_id uuid, p_allow_assignee boolean)
returns app.ticket
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  v_me uuid := (select auth.uid());
begin
  select * into t from app.ticket where id = p_id for update;
  if t.id is null or not app.ticket_visible(t.branch_id, t.created_by, t.assignee_id)
     or not (v_me = t.created_by or (p_allow_assignee and v_me = t.assignee_id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ người tạo yêu cầu mới thao tác được trên yêu cầu này.');
  end if;
  -- RS-30-42 (5): xác nhận, mở lại chỉ cho ticket giáo viên (GV). Ticket đề nghị, khiếu nại do nhân viên tạo đóng qua change_ticket_status
  -- để giữ các luật đóng của AS-03, AS-04, R-V2-24 (ghi chú làm tay khi nhóm con có nghiệp vụ, điểm hài lòng).
  if not p_allow_assignee and t.ticket_type <> 'GV' then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ yêu cầu giáo viên tạo ở cổng Giáo viên mới xác nhận hoặc mở lại ở đây.');
  end if;
  perform app.require_feature('AFTERSALE', t.branch_id);
  return t;
end;
$$;
revoke execute on function app.teacher_ticket_for_action(uuid, boolean) from public, anon, authenticated;

-- app.teacher_reply_ticket(ticket, chữ) → trạng thái sau khi gửi. Ai gọi: người tạo hoặc người được giao.
-- Luật R-GV-25: dòng Trao đổi với giáo viên (GIAO_VIEN), ticket chưa Đóng/Huỷ (kiểm trong add_ticket_note).
-- Luật khung GV2-06: đang Chờ thông tin thì giáo viên trả lời xong quay về Đang xử lý.
create or replace function app.teacher_reply_ticket(p_id uuid, p_text text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
begin
  t := app.teacher_ticket_for_action(p_id, true);
  perform app.add_ticket_note(p_id, p_text, 'GIAO_VIEN');
  if t.status_code = 'CHO_THONG_TIN' then
    perform app.ticket_move_status(p_id, 'DANG_XU_LY');
    return 'DANG_XU_LY';
  end if;
  return t.status_code;
end;
$$;

-- app.teacher_confirm_ticket(ticket): «Xác nhận đã ổn». Ai gọi: người tạo. Luật: chỉ ticket Đã xử lý; không áp cho khiếu nại (AS-04).
create or replace function app.teacher_confirm_ticket(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
begin
  t := app.teacher_ticket_for_action(p_id, false);
  if t.status_code <> 'DA_XU_LY' or t.ticket_type = 'KN' then
    perform app.raise_error('HMT_TICKET_TRANG_THAI_SAI', 'Chỉ xác nhận được yêu cầu đang ở trạng thái Đã xử lý.');
  end if;
  perform app.ticket_move_status(p_id, 'DA_DONG');
end;
$$;

-- app.teacher_reopen_ticket(ticket, lý do): «Chưa ổn, mở lại». Ai gọi: người tạo. Luật: chỉ ticket Đã xử lý; bắt buộc lý do;
-- lý do là dòng Trao đổi (giáo viên và người xử lý cùng thấy), dòng đổi trạng thái không kèm chữ.
create or replace function app.teacher_reopen_ticket(p_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  t := app.teacher_ticket_for_action(p_id, false);
  if t.status_code <> 'DA_XU_LY' or t.ticket_type = 'KN' then
    perform app.raise_error('HMT_TICKET_TRANG_THAI_SAI', 'Chỉ mở lại được yêu cầu đang ở trạng thái Đã xử lý.');
  end if;
  if v_reason is null then
    perform app.raise_error('HMT_TICKET_THIEU_LY_DO', 'Ghi lý do chưa ổn để người xử lý biết cần làm gì thêm.');
  end if;
  perform app.add_ticket_note(p_id, 'Chưa ổn, mở lại: ' || v_reason, 'GIAO_VIEN');
  perform app.ticket_move_status(p_id, 'DANG_XU_LY');
end;
$$;

revoke execute on function app.teacher_reply_ticket(uuid, text), app.teacher_confirm_ticket(uuid), app.teacher_reopen_ticket(uuid, text)
  from public, anon, authenticated;
grant execute on function app.teacher_reply_ticket(uuid, text), app.teacher_confirm_ticket(uuid), app.teacher_reopen_ticket(uuid, text)
  to authenticated;

-- app.teacher_ticket_detail(ticket) → app.get_ticket(ticket) || {viewer{created_by_name, is_creator, can_reply, can_confirm}}.
-- Hàm đọc của trang Chi tiết ticket cổng Giáo viên. Không security definer: RLS ticket_read và mọi lớp che của get_ticket (R-GV-25) áp
-- theo người gọi. Cờ chỉ để giao diện hiện nút; ba hàm ghi ở trên tự kiểm lại.
create or replace function app.teacher_ticket_detail(p_id uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v jsonb;
  t app.ticket;
  v_me uuid := (select auth.uid());
begin
  v := app.get_ticket(p_id);
  select * into t from app.ticket_rows_redacted() r where r.id = p_id;
  return v || jsonb_build_object('viewer', jsonb_build_object(
    'created_by_name', app.staff_display_name(t.created_by),
    'is_creator', v_me = t.created_by,
    'can_reply', (v_me = t.created_by or v_me is not distinct from t.assignee_id) and t.status_code not in ('DA_DONG', 'DA_HUY'),
    'can_confirm', v_me = t.created_by and t.status_code = 'DA_XU_LY' and t.ticket_type = 'GV'));
end;
$$;
revoke execute on function app.teacher_ticket_detail(uuid) from public, anon;
grant execute on function app.teacher_ticket_detail(uuid) to authenticated;
