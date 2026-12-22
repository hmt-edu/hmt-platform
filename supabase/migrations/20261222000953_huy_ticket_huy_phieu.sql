-- Migration 953 (Soi UX CSKH 22/12, lỗi nặng (a); Chat cấp số 15:25): huỷ ticket mà phiếu nghiệp vụ của nó vẫn Chờ duyệt, duyệt và thực hiện được.
-- Luật: huỷ ticket thì mọi phiếu nghiệp vụ chưa thực hiện (Nháp, Chờ duyệt, Đã duyệt) của ticket chuyển Đã huỷ theo, cùng giao dịch,
-- lý do «Huỷ theo ticket: <lý do huỷ ticket>», ghi nhật ký phiếu như huỷ tay. Phiếu đã huỷ thì duyệt, thực hiện bị chặn bởi luật có sẵn
-- (HMT_PHIEU_TRANG_THAI_SAI ở approve_ticket_task, execute_ticket_task).
--   (1) app.cancel_ticket_open_tasks(ticket, lý do): hàm con, không cấp quyền gọi thẳng (người huỷ ticket không cần quyền Thực hiện phiếu).
--   (2) app.change_ticket_status (bản mig 157, bản mới nhất theo grep -i): sau khi đổi sang Đã huỷ thì gọi (1).
--   (3) Dữ liệu cũ: ticket đã huỷ mà còn phiếu mở thì huỷ phiếu theo.
-- Giao diện: hộp «Huỷ ticket» nêu số phiếu sẽ huỷ theo (đếm từ danh sách phiếu ticket đã tải).
-- Chỉ mục: không thêm; ticket_task_one_open_idx (ticket_id, phiếu mở) phục vụ câu tìm phiếu mở.

select set_config('hmt.migration', 'on', false);

