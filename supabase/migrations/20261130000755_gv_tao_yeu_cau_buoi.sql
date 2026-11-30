-- Migration 755 (Code C, 30/11/2026, thẻ C-30-23, Chat chốt 14:50): «Tạo yêu cầu» ở cổng Giáo viên theo khung GV2-06_tao_yeu_cau.
-- a) Ô «Buổi» cho mọi ticket giáo viên: cột app.ticket.session_id (không bắt buộc). teacher_create_ticket nhận session_id, kiểm buổi thuộc
--    lớp đã chọn và người tạo được phân công ở lớp (R-CS-10). Nhóm con Sửa sau Done (C-30-03) vẫn kiểm như migration 729 và nay hiện trong form.
--    Danh sách (teacher_class_tickets) đọc buổi từ cột này, còn thiếu thì lấy buổi của yêu cầu Sửa sau Done (ticket cũ).
--    Luật #917 (R-GV-25): cột mới phải grant select cho authenticated và thêm vào app.ticket_rows_redacted.
-- b) «Mức độ» gắn sẵn theo nhóm con (chỉ đọc ở form): teacher_ticket_options trả default_priority và edit_target của nhóm con.
-- c) Khối «Sau khi gửi»: app.teacher_ticket_preview(nhóm con) trả đội nhận, cơ sở, mức độ và hạn xử lý tính theo SLA (như create_ticket),
--    không ghi gì.
-- d) Bỏ ô Ảnh đính kèm tới khi có R2 (giai đoạn 4). Không đổi DB.

-- ---------------------------------------------------------------------------
-- a) Cột buổi.
-- ---------------------------------------------------------------------------
alter table app.ticket add column session_id uuid references app.class_session (id);
comment on column app.ticket.session_id is 'Buổi học gắn với yêu cầu (ô «Buổi» khi giáo viên tạo yêu cầu, GV2-06). Không bắt buộc.';
-- Chỉ mục (lý do): khoá ngoại; tra yêu cầu theo buổi (trang Buổi, chi tiết buổi). Phần lớn ticket không gắn buổi nên chỉ mục một phần.
create index ticket_session_idx on app.ticket (session_id) where session_id is not null;
grant select (session_id) on app.ticket to authenticated;

-- app.ticket_rows_redacted: chép nguyên bản migration 740, thêm t.session_id ở cuối (cột mới nằm cuối kiểu dòng app.ticket).
create or replace function app.ticket_rows_redacted()
returns setof app.ticket
language sql
stable
set search_path = ''
as $$
  select (t.id, t.code, t.ticket_type, t.branch_id, t.title, t.description, t.channel_code, t.category_code, t.priority_code, t.status_code, t.team_code, t.assignee_id, t.parent_id, t.sender_user_id, t.student_id, t.class_id, t.enrollment_id, null::uuid, t.related_ticket_id, null::smallint, t.resolution, t.cancel_reason, t.response_due_at, t.resolve_due_at, t.first_response_at, t.resolved_at, t.closed_at, t.paused_at, t.created_at, t.created_by, t.updated_at, t.updated_by, t.complaint_date, null::text, null::text, null::text, t.escalation_level, t.escalated_at, t.escalated_by, t.is_demo, t.session_id)::app.ticket from app.ticket t;
$$;

-- app.ticket_session_json (migration 750): đọc ô Buổi của ticket trước, ticket cũ chưa có thì lấy buổi của yêu cầu Sửa sau Done.
-- Đổi sang chạy quyền người gọi (RLS ticket, buổi, yêu cầu sửa áp như mọi truy vấn): app.teacher_ticket_detail chạy quyền người gọi
-- nên phải gọi được hàm này; không thấy ticket hay buổi thì trả null, không lộ buổi của ticket người khác.
create or replace function app.ticket_session_json(p_ticket_id uuid)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object('session_id', cs.id, 'session_no', cs.session_no, 'session_date', cs.session_date)
    from app.class_session cs
   where cs.id = coalesce((select t.session_id from app.ticket t where t.id = p_ticket_id),
                          (select r.session_id from app.session_edit_request r where r.ticket_id = p_ticket_id order by r.created_at limit 1));
