-- Migration 740 (Code C, 30/11/2026, thẻ C-30-10): siết quyền xem ticket theo R-GV-25 (BA Cổng Giáo viên 29/11 mục 9; Chat duyệt 30/11).
-- (1) Nhật ký ticket có cột visibility: NOI_BO (ghi chú nội bộ, mặc định; mọi dòng có trước coi là nội bộ) hoặc GIAO_VIEN (trao đổi với giáo viên).
-- (2) app.ticket_viewer_is_teacher_only(): người chỉ giữ vai Giáo viên/Trợ giảng (không vai nhân viên nào khác). Một hàm dùng chung, không rải luật.
--     Người như vậy đọc thẳng nhật ký chỉ thấy dòng GIAO_VIEN; qua get_ticket thấy thêm mốc tạo, đổi trạng thái (không kèm chữ).
-- (3) Ô xử lý khiếu nại (người bị phản ánh, mong muốn của khách, nguyên nhân gốc, ghi chú đền bù, điểm hài lòng): thu quyền đọc cột khỏi
--     authenticated (Chat chọn cách A), đọc qua app.ticket_private (security definer): trả giá trị cho nhân viên thấy ticket, null cho người chỉ là giáo viên.
--     Hàm invoker đọc nguyên dòng app.ticket chuyển sang app.ticket_rows_redacted() (cùng kiểu dòng, các ô trên để null; RLS ticket_read áp như cũ).
--     Cột MỚI thêm vào app.ticket sau này phải grant select (cột) cho authenticated và thêm vào app.ticket_rows_redacted.
-- (4) app.add_ticket_note thêm loại ghi chú; người chỉ là giáo viên ghi được trao đổi (GIAO_VIEN) trên ticket mình xem được, chưa Đóng/Huỷ.
-- (5) Phiếu xử lý của ticket (ticket_task, lịch sử ticket_task_event: lý do, dữ liệu phiếu, chữ ghi): người chỉ là giáo viên không đọc được,
--     kể cả đọc thẳng bảng; get_ticket_task, danh sách phiếu trong get_ticket theo RLS nên cũng không thấy; app.preview_stop_task_money chặn riêng.
-- ---------------------------------------------------------------------------

-- (1) Loại ghi chú. Thêm cột có mặc định không chạy trigger chặn sửa (ticket_event_no_update).
alter table app.ticket_event add column visibility text not null default 'NOI_BO' check (visibility in ('NOI_BO', 'GIAO_VIEN'));
comment on column app.ticket_event.visibility is 'R-GV-25: NOI_BO = ghi chú nội bộ (mặc định, dòng cũ); GIAO_VIEN = trao đổi với giáo viên. Đã lưu không đổi loại.';

-- (2) Người xem hẹp.
create or replace function app.ticket_viewer_is_teacher_only()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  -- Luật R-GV-25: có vai Giáo viên hoặc Trợ giảng và không giữ vai nhân viên nào khác (vai Phụ huynh, Học sinh không phải vai nhân viên).
  select exists (select from app.user_role r where r.user_id = (select auth.uid()) and r.is_active and r.role_code in ('TEACHER', 'TA'))
     and not exists (select from app.user_role r where r.user_id = (select auth.uid()) and r.is_active
                                                   and r.role_code not in ('TEACHER', 'TA', 'PARENT', 'STUDENT'));
$$;
revoke execute on function app.ticket_viewer_is_teacher_only() from public, anon;
grant execute on function app.ticket_viewer_is_teacher_only() to authenticated;