-- (1)
create or replace function app.cancel_ticket_open_tasks(p_ticket_id uuid, p_reason text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  k app.ticket_task;
  v_reason text := 'Huỷ theo ticket: ' || coalesce(nullif(btrim(coalesce(p_reason, '')), ''), 'ticket đã huỷ');
  v_n integer := 0;
begin
  for k in select * from app.ticket_task where ticket_id = p_ticket_id and status_code in ('NHAP', 'CHO_DUYET', 'DA_DUYET') for update loop
    update app.ticket_task set status_code = 'DA_HUY', cancel_reason = v_reason where id = k.id;
    perform app.ticket_task_log(k, 'HUY', k.status_code, 'DA_HUY', v_reason);
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;
revoke execute on function app.cancel_ticket_open_tasks(uuid, text) from public, anon, authenticated;

-- (2)
create or replace function app.change_ticket_status(p_id uuid, p_to text, p_note text default null, p_satisfaction integer default null, p_resolution text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_resolution text := nullif(btrim(coalesce(p_resolution, '')), '');
  v_ok boolean;
  v_pause interval;
  v_biz text;
begin
  select * into t from app.ticket where id = p_id for update;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  perform app.require_feature('AFTERSALE', t.branch_id);
  perform app.assert_can('TICKET', 'SUA', t.branch_id);
  perform app.assert_catalog_code_active('TICKET_STATUS', p_to);
  -- Luật AS-02: bảng chuyển trạng thái hợp lệ.
  v_ok := (t.status_code, p_to) in (
    ('MOI', 'DA_GIAO'), ('MOI', 'DA_HUY'),
    ('DA_GIAO', 'DANG_XU_LY'), ('DA_GIAO', 'DA_HUY'),
    ('DANG_XU_LY', 'CHO_THONG_TIN'), ('DANG_XU_LY', 'DA_XU_LY'), ('DANG_XU_LY', 'DA_HUY'),
    ('CHO_THONG_TIN', 'DANG_XU_LY'), ('CHO_THONG_TIN', 'DA_HUY'),
    ('DA_XU_LY', 'DA_DONG'), ('DA_XU_LY', 'DANG_XU_LY'), ('DA_XU_LY', 'DA_HUY'),
    ('DA_DONG', 'DANG_XU_LY'));
  if not v_ok then
    perform app.raise_error('HMT_TICKET_TRANG_THAI_SAI', 'Không chuyển được ticket từ trạng thái này sang trạng thái đã chọn.');
  end if;
  if p_to = 'DA_GIAO' and (t.team_code is null or t.assignee_id is null) then
    perform app.raise_error('HMT_TICKET_CHUA_GIAO', 'Cần chọn đội và người phụ trách (giao ticket) trước.');
  end if;
  if p_to = 'DA_HUY' and v_note is null then
    perform app.raise_error('HMT_TICKET_THIEU_LY_DO', 'Huỷ ticket cần ghi lý do.');
  end if;
  if p_to = 'DA_XU_LY' and coalesce(v_resolution, t.resolution) is null then
    perform app.raise_error('HMT_TICKET_THIEU_KET_QUA', 'Chuyển sang Đã xử lý cần ghi kết quả.');
  end if;
  if p_to = 'DA_DONG' then
    -- Luật AS-04: đóng khiếu nại bắt buộc mức hài lòng 1 đến 5.
    if t.ticket_type = 'KN' and (p_satisfaction is null or p_satisfaction not between 1 and 5) then -- allow-number: thang 1 đến 5
      perform app.raise_error('HMT_TICKET_THIEU_HAI_LONG', 'Đóng khiếu nại cần ghi mức hài lòng của phụ huynh từ 1 đến 5.');
    end if;
    -- Luật AS-03, R-V2-24: nhóm con có nghiệp vụ chưa có phiếu thì đóng bằng tay kèm ghi chú.
    select c.business_type into v_biz from app.ticket_category c where c.code = t.category_code;
    if v_biz is not null and v_note is null then
      perform app.raise_error('HMT_TICKET_THIEU_GHI_CHU', 'Ticket có nghiệp vụ đi kèm: đóng bằng tay cần ghi chú (làm tay).');
    end if;
  end if;
  if p_to = 'DANG_XU_LY' and t.status_code = 'DA_DONG' then
    -- Luật AS-03: mở lại trong số ngày cho phép sau khi đóng.
    if t.closed_at is null or now() > t.closed_at + make_interval(days => app.get_setting_int('complaint_reopen_max_days')::integer) then
      perform app.raise_error('HMT_TICKET_QUA_HAN_MO_LAI', 'Đã quá số ngày cho phép mở lại ticket.');
    end if;
  end if;
  -- Luật AS-07: ra khỏi Chờ thông tin thì dời hạn bằng thời gian đã chờ.
  if t.status_code = 'CHO_THONG_TIN' and t.paused_at is not null then
    v_pause := now() - t.paused_at;
  end if;
  update app.ticket set
    status_code = p_to,
    resolution = coalesce(v_resolution, resolution),
    cancel_reason = case when p_to = 'DA_HUY' then v_note else cancel_reason end,
    satisfaction = case when p_to = 'DA_DONG' and t.ticket_type = 'KN' then p_satisfaction else satisfaction end,
    first_response_at = case when p_to = 'DANG_XU_LY' and first_response_at is null then now() else first_response_at end,
    paused_at = case when p_to = 'CHO_THONG_TIN' then now() else null end,
    response_due_at = case when v_pause is not null and first_response_at is null then response_due_at + v_pause else response_due_at end,
    resolve_due_at = case when v_pause is not null then resolve_due_at + v_pause else resolve_due_at end,
    resolved_at = case when p_to = 'DA_XU_LY' then now() when p_to = 'DANG_XU_LY' then null else resolved_at end,
    closed_at = case when p_to = 'DA_DONG' then now() when p_to = 'DANG_XU_LY' then null else closed_at end
   where id = p_id;
  insert into app.ticket_event (ticket_id, branch_id, event_type, from_status, to_status, note)
  values (p_id, t.branch_id, 'DOI_TRANG_THAI', t.status_code, p_to, v_note);
  -- Luật mig 953 (Soi UX CSKH 22/12): huỷ ticket thì phiếu nghiệp vụ chưa thực hiện của ticket huỷ theo, cùng giao dịch.
  if p_to = 'DA_HUY' then
    perform app.cancel_ticket_open_tasks(p_id, v_note);
  end if;
end;
$$;

-- (3) Dữ liệu cũ.
select app.cancel_ticket_open_tasks(t.id, t.cancel_reason)
  from app.ticket t
 where t.status_code = 'DA_HUY'
   and exists (select from app.ticket_task k where k.ticket_id = t.id and k.status_code in ('NHAP', 'CHO_DUYET', 'DA_DUYET'));

select set_config('hmt.migration', '', false);
