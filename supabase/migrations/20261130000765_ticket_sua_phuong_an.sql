-- Migration 765 (Code C, 30/11/2026, thẻ C-30-31, Chat cấp số 22:35): phần còn thiếu của ticket CRM theo canvas 9189 (CSN03, CSN04).
-- a) Cột app.ticket.solution_plan: ô «Phương án» của mục Xử lý (CSN03). Khác «Kết quả» (resolution): phụ huynh xác nhận Kết quả ở PH-04,
--    còn Phương án là ghi chú xử lý NỘI BỘ. Không grant select cột cho authenticated (như các ô xử lý khiếu nại ở migration 740):
--    đọc qua app.ticket_solution_plan (security definer) chỉ trả cho nhân viên thấy ticket; người chỉ là giáo viên nhận null (R-GV-13, R-GV-25).
--    app.ticket_rows_redacted thêm cột mới ở cuối, để null như các ô nội bộ khác.
-- b) app.update_ticket(mã ticket, dữ liệu): sửa chung ticket ở CRM (form CSN03, nút Lưu): tiêu đề, mô tả, kênh, học sinh, lớp, ghi danh, phương án.
--    Chỉ sửa khoá có trong dữ liệu. Ai gọi: Ticket · Sửa ở cơ sở của ticket, cờ AFTERSALE bật. Luật AS-02: ticket Đã đóng, Đã huỷ chỉ xem;
--    mọi lần sửa ghi nhật ký SUA_TICKET (nội bộ) kèm tên các ô đã đổi (không chép giá trị). Luật AS-10: nhóm con bắt buộc học sinh, lớp thì không bỏ trống được.
--    Học sinh, lớp, ghi danh phải cùng cơ sở với ticket; ghi danh phải của học sinh đã chọn. Ticket có phụ huynh (người gửi) thì học sinh mới
--    phải là con của phụ huynh đó (cùng hồ sơ, hoặc hồ sơ phụ huynh cùng số điện thoại như app.portal_parent_ids): cổng Phụ huynh lọc ticket
--    theo parent_id và hiện tên học sinh, chọn nhầm em nhà khác là lộ tên (Ra soát #1006). Đổi lớp mà ticket đã gắn buổi thì buổi phải thuộc lớp mới.
--    Loại, nhóm con, mức độ, đội, người phụ trách đổi bằng hàm riêng (change_ticket_type, change_ticket_category, change_ticket_priority, assign_ticket).
-- c) app.change_ticket_type nhận thêm lý do (CSN04_doi_loai, «Lý do *»): ghi vào dòng nhật ký đổi loại. app.reclassify_ticket thêm tham số lý do
--    (mặc định null, các hàm đổi nhóm con, mức độ gọi như cũ). Giao diện bắt buộc lý do; hàm giữ không bắt buộc để lời gọi cũ vẫn chạy.
-- d) app.get_ticket trả thêm: solution_plan, id học sinh, ghi danh (để form sửa điền sẵn), id và mã phụ huynh (nút «Tạo ticket đề nghị» con
--    điền sẵn người gửi; null với người chỉ là giáo viên vì cổng Giáo viên đọc lại get_ticket qua teacher_ticket_detail, R-GV-13) và «related_ticket» (ticket liên kết:
--    với đề nghị sinh từ khiếu nại là khiếu nại gốc, CSN03_de_nghi_con: mã, loại, nhóm con, trạng thái). Đọc ticket liên kết qua
--    app.ticket_rows_redacted nên RLS ticket_read áp như mọi truy vấn: không thấy thì null.
-- e) app.create_ticket: thêm cùng luật học sinh là con của phụ huynh người gửi (Ra soát #1006).
-- Không thêm bảng, không thêm chỉ mục (không cần EXPLAIN).
-- ---------------------------------------------------------------------------

-- a) Cột phương án.
alter table app.ticket add column solution_plan text;
comment on column app.ticket.solution_plan is 'Phương án xử lý (CSN03, nội bộ). Không cấp quyền đọc cột cho authenticated; đọc qua app.ticket_solution_plan.';

