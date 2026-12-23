-- A-1205-03 (Code A, 05/12/2026; Ra soát RS-1205-02, anh Trường duyệt PA1): hộp thoại tạo phiếu nghiệp vụ phải nói ĐÚNG phiếu này qua ai duyệt,
-- đọc từ cấu hình thật (QT-15), không viết cứng câu «cần quản lý cơ sở rồi kế toán duyệt» trong giao diện.
-- Làm gì: thêm app.preview_task_route(ticket, cơ sở đích): cấp duyệt thật và người duyệt dự kiến của phiếu sẽ tạo từ ticket. Chỉ ĐỌC, không ghi gì.
-- Luật: R-CS-07 (cấp duyệt 1–3 cấp, Chuyển cơ sở hai cơ sở), R-V2-24 (loại phiếu theo nhóm con), QT-15 (cấp duyệt theo phiên bản có hiệu lực hôm nay).
-- Chỉ mục: không thêm (đọc một ticket theo khoá chính, tra user_role đã có chỉ mục).

-- app.preview_task_route(p_ticket_id, p_dest_branch_id): cấp duyệt và tên người duyệt dự kiến cho phiếu sẽ tạo từ ticket này.
-- Ai gọi: người có quyền Sửa ticket ở cơ sở của ticket (cùng điều kiện tạo phiếu, app.create_ticket_task). Đầu vào: ticket; cơ sở đích (chỉ khi Chuyển cơ sở).
-- Kết quả jsonb: null khi nhóm con của ticket không dùng phiếu nghiệp vụ; còn lại {task_type, steps:[{level, role, branch_name, approver}]},
--   role: QUAN_LY_CO_SO | KE_TOAN | QUAN_LY_CO_SO_DICH; approver: tên (tối đa hai, «…» nếu nhiều hơn) hoặc null khi chưa có ai giữ vai ở cơ sở đó.
-- Lỗi: HMT_KHONG_TIM_THAY, HMT_KHONG_CO_QUYEN. Phiếu thật chụp lại cấp duyệt lúc tạo; kết quả này chỉ là dự kiến theo cấu hình hôm nay.
create or replace function app.preview_task_route(p_ticket_id uuid, p_dest_branch_id uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  v_type text;
  v_levels text[];
  v_steps jsonb := '[]'::jsonb;
  v_level text;
  v_branch uuid;
  v_branch_name text;
begin
  select * into t from app.ticket where id = p_ticket_id;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  -- Luật: cùng quyền với tạo phiếu (Sửa ticket ở cơ sở của ticket).
  perform app.assert_can('TICKET', 'SUA', t.branch_id);
  -- Luật R-V2-24: loại phiếu do nhóm con của ticket quyết định.
  select c.business_type into v_type from app.ticket_category c where c.code = t.category_code;
  if v_type is null then
    return null;
  end if;
  -- Luật QT-15: cấp duyệt có hiệu lực hôm nay (giờ Việt Nam).
  v_levels := app.ticket_task_levels(v_type, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  -- Luật R-CS-07: Chuyển cơ sở (Chuyển lớp có cơ sở đích khác) duyệt ở cơ sở đi rồi cơ sở đến, giống app.create_ticket_task.
  if v_type = 'CHUYEN_LOP' and p_dest_branch_id is not null and p_dest_branch_id is distinct from t.branch_id then
    v_levels := array['QUAN_LY_CO_SO', 'QUAN_LY_CO_SO_DICH'];
  end if;
  if v_levels is null then
    return null;
  end if;
  foreach v_level in array v_levels loop
    -- Quản lý cơ sở đích duyệt ở cơ sở đến; mọi cấp khác tính theo cơ sở của ticket (Kế toán không theo cơ sở).
    v_branch := case when v_level = 'QUAN_LY_CO_SO_DICH' then p_dest_branch_id else t.branch_id end;
    select b.name into v_branch_name from app.branch b where b.id = v_branch;
    v_steps := v_steps || jsonb_build_array(jsonb_build_object(
      'level', jsonb_array_length(v_steps) + 1,
      'role', v_level,
      'branch_name', case when v_level = 'KE_TOAN' then null else v_branch_name end,
      'approver', app.ticket_task_next_approver(v_branch, case when v_level = 'QUAN_LY_CO_SO_DICH' then 'QUAN_LY_CO_SO' else v_level end)));
  end loop;
  return jsonb_build_object('task_type', v_type, 'steps', v_steps);
end;
$$;
revoke execute on function app.preview_task_route(uuid, uuid) from public, anon;
grant execute on function app.preview_task_route(uuid, uuid) to authenticated;