$$;
revoke execute on function app.ticket_session_json(uuid) from public, anon;
grant execute on function app.ticket_session_json(uuid) to authenticated;

-- app.teacher_ticket_detail (migration 749): chép nguyên bản, thêm 'session' để trang chi tiết hiện ô Buổi (khung GV2-06_chi_tiet_ticket).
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
  return v || jsonb_build_object(
    'session', app.ticket_session_json(t.id),
    'viewer', jsonb_build_object(
      'created_by_name', app.staff_display_name(t.created_by),
      'is_creator', v_me = t.created_by,
      'can_reply', (v_me = t.created_by or v_me is not distinct from t.assignee_id) and t.status_code not in ('DA_DONG', 'DA_HUY'),
      'can_confirm', v_me = t.created_by and t.status_code = 'DA_XU_LY' and t.ticket_type = 'GV'));
end;
$$;

-- app.teacher_create_ticket: chép migration 729, thêm kiểm và ghi buổi (Luật R-CS-10: buổi thuộc lớp đã chọn, lớp mình được phân công).
create or replace function app.teacher_create_ticket(p_data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_class uuid := nullif(p_data ->> 'class_id', '')::uuid;
  v_student uuid := nullif(p_data ->> 'student_id', '')::uuid;
  v_session uuid := nullif(p_data ->> 'session_id', '')::uuid;
  k app.class;
  v_target text;
  v_att uuid;
  v_result jsonb;
begin
  if not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng tạo được ticket giáo viên.');
  end if;
  if v_class is not null then
    select * into k from app.class where id = v_class;
    -- Luật R-CS-10: lớp phải thuộc cơ sở của người tạo và người tạo được phân công ở lớp đó.
    if k.id is null or (not app.has_role_or_admin('{}')
       and (k.branch_id is distinct from app.current_branch_id() or not app.is_assigned_to_class(k.id))) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ tạo ticket cho lớp mình được phân công.');
    end if;
    if v_student is not null and not exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                                              where ec.class_id = k.id and ec.end_date is null and e.student_id = v_student) then
      perform app.raise_error('HMT_EM_KHONG_TRONG_LOP', 'Học sinh này không đang học trong lớp đã chọn.');
    end if;
  elsif v_student is not null or v_session is not null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn lớp trước khi chọn buổi hoặc học sinh.');
  end if;
  -- Luật C-30-23 (ô Buổi): buổi phải thuộc lớp đã chọn; buổi Huỷ không gắn được.
  if v_session is not null and not exists (select from app.class_session s where s.id = v_session and s.class_id = k.id
                                                                            and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')) then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Buổi đã chọn không thuộc lớp này hoặc đã huỷ.');
  end if;
  -- Luật BA 7.6: nhóm con «Sửa điểm danh», «Sửa nhận xét» gắn buổi + học sinh; kiểm trước khi tạo ticket.
  select c.edit_target into v_target from app.ticket_category c
   where c.code = nullif(p_data ->> 'category_code', '') and c.kind = 'SUBGROUP' and c.ticket_type = 'GV' and c.is_active;
  if v_target is not null then
    if v_class is null then
      perform app.raise_error('HMT_THIEU_THONG_TIN', 'Ticket sửa sau Done cần chọn lớp, buổi và học sinh.');
    end if;
    v_att := app.check_session_edit_target(v_session, v_student, v_class, v_target);
  end if;
  -- Ticket thuộc cơ sở của lớp (Admin tạo cho lớp cơ sở khác); giáo viên vốn cùng cơ sở nên không đổi.
  v_result := app.create_ticket(p_data || jsonb_build_object('ticket_type', 'GV', 'channel_code', 'GIAO_VIEN_BAO')
    || case when k.id is not null then jsonb_build_object('branch_id', k.branch_id) else '{}'::jsonb end);
  if v_session is not null then
    update app.ticket set session_id = v_session where id = (v_result ->> 'id')::uuid;
  end if;
  if v_target is not null then
    insert into app.session_edit_request (ticket_id, session_id, attendance_id, student_id, branch_id, target, reason)
    values ((v_result ->> 'id')::uuid, v_session, v_att, v_student, k.branch_id, v_target, btrim(p_data ->> 'description'));
  end if;
  return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- b) Danh mục cho form: chép migration 729, thêm default_priority, edit_target; bỏ ẩn nhóm con Sửa sau Done (form đã có ô Buổi).