-- Ticket thấy được: đúng điều kiện policy ticket_read (migration 157). Sửa policy đó thì sửa cả hàm này.
create or replace function app.ticket_visible(p_branch_id uuid, p_created_by uuid, p_assignee_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case app.permission_scope('TICKET', 'XEM')
           when 'TOAN_HE_THONG' then true
           when 'CO_SO' then p_branch_id = app.current_branch_id()
           when 'DUOC_PHAN_CONG' then (select auth.uid()) in (p_created_by, p_assignee_id)
           else false end;
$$;
revoke execute on function app.ticket_visible(uuid, uuid, uuid) from public, anon, authenticated;

alter policy ticket_event_read on app.ticket_event using (
  exists (select from app.ticket t where t.id = ticket_event.ticket_id)
  and (visibility = 'GIAO_VIEN' or not (select app.ticket_viewer_is_teacher_only())));

-- (3) Thu quyền đọc ô xử lý khiếu nại; các cột còn lại đọc như cũ (RLS ticket_read không đổi).
revoke select on app.ticket from authenticated;
grant select (id, code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, status_code, team_code, assignee_id, parent_id, sender_user_id, student_id, class_id, enrollment_id, related_ticket_id, resolution, cancel_reason, response_due_at, resolve_due_at, first_response_at, resolved_at, closed_at, paused_at, created_at, created_by, updated_at, updated_by, complaint_date, escalation_level, escalated_at, escalated_by, is_demo) on app.ticket to authenticated;

-- Dòng ticket cùng kiểu app.ticket, ô xử lý khiếu nại để null. Không security definer: RLS ticket_read áp theo người gọi.
create or replace function app.ticket_rows_redacted()
returns setof app.ticket
language sql
stable
set search_path = ''
as $$
  select (t.id, t.code, t.ticket_type, t.branch_id, t.title, t.description, t.channel_code, t.category_code, t.priority_code, t.status_code, t.team_code, t.assignee_id, t.parent_id, t.sender_user_id, t.student_id, t.class_id, t.enrollment_id, null::uuid, t.related_ticket_id, null::smallint, t.resolution, t.cancel_reason, t.response_due_at, t.resolve_due_at, t.first_response_at, t.resolved_at, t.closed_at, t.paused_at, t.created_at, t.created_by, t.updated_at, t.updated_by, t.complaint_date, null::text, null::text, null::text, t.escalation_level, t.escalated_at, t.escalated_by, t.is_demo)::app.ticket from app.ticket t;
$$;
revoke execute on function app.ticket_rows_redacted() from public, anon;
grant execute on function app.ticket_rows_redacted() to authenticated;

-- Ô xử lý khiếu nại của một ticket: không có dòng nếu người gọi không thấy ticket hoặc chỉ là giáo viên (R-GV-25).
create or replace function app.ticket_private(p_id uuid)
returns table (accused_user_id uuid, satisfaction smallint, customer_wish text, root_cause text, compensation_note text)
language sql
stable
security definer
set search_path = ''
as $$
  select t.accused_user_id, t.satisfaction, t.customer_wish, t.root_cause, t.compensation_note
    from app.ticket t
   where t.id = p_id and app.ticket_visible(t.branch_id, t.created_by, t.assignee_id) and not app.ticket_viewer_is_teacher_only();
$$;
revoke execute on function app.ticket_private(uuid) from public, anon;
grant execute on function app.ticket_private(uuid) to authenticated;

-- Lịch sử ticket theo người xem: nhân viên thấy mọi dòng; người chỉ là giáo viên thấy mốc tạo, đổi trạng thái (không kèm chữ) và dòng trao đổi.
create or replace function app.ticket_events_for_viewer(p_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with v as (select app.ticket_viewer_is_teacher_only() as narrow)
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', e.id, 'event_type', e.event_type, 'from_status', e.from_status, 'to_status', e.to_status,
           'note', case when not v.narrow or e.visibility = 'GIAO_VIEN' then e.note end, 'visibility', e.visibility,
           'created_at', e.created_at, 'created_by_name', app.staff_display_name(e.created_by)) order by e.seq), '[]'::jsonb)
    from app.ticket t
    cross join v
    join app.ticket_event e on e.ticket_id = t.id
   where t.id = p_id and app.ticket_visible(t.branch_id, t.created_by, t.assignee_id)
     and (not v.narrow or e.visibility = 'GIAO_VIEN' or e.event_type in ('TAO', 'DOI_TRANG_THAI'));
$$;
revoke execute on function app.ticket_events_for_viewer(uuid) from public, anon;
grant execute on function app.ticket_events_for_viewer(uuid) to authenticated;