-- app.ticket_rows_redacted: chép nguyên bản migration 755, thêm null::text cho solution_plan ở cuối (cột mới nằm cuối kiểu dòng app.ticket).
create or replace function app.ticket_rows_redacted()
returns setof app.ticket
language sql
stable
set search_path = ''
as $$
  select (t.id, t.code, t.ticket_type, t.branch_id, t.title, t.description, t.channel_code, t.category_code, t.priority_code, t.status_code, t.team_code, t.assignee_id, t.parent_id, t.sender_user_id, t.student_id, t.class_id, t.enrollment_id, null::uuid, t.related_ticket_id, null::smallint, t.resolution, t.cancel_reason, t.response_due_at, t.resolve_due_at, t.first_response_at, t.resolved_at, t.closed_at, t.paused_at, t.created_at, t.created_by, t.updated_at, t.updated_by, t.complaint_date, null::text, null::text, null::text, t.escalation_level, t.escalated_at, t.escalated_by, t.is_demo, t.session_id, null::text)::app.ticket from app.ticket t;
$$;

-- Phương án của một ticket: null nếu người gọi không thấy ticket hoặc chỉ là giáo viên (R-GV-13, R-GV-25).
create or replace function app.ticket_solution_plan(p_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select t.solution_plan
    from app.ticket t
   where t.id = p_id and app.ticket_visible(t.branch_id, t.created_by, t.assignee_id) and not app.ticket_viewer_is_teacher_only();
$$;
revoke execute on function app.ticket_solution_plan(uuid) from public, anon;
grant execute on function app.ticket_solution_plan(uuid) to authenticated;

-- b) Sửa chung ticket.
alter table app.ticket_event drop constraint ticket_event_event_type_check;
alter table app.ticket_event add constraint ticket_event_event_type_check
  check (event_type in ('TAO', 'GIAO', 'DOI_TRANG_THAI', 'DOI_NHOM_CON', 'DOI_MUC_DO', 'GHI_CHU', 'SUA_KHIEU_NAI', 'NANG_CAP', 'SUA_TICKET'));

