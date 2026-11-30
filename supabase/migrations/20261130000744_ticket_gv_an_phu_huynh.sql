-- Migration 744 (Code C, 30/11/2026, thẻ C-30-13): siết thêm quyền xem ticket theo R-GV-13, R-GV-25 (nối sau migration 740).
-- app.ticket_row (dòng ticket cho danh sách, chi tiết, ticket lớp của giáo viên): người chỉ là giáo viên không thấy họ tên phụ huynh
-- (sender_name khi ticket gắn phụ huynh), mức nâng cấp khiếu nại và lúc nâng cấp. Nhân viên thấy như cũ. Chép nguyên bản 20261119000425.
-- ---------------------------------------------------------------------------
create or replace function app.ticket_row(t app.ticket)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'id', t.id, 'code', t.code, 'title', t.title, 'ticket_type', t.ticket_type, 'branch_code', (select b.code from app.branch b where b.id = t.branch_id),
    'category_name', (select c.name from app.ticket_category c where c.code = t.category_code),
    -- Thêm cho danh sách theo khuôn CSN01: cột «Nhóm · Nhóm con» và «Học sinh».
    'group_name', (select g.name from app.ticket_category c join app.ticket_category g on g.code = c.parent_code where c.code = t.category_code),
    'student_name', (select st.full_name from app.student st where st.id = t.student_id),
    'priority_code', t.priority_code, 'status_code', t.status_code,
    'assignee_name', app.staff_display_name(t.assignee_id),
    -- R-GV-13: người chỉ là giáo viên không thấy họ tên phụ huynh; ticket do nhân viên gửi vẫn hiện tên người gửi.
    'sender_name', case when t.parent_id is not null and app.ticket_viewer_is_teacher_only() then null
                        else coalesce((select p.full_name from app.parent p where p.id = t.parent_id), app.staff_display_name(t.sender_user_id)) end,
    'resolve_due_at', t.resolve_due_at, 'created_at', t.created_at,
    'sla_state', case
      when t.status_code = 'DA_XU_LY' and t.resolved_at < now() - make_interval(days => app.get_setting_int('as_close_wait_days')::integer) then 'CHO_DONG'
      when t.status_code in ('DA_XU_LY', 'DA_DONG', 'DA_HUY') then 'KHONG'
      when now() > t.resolve_due_at then 'QUA_HAN'
      when t.resolve_due_at - now() < (t.resolve_due_at - t.created_at) * (app.get_setting_int('as_sla_warn_percent') / 100.0)::double precision then 'SAP_QUA_HAN' -- allow-number: phần trăm chia 100
      else 'KHONG' end,
    -- C32: mức nâng cấp hiện tại (null = chưa nâng cấp) và lúc nâng cấp gần nhất.
    -- R-GV-25: người chỉ là giáo viên không thấy mức nâng cấp khiếu nại và lúc nâng cấp.
    'escalation_level', case when app.ticket_viewer_is_teacher_only() then null else t.escalation_level end,
    'escalated_at', case when app.ticket_viewer_is_teacher_only() then null else t.escalated_at end);
$$;