-- Báo cáo BC-10: hai ô người bị khiếu nại, điểm hài lòng đọc qua app.ticket_private (giữ nguyên cột và thứ tự).
create or replace view report.ticket_summary with (security_invoker = true) as
select t.id as ticket_id, t.code, t.ticket_type, t.branch_id, t.category_code,
       c.parent_code as group_code, c.business_type,
       t.priority_code, t.status_code,
       ((t.created_at at time zone 'Asia/Ho_Chi_Minh')::date - extract(day from (t.created_at at time zone 'Asia/Ho_Chi_Minh'))::int + 1) as month_start,
       t.assignee_id, p.accused_user_id, t.class_id, t.student_id,
       p.satisfaction,
       (t.first_response_at is not null and t.first_response_at <= t.response_due_at) as response_on_time,
       (t.first_response_at is null and t.status_code <> 'DA_HUY' and now() > t.response_due_at) as response_overdue_open,
       (t.resolved_at is not null and t.resolved_at <= t.resolve_due_at) as resolve_on_time,
       (t.resolved_at is null and t.status_code not in ('DA_HUY', 'DA_XU_LY', 'DA_DONG') and now() > t.resolve_due_at) as resolve_overdue_open,
       case when t.resolved_at is not null then extract(epoch from (t.resolved_at - t.created_at)) / 3600.0 end as resolve_hours -- allow-number: đổi giây sang giờ
  from app.ticket t
  join app.ticket_category c on c.code = t.category_code
  left join lateral app.ticket_private(t.id) p on true;

-- Các hàm invoker từng đọc nguyên dòng app.ticket: chép nguyên bản, chỉ đổi nguồn dòng sang app.ticket_rows_redacted().
-- app.ticket_filter_rows: chép nguyên bản 20261121000600.
create or replace function app.ticket_filter_rows(p_filters jsonb default '{}'::jsonb)
returns setof app.ticket
language sql
stable
set search_path = ''
as $$
  select t.* from app.ticket_rows_redacted() t
   where (p_filters ->> 'ticket_type' is null or t.ticket_type = p_filters ->> 'ticket_type')
     and (p_filters ->> 'status_code' is null or t.status_code = p_filters ->> 'status_code')
     and (p_filters ->> 'category_code' is null or t.category_code = p_filters ->> 'category_code')
     and (p_filters ->> 'priority_code' is null or t.priority_code = p_filters ->> 'priority_code')
     and (p_filters ->> 'branch_id' is null or t.branch_id = (p_filters ->> 'branch_id')::uuid)
     and (p_filters ->> 'assignee_id' is null or t.assignee_id = (p_filters ->> 'assignee_id')::uuid)
     and (p_filters ->> 'parent_id' is null or t.parent_id = (p_filters ->> 'parent_id')::uuid)
     and (p_filters ->> 'student_id' is null or t.student_id = (p_filters ->> 'student_id')::uuid)
     and (coalesce((p_filters ->> 'no_assignee')::boolean, false) = false or t.assignee_id is null)
     and (p_filters ->> 'group_code' is null
          or exists (select from app.ticket_category c where c.code = t.category_code and coalesce(c.parent_code, c.code) = p_filters ->> 'group_code'))
     and (coalesce((p_filters ->> 'mine')::boolean, false) = false or t.created_by = auth.uid() or t.assignee_id = auth.uid())
     and (nullif(btrim(coalesce(p_filters ->> 'q', '')), '') is null
          or t.code ilike '%' || btrim(p_filters ->> 'q') || '%' or t.title ilike '%' || btrim(p_filters ->> 'q') || '%')
     and (nullif(p_filters ->> 'sla_state', '') is null or app.ticket_row(t) ->> 'sla_state' = p_filters ->> 'sla_state');
$$;

