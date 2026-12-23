-- Migration 938 (lỗi CHẶN Soi UX 22/12, Chat 12:48 và 13:05): nút Hoàn tác trên toast chỉ trả bản ghi về trạng thái cũ khi bản ghi
-- CÒN ĐÚNG trạng thái mà thao tác vừa đặt. Trước đây bấm toast cũ sau khi bản ghi đã đổi tiếp (ví dụ lead đã tạo cơ hội, C4D) vẫn kéo
-- lead về C1. Giao diện gửi trạng thái mong đợi; máy chủ so với trạng thái hiện tại, khác thì từ chối HMT_HOAN_TAC_DA_DOI.
-- Hai hàm (ai gọi: như cũ, mỗi hàm tự kiểm quyền):
--   app.change_lead_stage(id, giai đoạn, nhóm con, giai đoạn mong đợi, nhóm con mong đợi): hai tham số cuối tuỳ chọn; trống thì như cũ
--     (đổi tay hai chiều theo R-CRM-09, không đổi luật).
--   app.reopen_appointment(id, trạng thái mong đợi): tuỳ chọn; trống thì như nút Mở lại (R-CRM-04).

select set_config('hmt.migration', 'on', false);

drop function if exists app.change_lead_stage(uuid, text, text);

create or replace function app.change_lead_stage(
  p_id uuid, p_stage_code text, p_substage_code text default null,
  p_expect_stage text default null, p_expect_substage text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_lead app.lead;
begin
  select * into v_lead from app.lead where id = p_id;
  if v_lead.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy lead.');
  end if;
  perform app.assert_can('LEAD', 'SUA', v_lead.branch_id);
  if v_lead.record_status = 'DA_GOP' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Lead này đã gộp vào bản khác, chỉ xem được.');
  end if;
  -- Luật mig 938: Hoàn tác chỉ khi lead còn đúng giai đoạn, nhóm con mà thao tác vừa đặt.
  if p_expect_stage is not null
     and (v_lead.stage_code is distinct from p_expect_stage or v_lead.substage_code is distinct from p_expect_substage) then
    perform app.raise_error('HMT_HOAN_TAC_DA_DOI', 'Lead đã đổi sau thao tác này, không hoàn tác được. Tải lại để xem giai đoạn hiện tại.');
  end if;
  -- Luật R-CRM-09: C4D chỉ hệ thống gắn.
  if p_substage_code = 'C4D' then
    perform app.raise_error('HMT_C4D_HE_THONG', 'Nhóm con "Tạo cơ hội thành công" do hệ thống tự gắn, không chọn được.');
  end if;
  perform app.assert_catalog_code_active('LEAD_STAGE', p_stage_code);
  if p_substage_code is not null then
    perform app.assert_catalog_code_active('LEAD_SUBSTAGE', p_substage_code);
  end if;
  -- Luật R-CRM-41: giai đoạn có nhóm con chọn tay thì phải chọn một nhóm con.
  if p_substage_code is null and exists (
       select from app.catalog_item s
         join app.catalog_item st on st.id = s.parent_id and st.catalog_code = 'LEAD_STAGE'
        where s.catalog_code = 'LEAD_SUBSTAGE' and st.code = p_stage_code and s.is_active and s.code <> 'C4D') then
    perform app.raise_error('HMT_THIEU_NHOM_CON',
      format('Chọn nhóm con khi chuyển lead sang giai đoạn %s.', p_stage_code));
  end if;
  update app.lead set stage_code = p_stage_code, substage_code = p_substage_code where id = p_id;
end;
$$;

drop function if exists app.reopen_appointment(uuid);

create or replace function app.reopen_appointment(p_id uuid, p_expect_status text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_appt app.appointment := app.appointment_for_update(p_id, 'SUA');
begin
  if v_appt.status = 'CHUA_LAM' then
    perform app.raise_error('HMT_LICH_HEN_TRANG_THAI_SAI', 'Lịch hẹn này chưa làm, không cần mở lại.');
  end if;
  -- Luật mig 938: Hoàn tác chỉ khi lịch còn đúng trạng thái thao tác vừa đặt (Hoàn thành hoặc Huỷ).
  if p_expect_status is not null and v_appt.status is distinct from p_expect_status then
    perform app.raise_error('HMT_HOAN_TAC_DA_DOI', 'Lịch hẹn đã đổi sau thao tác này, không hoàn tác được. Tải lại để xem trạng thái hiện tại.');
  end if;
  update app.appointment
     set status = 'CHUA_LAM', cancel_reason_code = null, cancel_note = null,
         completed_at = null, completed_by = null, cancelled_at = null, cancelled_by = null,
         result_code = null, result_note = null,
         reopened_at = now(), reopened_by = auth.uid()
   where id = p_id;
  -- Luật R-CRM-04: mở lại ghi lịch sử, không đổi giai đoạn, không tạo việc, không báo ai.
  perform app.add_appointment_note(v_appt, format('Mở lại lịch hẹn "%s" (hẹn lúc %s), trước đó %s.', v_appt.title,
    to_char(v_appt.scheduled_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY HH24:MI'),
    case v_appt.status when 'HOAN_THANH' then 'đã hoàn thành' else 'đã huỷ' end));
end;
$$;

revoke execute on function app.change_lead_stage(uuid, text, text, text, text), app.reopen_appointment(uuid, text) from public, anon;
grant execute on function app.change_lead_stage(uuid, text, text, text, text), app.reopen_appointment(uuid, text) to authenticated;

select set_config('hmt.migration', '', false);