create or replace function app.update_ticket(p_id uuid, p_data jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  v_cat app.ticket_category;
  v_title text;
  v_desc text;
  v_channel text;
  v_student uuid;
  v_class uuid;
  v_enrollment uuid;
  v_plan text;
  v_changed text[] := array[]::text[];
begin
  select * into t from app.ticket where id = p_id for update;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  perform app.require_feature('AFTERSALE', t.branch_id);
  perform app.assert_can('TICKET', 'SUA', t.branch_id);
  -- Luật AS-02: ticket đã đóng hoặc huỷ thì chỉ xem.
  if t.status_code in ('DA_DONG', 'DA_HUY') then
    perform app.raise_error('HMT_TICKET_TRANG_THAI_SAI', 'Ticket đã đóng hoặc đã huỷ, không sửa được.');
  end if;

  v_title := case when p_data ? 'title' then nullif(btrim(coalesce(p_data ->> 'title', '')), '') else t.title end;
  v_desc := case when p_data ? 'description' then nullif(btrim(coalesce(p_data ->> 'description', '')), '') else t.description end;
  v_channel := case when p_data ? 'channel_code' then nullif(p_data ->> 'channel_code', '') else t.channel_code end;
  v_student := case when p_data ? 'student_id' then nullif(p_data ->> 'student_id', '')::uuid else t.student_id end;
  v_class := case when p_data ? 'class_id' then nullif(p_data ->> 'class_id', '')::uuid else t.class_id end;
  v_enrollment := case when p_data ? 'enrollment_id' then nullif(p_data ->> 'enrollment_id', '')::uuid else t.enrollment_id end;
  v_plan := case when p_data ? 'solution_plan' then nullif(btrim(coalesce(p_data ->> 'solution_plan', '')), '') else t.solution_plan end;

  -- Như create_ticket: tiêu đề, mô tả, kênh bắt buộc; kênh phải đang dùng.
  if v_title is null or v_desc is null or v_channel is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Cần có tiêu đề, mô tả và kênh tiếp nhận.');
  end if;
  if v_channel is distinct from t.channel_code then
    perform app.assert_catalog_code_active('TICKET_CHANNEL', v_channel);
  end if;
  -- Luật AS-10, AS-05: nhóm con bắt buộc học sinh, lớp thì không bỏ trống được.
  select * into v_cat from app.ticket_category where code = t.category_code;
  if v_cat.requires_student and v_student is null then
    perform app.raise_error('HMT_TICKET_THIEU_HOC_SINH', 'Nhóm con này bắt buộc chọn học sinh.');
  end if;
  if v_cat.requires_class and v_class is null then
    perform app.raise_error('HMT_TICKET_THIEU_LOP', 'Nhóm con này bắt buộc chọn lớp.');
  end if;
  -- Liên kết phải cùng cơ sở với ticket; ghi danh phải của học sinh đã chọn.
  if v_student is distinct from t.student_id and v_student is not null
     and not exists (select from app.student s where s.id = v_student and s.branch_id = t.branch_id) then
    perform app.raise_error('HMT_TICKET_LIEN_KET_SAI', 'Học sinh không thuộc cơ sở của ticket.');
  end if;
  if v_class is distinct from t.class_id and v_class is not null
     and not exists (select from app.class c where c.id = v_class and c.branch_id = t.branch_id) then
    perform app.raise_error('HMT_TICKET_LIEN_KET_SAI', 'Lớp không thuộc cơ sở của ticket.');
  end if;
  -- Học sinh mới phải là con của phụ huynh người gửi (ticket có phụ huynh).
  if v_student is distinct from t.student_id and v_student is not null and t.parent_id is not null
     and not exists (select from app.student s
                       join app.parent sp on sp.id = s.parent_id
                       join app.parent tp on tp.id = t.parent_id
                      where s.id = v_student and (sp.id = tp.id or sp.phone = tp.phone)) then
    perform app.raise_error('HMT_TICKET_LIEN_KET_SAI', 'Học sinh không phải con của phụ huynh gửi ticket.');
  end if;
  -- Ticket đã gắn buổi: đổi lớp thì buổi phải thuộc lớp mới (không để buổi lớp cũ treo trên ticket).
  if v_class is distinct from t.class_id and t.session_id is not null
     and not exists (select from app.class_session cs where cs.id = t.session_id and cs.class_id = v_class) then
    perform app.raise_error('HMT_TICKET_LIEN_KET_SAI', 'Buổi gắn với ticket không thuộc lớp mới.');
  end if;
  if v_enrollment is not null and (v_enrollment is distinct from t.enrollment_id or v_student is distinct from t.student_id)
     and not exists (select from app.enrollment e where e.id = v_enrollment and e.branch_id = t.branch_id
                                                  and (v_student is null or e.student_id = v_student)) then
    perform app.raise_error('HMT_TICKET_LIEN_KET_SAI', 'Ghi danh không thuộc học sinh hoặc cơ sở của ticket.');
  end if;

  if v_title is distinct from t.title then v_changed := array_append(v_changed, 'tiêu đề'::text); end if;
  if v_desc is distinct from t.description then v_changed := array_append(v_changed, 'mô tả'::text); end if;
  if v_channel is distinct from t.channel_code then v_changed := array_append(v_changed, 'kênh'::text); end if;
  if v_student is distinct from t.student_id then v_changed := array_append(v_changed, 'học sinh'::text); end if;
  if v_class is distinct from t.class_id then v_changed := array_append(v_changed, 'lớp'::text); end if;
  if v_enrollment is distinct from t.enrollment_id then v_changed := array_append(v_changed, 'ghi danh'::text); end if;
  if v_plan is distinct from t.solution_plan then v_changed := array_append(v_changed, 'phương án'::text); end if;
  if cardinality(v_changed) = 0 then
    return;
  end if;

  update app.ticket set
    title = v_title, description = v_desc, channel_code = v_channel,
    student_id = v_student, class_id = v_class, enrollment_id = v_enrollment, solution_plan = v_plan
   where id = p_id;
  -- Luật AS-02: mọi lần sửa có dòng nhật ký (nội bộ, chỉ tên ô, không chép giá trị).
  insert into app.ticket_event (ticket_id, branch_id, event_type, note)
  values (p_id, t.branch_id, 'SUA_TICKET', 'Sửa ' || array_to_string(v_changed, ', ') || '.');
end;
$$;
revoke execute on function app.update_ticket(uuid, jsonb) from public, anon;
grant execute on function app.update_ticket(uuid, jsonb) to authenticated;

-- c) Đổi loại kèm lý do. reclassify_ticket: chép nguyên bản migration 222, thêm p_reason (mặc định null) nối vào ghi chú nhật ký.
drop function app.reclassify_ticket(uuid, text, text, text, text);
create function app.reclassify_ticket(p_id uuid, p_type text, p_category text, p_priority text, p_event text, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  v_cat app.ticket_category;
  v_old_res integer;
  v_old_resp integer;
  v_new_res integer;
  v_new_resp integer;
  v_note text;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  select * into t from app.ticket where id = p_id for update;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  perform app.require_feature('AFTERSALE', t.branch_id);
  perform app.assert_can('TICKET', 'SUA', t.branch_id);
  -- Luật AS-02: ticket đã đóng hoặc huỷ chỉ xem.
  if t.status_code in ('DA_DONG', 'DA_HUY') then
    perform app.raise_error('HMT_TICKET_TRANG_THAI_SAI', 'Ticket đã đóng hoặc đã huỷ, không đổi được.');
  end if;
  -- Luật AS-05: đổi loại chỉ giữa Đề nghị và Khiếu nại, khi đang tiếp nhận (Mới, Đã giao).
  if p_type <> t.ticket_type then
    if t.ticket_type = 'GV' or p_type not in ('DN', 'KN') then
      perform app.raise_error('HMT_TICKET_LOAI_SAI', 'Chỉ đổi qua lại giữa Đề nghị và Khiếu nại; ticket giáo viên không đổi loại.');
    end if;
    if t.status_code not in ('MOI', 'DA_GIAO') then
      perform app.raise_error('HMT_TICKET_TRANG_THAI_SAI', 'Chỉ đổi loại khi ticket đang tiếp nhận (Mới, Đã giao).');
    end if;
  end if;
  select * into v_cat from app.ticket_category where code = p_category and kind = 'SUBGROUP' and is_active;
  if v_cat.id is null or v_cat.ticket_type <> p_type then
    perform app.raise_error('HMT_TICKET_NHOM_SAI', 'Nhóm con không có, đã Ngừng hoặc không thuộc loại ticket này.');
  end if;
  perform app.assert_catalog_code_active('TICKET_PRIORITY', p_priority);
  -- Luật AS-10, AS-05: nhóm con mới vẫn đòi học sinh, lớp đã có trên ticket.
  if v_cat.requires_student and t.student_id is null then
    perform app.raise_error('HMT_TICKET_THIEU_HOC_SINH', 'Nhóm con này bắt buộc chọn học sinh.');
  end if;
  if v_cat.requires_class and t.class_id is null then
    perform app.raise_error('HMT_TICKET_THIEU_LOP', 'Nhóm con này bắt buộc chọn lớp.');
  end if;
  -- Luật AS-07: độ lệch hạn do thời gian chờ thông tin = hạn hiện tại trừ công thức cũ; giữ độ lệch khi tính hạn mới.
  v_old_res := app.ticket_resolve_hours(t.ticket_type, t.priority_code, t.category_code);
  select r.response_hours into v_old_resp from app.ticket_sla_rule r where r.ticket_type = t.ticket_type and r.priority_code = t.priority_code;
  v_new_res := app.ticket_resolve_hours(p_type, p_priority, p_category);
  select r.response_hours into v_new_resp from app.ticket_sla_rule r where r.ticket_type = p_type and r.priority_code = p_priority;
  v_note := case p_event
              when 'DOI_LOAI' then t.ticket_type || ' → ' || p_type
              when 'DOI_NHOM_CON' then t.category_code || ' → ' || p_category
              else t.priority_code || ' → ' || p_priority end;
  update app.ticket set
    ticket_type = p_type, category_code = p_category, priority_code = p_priority,
    resolve_due_at = created_at + make_interval(hours => v_new_res) + (t.resolve_due_at - (t.created_at + make_interval(hours => v_old_res))),
    response_due_at = created_at + make_interval(hours => v_new_resp) + (t.response_due_at - (t.created_at + make_interval(hours => v_old_resp)))
   where id = p_id;
  -- Luật AS-02: mọi lần đổi có dòng nhật ký (loại sự kiện theo việc đổi; đổi loại ghi chung DOI_NHOM_CON kèm ghi chú). Có lý do thì nối vào.
  insert into app.ticket_event (ticket_id, branch_id, event_type, note)
  values (p_id, t.branch_id, case p_event when 'DOI_MUC_DO' then 'DOI_MUC_DO' else 'DOI_NHOM_CON' end,
          case p_event when 'DOI_LOAI' then 'Đổi loại: ' || v_note else v_note end
          || case when v_reason is not null then '. Lý do: ' || v_reason else '' end);
end;
$$;
revoke execute on function app.reclassify_ticket(uuid, text, text, text, text, text) from public, anon, authenticated;

-- change_ticket_type: chép nguyên bản migration 222, thêm p_reason (mặc định null: lời gọi ba tham số cũ vẫn chạy).
drop function app.change_ticket_type(uuid, text, text);
create function app.change_ticket_type(p_id uuid, p_type text, p_category text, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  v_priority text;
begin
  select * into t from app.ticket where id = p_id;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  select coalesce(c.default_priority, t.priority_code) into v_priority from app.ticket_category c where c.code = p_category;
  perform app.reclassify_ticket(p_id, p_type, p_category, coalesce(v_priority, t.priority_code), 'DOI_LOAI', p_reason);
end;
$$;
revoke execute on function app.change_ticket_type(uuid, text, text, text) from public, anon;
grant execute on function app.change_ticket_type(uuid, text, text, text) to authenticated;

-- d) get_ticket: chép nguyên bản migration 740, thêm solution_plan, student_id, enrollment_id, parent_id, parent_code (chỉ nhân viên), related_ticket.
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
      'complaint_date', t.complaint_date, 'customer_wish', pv.customer_wish, 'root_cause', pv.root_cause, 'compensation_note', pv.compensation_note,
      -- Migration 765: form sửa (CSN03) điền sẵn liên kết; phương án chỉ nhân viên (null với người chỉ là giáo viên).
      'student_id', t.student_id, 'enrollment_id', t.enrollment_id,
      'parent_id', case when not app.ticket_viewer_is_teacher_only() then t.parent_id end,
      'parent_code', case when not app.ticket_viewer_is_teacher_only() then (select p.code from app.parent p where p.id = t.parent_id) end,
      'solution_plan', app.ticket_solution_plan(t.id),
      'related_ticket', (select jsonb_build_object('id', r.id, 'code', r.code, 'ticket_type', r.ticket_type, 'status_code', r.status_code,
                                                   'category_name', (select c.name from app.ticket_category c where c.code = r.category_code))
                           from app.ticket_rows_redacted() r where r.id = t.related_ticket_id)),
    'tasks', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'code', k.code, 'task_type', k.task_type, 'status_code', k.status_code, 'created_at', k.created_at) order by k.created_at desc, k.id) from app.ticket_task k where k.ticket_id = t.id), '[]'::jsonb),
    'children', coalesce((select jsonb_agg(app.ticket_row(c) order by c.created_at, c.id) from app.ticket_rows_redacted() c where c.related_ticket_id = t.id), '[]'::jsonb),
    'events', app.ticket_events_for_viewer(t.id));