-- app.get_ticket_task: chép nguyên bản 20261126000683.
create or replace function app.get_ticket_task(p_id uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  k app.ticket_task;
  t app.ticket;
  v_is_acc boolean := exists (select from app.user_role ur where ur.user_id = auth.uid() and ur.is_active and ur.role_code in ('ACCOUNTANT', 'ADMIN'));
  -- Luật R-CS-07 (N0 #18): cấp Quản lý cơ sở chỉ Trưởng cơ sở hoặc Admin thấy nút Duyệt; Kế toán không.
  v_is_mgr boolean := exists (select from app.user_role ur where ur.user_id = auth.uid() and ur.is_active and ur.role_code in ('BRANCH_MANAGER', 'ADMIN'));
begin
  select * into k from app.ticket_task where id = p_id;
  if k.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu.');
  end if;
  select * into t from app.ticket_rows_redacted() r where r.id = k.ticket_id;
  return jsonb_build_object(
    'task', jsonb_build_object(
      'id', k.id, 'code', k.code, 'task_type', k.task_type, 'status_code', k.status_code, 'reason', k.reason, 'payload', k.payload, 'result', k.result,
      'level', k.current_level, 'level_total', cardinality(k.levels), 'levels', to_jsonb(k.levels),
      'reject_reason', k.reject_reason, 'cancel_reason', k.cancel_reason, 'branch_id', k.branch_id,
      'branch_code', (select b.code from app.branch b where b.id = k.branch_id),
      'created_at', k.created_at, 'submitted_at', k.submitted_at, 'approved_at', k.approved_at, 'executed_at', k.executed_at,
      'created_by_name', app.staff_display_name(k.created_by),
      -- C60: người duyệt dự kiến của cấp đang chờ (CSN-05, CSN-06).
      'next_approver', case when k.status_code = 'CHO_DUYET' then app.ticket_task_next_approver(k.branch_id, k.levels[k.current_level]) end,
      'can_approve', k.status_code = 'CHO_DUYET' and (k.created_by is distinct from auth.uid() or ('KE_TOAN' = any (k.levels) and 'ADMIN' = any (app.current_roles()))) and app.has_permission('TICKET', 'DUYET')
                      and case when k.levels[k.current_level] = 'KE_TOAN' then v_is_acc else v_is_mgr end,
      'is_creator', k.created_by is not distinct from auth.uid()),
    'ticket', jsonb_build_object('id', t.id, 'code', t.code, 'title', t.title, 'status_code', t.status_code,
                                  'student_name', (select s.full_name from app.student s where s.id = t.student_id)),
    -- C-23-23 (CSN07_duyet_chuyen_lop): tóm tắt cho hộp Duyệt phiếu Chuyển lớp: lớp hiện tại, lớp mới, ngày bắt đầu, giờ còn lại (chỉ đọc, giờ do sổ giờ tính).
    'transfer', case when k.task_type = 'CHUYEN_LOP' then jsonb_build_object(
      'from_class', app.task_class_summary((select ec.class_id from app.enrollment_class ec
                                              where ec.enrollment_id = nullif(k.payload ->> 'enrollment_id', '')::uuid and ec.end_date is null limit 1)),
      'to_class', app.task_class_summary(nullif(k.payload ->> 'to_class_id', '')::uuid),
      'start_date', k.payload ->> 'start_date',
      'hours_left', coalesce((select sum(l.hours) from app.hour_ledger l where l.enrollment_id = nullif(k.payload ->> 'enrollment_id', '')::uuid), 0)::numeric(6, 2)) end,
    'events', coalesce((select jsonb_agg(jsonb_build_object(
        'id', e.id, 'event_type', e.event_type, 'from_status', e.from_status, 'to_status', e.to_status, 'note', e.note,
        'created_at', e.created_at, 'created_by_name', app.staff_display_name(e.created_by)) order by e.seq)
      from app.ticket_task_event e where e.task_id = k.id), '[]'::jsonb));
end;
$$;

-- app.get_ticket: chép nguyên bản 20261116000352; ô xử lý khiếu nại qua app.ticket_private, lịch sử qua app.ticket_events_for_viewer.
create or replace function app.get_ticket(p_id uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  t app.ticket;
  pv record;
begin
  -- R-GV-25: đọc dòng qua app.ticket_rows_redacted (RLS ticket_read áp như cũ); ô xử lý khiếu nại lấy riêng qua app.ticket_private.
  select * into t from app.ticket_rows_redacted() r where r.id = p_id;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  select * into pv from app.ticket_private(p_id);
  return jsonb_build_object(
    'ticket', app.ticket_row(t) || jsonb_build_object(
      'branch_id', t.branch_id, 'description', t.description, 'channel_code', t.channel_code, 'category_code', t.category_code, 'team_code', t.team_code,
      'student_name', (select s.full_name from app.student s where s.id = t.student_id),
      'class_id', t.class_id, 'related_ticket_id', t.related_ticket_id,
      -- Thêm cho khung liên kết của CSN-03: mã lớp, mã ghi danh, mã ticket gốc (RLS của lớp, ghi danh, ticket áp dụng như mọi truy vấn khác: không thấy thì null).
      'class_code', (select c.code from app.class c where c.id = t.class_id),
      'enrollment_code', (select e.code from app.enrollment e where e.id = t.enrollment_id),
      'related_ticket_code', (select r.code from app.ticket r where r.id = t.related_ticket_id),
      'resolution', t.resolution, 'cancel_reason', t.cancel_reason, 'satisfaction', pv.satisfaction,
      'response_due_at', t.response_due_at, 'first_response_at', t.first_response_at, 'resolved_at', t.resolved_at, 'closed_at', t.closed_at,
      'nature_code', (select c.nature_code from app.ticket_category c where c.code = t.category_code),
      'business_type', (select c.business_type from app.ticket_category c where c.code = t.category_code),
      'accused_user_id', pv.accused_user_id, 'accused_name', app.staff_display_name(pv.accused_user_id),
      'complaint_date', t.complaint_date, 'customer_wish', pv.customer_wish, 'root_cause', pv.root_cause, 'compensation_note', pv.compensation_note),
    'tasks', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'code', k.code, 'task_type', k.task_type, 'status_code', k.status_code, 'created_at', k.created_at) order by k.created_at desc, k.id) from app.ticket_task k where k.ticket_id = t.id), '[]'::jsonb),
    'children', coalesce((select jsonb_agg(app.ticket_row(c) order by c.created_at, c.id) from app.ticket_rows_redacted() c where c.related_ticket_id = t.id), '[]'::jsonb),
    'events', app.ticket_events_for_viewer(t.id));