-- ---------------------------------------------------------------------------
create or replace function app.teacher_ticket_options()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid := app.current_branch_id();
begin
  -- Chỉ giáo viên, trợ giảng (R-CS-10, AS-05).
  if not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng dùng được màn này.');
  end if;
  perform app.require_feature('AFTERSALE', v_branch);
  return jsonb_build_object(
    'categories', coalesce((select jsonb_agg(jsonb_build_object(
        'code', c.code, 'name', c.name, 'group_code', g.code, 'group_name', g.name, 'nature_code', c.nature_code,
        'requires_student', c.requires_student, 'requires_class', c.requires_class,
        'default_priority', c.default_priority, 'edit_target', c.edit_target) order by g.sort_order, c.sort_order)
      from app.ticket_category c join app.ticket_category g on g.code = c.parent_code
     where c.kind = 'SUBGROUP' and c.ticket_type = 'GV' and c.is_active and g.is_active), '[]'::jsonb),
    'classes', coalesce((select jsonb_agg(jsonb_build_object(
        'id', k.id, 'code', k.code,
        'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = k.subject_code),
        'students', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.full_name) order by s.full_name)
                                from app.student s
                               where s.id in (select e.student_id from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                                               where ec.class_id = k.id and ec.end_date is null)), '[]'::jsonb)) order by k.code)
      from app.class k where k.status_code = 'DA_DUYET' and k.branch_id = v_branch and (app.has_role_or_admin('{}') or app.is_assigned_to_class(k.id))), '[]'::jsonb));
end;
$$;

-- ---------------------------------------------------------------------------
-- c) app.teacher_ticket_preview(nhóm con) -> {team_code, team_name, branch_name, priority_code, resolve_hours, resolve_due_at}.
-- Ai gọi: giáo viên, trợ giảng (như teacher_ticket_options). Không ghi gì. Hạn tính như create_ticket (AS-07): giờ lịch từ bây giờ,
-- số giờ theo app.ticket_resolve_hours (ghi đè của nhóm con, không thì luật SLA theo loại GV và mức độ mặc định).
-- ---------------------------------------------------------------------------
create or replace function app.teacher_ticket_preview(p_category_code text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c app.ticket_category;
  v_branch uuid := app.current_branch_id();
  v_hours integer;
begin
  if not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng dùng được màn này.');
  end if;
  perform app.require_feature('AFTERSALE', v_branch);
  select * into c from app.ticket_category
   where code = p_category_code and kind = 'SUBGROUP' and ticket_type = 'GV' and is_active;
  if c.code is null then
    perform app.raise_error('HMT_TICKET_NHOM_SAI', 'Nhóm con không dùng được ở yêu cầu giáo viên.');
  end if;
  v_hours := app.ticket_resolve_hours('GV', c.default_priority, c.code);
  return jsonb_build_object(
    'team_code', c.default_team,
    'team_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'TICKET_TEAM' and ci.code = c.default_team),
    'branch_name', (select b.name from app.branch b where b.id = v_branch),
    'priority_code', c.default_priority,
    'resolve_hours', v_hours,
    'resolve_due_at', case when v_hours is not null then now() + make_interval(hours => v_hours) end);
end;
$$;
revoke execute on function app.teacher_ticket_preview(text) from public, anon, authenticated;
grant execute on function app.teacher_ticket_preview(text) to authenticated;