end;
$$;

-- e) app.create_ticket: chép nguyên bản migration 678, thêm luật học sinh phải là con của phụ huynh người gửi (Ra soát #1006, Chat 23:40).
create or replace function app.create_ticket(p_data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_type text := nullif(p_data ->> 'ticket_type', '');
  v_branch uuid := coalesce(nullif(p_data ->> 'branch_id', '')::uuid, app.current_branch_id());
  v_cat app.ticket_category;
  v_priority text;
  v_channel text := nullif(p_data ->> 'channel_code', '');
  v_title text := nullif(btrim(coalesce(p_data ->> 'title', '')), '');
  v_desc text := nullif(btrim(coalesce(p_data ->> 'description', '')), '');
  v_parent uuid := nullif(p_data ->> 'parent_id', '')::uuid;
  v_student uuid := nullif(p_data ->> 'student_id', '')::uuid;
  v_class uuid := nullif(p_data ->> 'class_id', '')::uuid;
  v_branch_code text;
  v_resp_hours integer;
  v_res_hours integer;
  v_code text;
  v_id uuid;
  v_now timestamptz := now();
begin
  if v_branch is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chưa xác định cơ sở của ticket.');
  end if;
  -- Luật AS-13: công tắc phân hệ Aftersale theo cơ sở (kiểm cả ở giao diện và trong hàm).
  perform app.require_feature('AFTERSALE', v_branch);
  -- Luật AS-09: quyền tạo theo ma trận (giáo viên chỉ tạo).
  perform app.assert_can('TICKET', 'TAO', v_branch);
  if v_type is null or v_type not in ('DN', 'KN', 'GV') then
    perform app.raise_error('HMT_TICKET_LOAI_SAI', 'Loại ticket phải là Đề nghị, Khiếu nại hoặc Ticket giáo viên.');
  end if;
  -- Luật AS-05: chỉ giáo viên có quyền chỉ tạo mới tạo ticket giáo viên; người khác tạo đề nghị, khiếu nại.
  if v_type = 'GV' and not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_TICKET_LOAI_SAI', 'Chỉ giáo viên, trợ giảng tạo được ticket giáo viên.');
  end if;
  if v_type <> 'GV' and exists (select from app.user_role ur where ur.user_id = auth.uid() and ur.is_active and ur.role_code in ('TEACHER', 'TA'))
     and not app.has_permission('TICKET', 'SUA') then
    -- Giáo viên theo R-CS-10 tạo ticket cho lớp mình; luật AS-05 gom về Ticket giáo viên.
    perform app.raise_error('HMT_TICKET_LOAI_SAI', 'Giáo viên tạo ticket loại Ticket giáo viên.');
  end if;
  -- Luật AS-02: các ô tiếp nhận bắt buộc (trừ đính kèm).
  if v_title is null or v_desc is null or v_channel is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Cần có tiêu đề, mô tả và kênh tiếp nhận.');
  end if;
  perform app.assert_catalog_code_active('TICKET_CHANNEL', v_channel);
  select * into v_cat from app.ticket_category where code = nullif(p_data ->> 'category_code', '') and kind = 'SUBGROUP' and is_active;
  if v_cat.id is null or v_cat.ticket_type <> v_type then
    perform app.raise_error('HMT_TICKET_NHOM_SAI', 'Nhóm con không có, đã Ngừng hoặc không thuộc loại ticket này.');
  end if;
  v_priority := coalesce(nullif(p_data ->> 'priority_code', ''), v_cat.default_priority);
  perform app.assert_catalog_code_active('TICKET_PRIORITY', v_priority);
  -- Luật AS-09/AS-05: người gửi theo loại.
  if v_type <> 'GV' and v_parent is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Đề nghị, khiếu nại cần chọn phụ huynh (người gửi).');
  end if;
  -- Ra soát #1006 (migration 765): học sinh phải là con của phụ huynh người gửi (cùng hồ sơ hoặc hồ sơ cùng số điện thoại);
  -- cổng Phụ huynh lọc ticket theo parent_id và hiện tên học sinh.
  if v_student is not null and v_parent is not null
     and not exists (select from app.student s
                       join app.parent sp on sp.id = s.parent_id
                       join app.parent tp on tp.id = v_parent
                      where s.id = v_student and (sp.id = tp.id or sp.phone = tp.phone)) then
    perform app.raise_error('HMT_TICKET_LIEN_KET_SAI', 'Học sinh không phải con của phụ huynh gửi ticket.');
  end if;
  -- Luật AS-10, AS-05: nhóm con bắt buộc học sinh (đề nghị có nghiệp vụ; học kém, nghỉ nhiều) và lớp (học kém, nghỉ nhiều).
  if v_cat.requires_student and v_student is null then
    perform app.raise_error('HMT_TICKET_THIEU_HOC_SINH', 'Nhóm con này bắt buộc chọn học sinh.');
  end if;
  if v_cat.requires_class and v_class is null then
    perform app.raise_error('HMT_TICKET_THIEU_LOP', 'Nhóm con này bắt buộc chọn lớp.');
  end if;
  select code into v_branch_code from app.branch where id = v_branch;
  -- Luật AS-07: hạn phản hồi đầu và hạn xử lý chụp lúc tạo (giờ lịch).
  select r.response_hours into v_resp_hours from app.ticket_sla_rule r where r.ticket_type = v_type and r.priority_code = v_priority;
  v_res_hours := app.ticket_resolve_hours(v_type, v_priority, v_cat.code);
  -- Luật AS-01: mã DN, KN, GV-<CS>-<YYMM>-<STT>.
  v_code := app.issue_document_number(v_type, v_branch_code);
  insert into app.ticket (code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, parent_id, sender_user_id,
                          student_id, class_id, enrollment_id, accused_user_id, related_ticket_id, response_due_at, resolve_due_at)
  values (v_code, v_type, v_branch, v_title, v_desc, v_channel, v_cat.code, v_priority, v_parent, case when v_type = 'GV' then auth.uid() end,
          v_student, v_class, nullif(p_data ->> 'enrollment_id', '')::uuid, nullif(p_data ->> 'accused_user_id', '')::uuid,
          nullif(p_data ->> 'related_ticket_id', '')::uuid, v_now + make_interval(hours => v_resp_hours), v_now + make_interval(hours => v_res_hours))
  returning id into v_id;
  insert into app.ticket_event (ticket_id, branch_id, event_type, to_status) values (v_id, v_branch, 'TAO', 'MOI');
  return jsonb_build_object('id', v_id, 'code', v_code);
end;
$$;