end;
$$;

-- (4) Ghi chú có loại. Bản cũ hai tham số (migration 219) bỏ; gọi hai tham số vẫn chạy (loại mặc định NOI_BO).
drop function app.add_ticket_note(uuid, text);
create or replace function app.add_ticket_note(p_id uuid, p_note text, p_visibility text default 'NOI_BO')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_vis text := coalesce(nullif(p_visibility, ''), 'NOI_BO');
begin
  select * into t from app.ticket where id = p_id;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  perform app.require_feature('AFTERSALE', t.branch_id);
  if v_vis not in ('NOI_BO', 'GIAO_VIEN') then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn loại ghi chú: nội bộ hoặc trao đổi với giáo viên.');
  end if;
  -- Luật R-GV-25: người chỉ là giáo viên ghi được trao đổi trên ticket mình xem được, không ghi được ghi chú nội bộ; nhân viên theo Ticket · Sửa.
  if app.ticket_viewer_is_teacher_only() then
    if v_vis <> 'GIAO_VIEN' or not app.ticket_visible(t.branch_id, t.created_by, t.assignee_id) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Giáo viên chỉ ghi được trao đổi trên ticket của mình.');
    end if;
  else
    perform app.assert_can('TICKET', 'SUA', t.branch_id);
  end if;
  -- Luật: ghi chú không rỗng.
  if v_note is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Nhập nội dung ghi chú.');
  end if;
  -- Luật AS-02: ticket đã đóng hoặc đã huỷ thì chỉ xem.
  if t.status_code in ('DA_DONG', 'DA_HUY') then
    perform app.raise_error('HMT_TICKET_TRANG_THAI_SAI', 'Ticket đã đóng hoặc đã huỷ, không thêm ghi chú được.');
  end if;
  insert into app.ticket_event (ticket_id, branch_id, event_type, note, visibility) values (p_id, t.branch_id, 'GHI_CHU', v_note, v_vis);
end;
$$;
revoke execute on function app.add_ticket_note(uuid, text, text) from public, anon;
grant execute on function app.add_ticket_note(uuid, text, text) to authenticated;

-- (5) Phiếu xử lý: người chỉ là giáo viên không đọc (R-GV-25: không thấy chữ trên mọi loại dòng lịch sử khác).
alter policy ticket_task_read on app.ticket_task using (
  exists (select from app.ticket t where t.id = ticket_task.ticket_id)
  and not (select app.ticket_viewer_is_teacher_only()));
alter policy ticket_task_event_read on app.ticket_task_event using (
  exists (select from app.ticket_task k where k.id = ticket_task_event.task_id)
  and not (select app.ticket_viewer_is_teacher_only()));

-- app.preview_stop_task_money: chép nguyên bản 20261124000658, thêm chặn người chỉ là giáo viên.
create or replace function app.preview_stop_task_money(p_task_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  k app.ticket_task;
  v_enr uuid;
  v_bal jsonb;
  v_ref jsonb;
  v_ref_err text;
  v_kind text;
  v_hours numeric;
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
  if k.task_type not in ('DUNG_HOC', 'HOAN_PHI') then
    perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Chỉ phiếu Dừng học hoặc Hoàn học phí có bảng tiền xem trước.');
  end if;
  v_enr := nullif(k.payload ->> 'enrollment_id', '')::uuid;
  if v_enr is null then
    perform app.raise_error('HMT_PHIEU_DU_LIEU_SAI', 'Phiếu thiếu ghi danh.');
  end if;

  if k.task_type = 'DUNG_HOC' then
    -- Luật R-GD-16, R-TIEN-33: số dư giữ = giờ mua còn lại × giá sau chiết khấu; giờ tặng còn lại huỷ.
    v_bal := app.compute_stop_balance(v_enr);
    -- Luật R-TIEN-28: hoàn toàn bộ; lỗi nghiệp vụ (không còn tiền hoàn…) trả về dạng mã, không làm hỏng trang phiếu.
    begin
      v_ref := app.compute_refund(v_enr, 'TOAN_BO');
    exception when others then
      get stacked diagnostics v_ref_err = pg_exception_hint;
      v_ref := null;
    end;
    return jsonb_build_object(
      'task_type', k.task_type, 'money_mode', coalesce(nullif(k.payload ->> 'money_mode', ''), 'GIU_SO_DU'),
      'hours_left', v_bal -> 'hours_left', 'hours_cancelled', v_bal -> 'hours_cancelled', 'unit_price_net', v_bal -> 'unit_price_net',
      'balance_amount', v_bal -> 'balance_amount',
      'paid_amount', v_ref -> 'paid_amount', 'fee_percent', v_ref -> 'fee_percent', 'fee_amount', v_ref -> 'fee_amount',
      'refund_amount', v_ref -> 'refund_amount', 'refund_error', case when v_ref is null then coalesce(v_ref_err, 'HMT_HOAN_PHI_KHONG_CON_TIEN') end,
      'refund_kind', 'TOAN_BO',
      'used_amount', round((v_ref ->> 'hours_used')::numeric * (v_ref ->> 'unit_price_base')::numeric)::bigint,
      'prior_refund_amount', greatest((v_ref ->> 'paid_amount')::bigint - round((v_ref ->> 'hours_used')::numeric * (v_ref ->> 'unit_price_base')::numeric)::bigint - (v_ref ->> 'base_amount')::bigint, 0),
      'base_amount', v_ref -> 'base_amount');
  end if;

  -- Phiếu Hoàn học phí: loại và giờ hoàn lấy từ payload của phiếu.
  v_kind := coalesce(nullif(k.payload ->> 'kind', ''), 'TOAN_BO');
  v_hours := nullif(k.payload ->> 'hours', '')::numeric;
  begin
    v_ref := app.compute_refund(v_enr, v_kind, v_hours);
  exception when others then
    get stacked diagnostics v_ref_err = pg_exception_hint;
    v_ref := null;
  end;
  return jsonb_build_object(
    'task_type', k.task_type, 'paid_amount', v_ref -> 'paid_amount', 'fee_percent', v_ref -> 'fee_percent', 'fee_amount', v_ref -> 'fee_amount',
    'unit_price_net', v_ref -> 'unit_price_net', 'refund_amount', v_ref -> 'refund_amount',
    'refund_error', case when v_ref is null then coalesce(v_ref_err, 'HMT_HOAN_PHI_KHONG_CON_TIEN') end,
    -- D-23-45: các dòng để bảng cộng khớp (cùng cách suy với phiếu chi, migration 654): hoàn toàn bộ = đã đóng − giờ đã học − đã hoàn trước = còn lại; hoàn một phần = giờ hoàn × giá sau chiết khấu.
    'refund_kind', v_kind, 'hours_refund', v_ref -> 'hours_refund', 'base_amount', v_ref -> 'base_amount',
    'used_amount', case when v_kind = 'TOAN_BO' then round((v_ref ->> 'hours_used')::numeric * (v_ref ->> 'unit_price_base')::numeric)::bigint end,
    'prior_refund_amount', case when v_kind = 'TOAN_BO' then greatest((v_ref ->> 'paid_amount')::bigint - round((v_ref ->> 'hours_used')::numeric * (v_ref ->> 'unit_price_base')::numeric)::bigint - (v_ref ->> 'base_amount')::bigint, 0) else 0 end);
end;
$$;
