-- 988 (Soi UX CSKH, Chat cấp số 22:39): bốn chỗ hộp thoại ticket và phiếu cần máy chủ. Không đổi bảng, ma trận quyền. SQL động: không.
-- (1) get_task_form_options (chép bản 663): lớp mới kèm khối, lịch, giáo viên (dòng 26; số chỗ còn đã có).
-- (2) ticket_reclass_due (mới, hàm trong): công thức hạn khi đổi loại, nhóm con, mức độ (AS-07), tách từ reclassify_ticket (chép bản 765, chỉ thay
--     đoạn tính hạn bằng lời gọi hàm này). preview_ticket_reclass_due (mới): hộp Phân loại lại xem trước hạn mới (dòng 39), cùng một công thức.
-- (3) list_complaint_subjects (mới): người bị khiếu nại chọn được là MỌI nhân sự đang hoạt động của cơ sở ticket, kể cả giáo viên, trợ giảng
--     (đúng điều kiện app.assert_staff_in_branch bản 863 mà update_ticket_complaint kiểm khi lưu); giáo viên của lớp học sinh xếp trước (dòng 32).
-- (4) list_ticket_assignees (chép bản 865, mới nhất trên main) thêm role_codes; danh mục TICKET_TEAM thêm extra.roles (vai trò thuộc đội, sửa được ở Danh mục)
--     để hộp Giao ticket lọc người theo đội (dòng 10). Đội chưa khai vai trò thì không lọc.
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- (1) Lớp mới trong hộp Tạo phiếu
-- ---------------------------------------------------------------------------
create or replace function app.get_task_form_options(p_ticket_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  t app.ticket;
begin
  select * into t from app.ticket where id = p_ticket_id;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  perform app.require_feature('AFTERSALE', t.branch_id);
  perform app.assert_can('TICKET', 'SUA', t.branch_id);
  return jsonb_build_object(
    -- Ghi danh của học sinh gắn ticket, cùng cơ sở (đúng điều kiện create_ticket_task kiểm).
    'enrollments', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', e.id, 'code', e.code, 'status_code', e.status_code, 'subject_code', e.subject_code,
               'class_id', ec.class_id, 'class_code', c.code,
               'remaining_hours', coalesce((select sum(l.hours) from app.hour_ledger l where l.enrollment_id = e.id), 0)::numeric(6, 2))
             order by e.code)
        from app.enrollment e
        left join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
        left join app.class c on c.id = ec.class_id
       where e.student_id = t.student_id and e.branch_id = t.branch_id and e.status_code in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')), '[]'::jsonb),
    -- C30: bảo lưu đang chạy của học sinh (để chọn khi Gia hạn bảo lưu, R-GD-09); hàm áp dụng kiểm lại bản này đang chạy và đúng ghi danh.
    'holds', coalesce((select jsonb_agg(jsonb_build_object('id', h.id, 'enrollment_id', h.enrollment_id, 'start_date', h.start_date, 'end_date', h.end_date) order by h.end_date)
                         from app.enrollment_hold h join app.enrollment e on e.id = h.enrollment_id
                        where e.student_id = t.student_id and h.branch_id = t.branch_id and h.status_code = 'DANG_BAO_LUU'), '[]'::jsonb),
    -- C60: lý do dừng học (danh mục STOP_REASON) cho phiếu Dừng học.
    'stop_reasons', coalesce((select jsonb_agg(jsonb_build_object('code', i.code, 'name', i.name) order by i.sort_order, i.name)
                                from app.catalog_item i where i.catalog_code = 'STOP_REASON' and i.is_active), '[]'::jsonb),
    -- C60 CS-11: buổi sắp tới của các lớp học sinh đang học (để chọn buổi cần dời).
    'sessions', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'class_code', x.class_code, 'session_no', x.session_no, 'date', x.session_date,
                                          'start', x.start_time, 'end', x.end_time) order by x.session_date, x.start_time)
        from (select distinct s.id, c.code as class_code, s.session_no, s.session_date, s.start_time, s.end_time
                from app.enrollment e
                join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                join app.class c on c.id = ec.class_id
                join app.class_session s on s.class_id = c.id and s.status_code in ('NHAP', 'DA_CHOT')
                                        and s.session_date >= (now() at time zone 'Asia/Ho_Chi_Minh')::date
               where e.student_id = t.student_id and e.branch_id = t.branch_id and c.branch_id = t.branch_id) x), '[]'::jsonb),
    'hold_reasons', coalesce((select jsonb_agg(jsonb_build_object('code', i.code, 'name', i.name) order by i.sort_order, i.name)
                                from app.catalog_item i where i.catalog_code = 'HOLD_REASON' and i.is_active), '[]'::jsonb),
    'transfer_reasons', coalesce((select jsonb_agg(jsonb_build_object('code', i.code, 'name', i.name) order by i.sort_order, i.name)
                                from app.catalog_item i where i.catalog_code = 'TRANSFER_REASON' and i.is_active), '[]'::jsonb),
    -- Lớp mới: lớp đã duyệt cùng cơ sở, còn chỗ; giao diện lọc theo môn của ghi danh. Hàm áp dụng kiểm lại trùng lớp, hết chỗ, trùng giờ.
    'classes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', c.id, 'code', c.code, 'subject_code', c.subject_code, 'seats_left', app.class_seats_left(c.id),
               -- 988 (Soi UX CSKH dòng 26): lịch và giáo viên của lớp, để chọn lớp mới không phải mở màn Lớp (cùng cách viết với danh sách lớp, mig 865).
               'grade_code', c.grade_code,
               'schedule_text', (select string_agg(format('%s %s–%s', app.weekday_label(s.weekday::integer), to_char(s.start_time, 'HH24:MI'), to_char(s.end_time, 'HH24:MI')),
                                                   '; ' order by s.weekday, s.start_time)
                                   from app.class_slot s where s.class_id = c.id and s.is_active),
               'teacher_names', (select string_agg(distinct app.staff_display_name(sl.teacher_id), ', ') from app.class_slot sl
                                  where sl.class_id = c.id and sl.is_active and sl.teacher_id is not null),
               'upcoming', coalesce((select jsonb_agg(jsonb_build_object('date', u.session_date, 'session_no', u.session_no) order by u.session_date)
                                       from (select x.session_date, x.session_no from app.class_session x
                                              where x.class_id = c.id and x.status_code in ('NHAP', 'DA_CHOT')
                                                and x.session_date >= (now() at time zone 'Asia/Ho_Chi_Minh')::date
                                              order by x.session_date limit 8) u), '[]'::jsonb)) -- allow-number: số buổi sắp tới gợi ý trong hộp chọn ngày vào lớp
             order by c.code)
        from app.class c
       where c.branch_id = t.branch_id and c.status_code = 'DA_DUYET' and coalesce(app.class_seats_left(c.id), 1) > 0), '[]'::jsonb)
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- (2) Hạn mới khi phân loại lại
-- ---------------------------------------------------------------------------
-- app.ticket_reclass_due(ticket, loại, mức độ, nhóm con): hạn xử lý, hạn phản hồi mới. Ai gọi: reclassify_ticket, preview_ticket_reclass_due (hàm trong).
-- Luật AS-07: độ lệch hạn do thời gian chờ thông tin = hạn hiện tại trừ công thức cũ; giữ độ lệch khi tính hạn mới.
create or replace function app.ticket_reclass_due(t app.ticket, p_type text, p_priority text, p_category text,
                                                  out resolve_due_at timestamptz, out response_due_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_old_res integer;
  v_old_resp integer;
  v_new_res integer;
  v_new_resp integer;
begin
  v_old_res := app.ticket_resolve_hours(t.ticket_type, t.priority_code, t.category_code);
  select r.response_hours into v_old_resp from app.ticket_sla_rule r where r.ticket_type = t.ticket_type and r.priority_code = t.priority_code;
  v_new_res := app.ticket_resolve_hours(p_type, p_priority, p_category);
  select r.response_hours into v_new_resp from app.ticket_sla_rule r where r.ticket_type = p_type and r.priority_code = p_priority;
  resolve_due_at := t.created_at + make_interval(hours => v_new_res) + (t.resolve_due_at - (t.created_at + make_interval(hours => v_old_res)));
  response_due_at := t.created_at + make_interval(hours => v_new_resp) + (t.response_due_at - (t.created_at + make_interval(hours => v_old_resp)));
end;
$$;
revoke execute on function app.ticket_reclass_due(app.ticket, text, text, text) from public, anon, authenticated;

create or replace function app.reclassify_ticket(p_id uuid, p_type text, p_category text, p_priority text, p_event text, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  v_cat app.ticket_category;
  v_res_due timestamptz;
  v_resp_due timestamptz;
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
  -- 988: công thức hạn tách ra app.ticket_reclass_due để hộp Phân loại lại xem trước đúng con số sẽ lưu.
  select d.resolve_due_at, d.response_due_at into v_res_due, v_resp_due from app.ticket_reclass_due(t, p_type, p_priority, p_category) d;
  v_note := case p_event
              when 'DOI_LOAI' then t.ticket_type || ' → ' || p_type
              when 'DOI_NHOM_CON' then t.category_code || ' → ' || p_category
              else t.priority_code || ' → ' || p_priority end;
  update app.ticket set
    ticket_type = p_type, category_code = p_category, priority_code = p_priority,
    resolve_due_at = v_res_due,
    response_due_at = v_resp_due
   where id = p_id;
  -- Luật AS-02: mọi lần đổi có dòng nhật ký (loại sự kiện theo việc đổi; đổi loại ghi chung DOI_NHOM_CON kèm ghi chú). Có lý do thì nối vào.
  insert into app.ticket_event (ticket_id, branch_id, event_type, note)
  values (p_id, t.branch_id, case p_event when 'DOI_MUC_DO' then 'DOI_MUC_DO' else 'DOI_NHOM_CON' end,
          case p_event when 'DOI_LOAI' then 'Đổi loại: ' || v_note else v_note end
          || case when v_reason is not null then '. Lý do: ' || v_reason else '' end);
end;
$$;


-- app.preview_ticket_reclass_due(ticket, loại, nhóm con, mức độ): hạn mới nếu lưu (không ghi gì). Ai gọi: người sửa được ticket (TICKET · Sửa của cơ sở ticket).
-- Kết quả: {resolve_due_at, response_due_at}; nhóm con không thuộc loại, đã Ngừng, hoặc mức độ không có thì null (hộp không hiện dòng xem trước).
create or replace function app.preview_ticket_reclass_due(p_id uuid, p_type text, p_category text, p_priority text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  t app.ticket;
  d record;
begin
  select * into t from app.ticket where id = p_id;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  perform app.require_feature('AFTERSALE', t.branch_id);
  perform app.assert_can('TICKET', 'SUA', t.branch_id);
  -- Chưa đủ lựa chọn hợp lệ thì không đoán hạn.
  if not exists (select from app.ticket_category c where c.code = p_category and c.kind = 'SUBGROUP' and c.is_active and c.ticket_type = p_type)
     or not exists (select from app.catalog_item i where i.catalog_code = 'TICKET_PRIORITY' and i.code = p_priority and i.is_active) then
    return null;
  end if;
  select * into d from app.ticket_reclass_due(t, p_type, p_priority, p_category);
  return jsonb_build_object('resolve_due_at', d.resolve_due_at, 'response_due_at', d.response_due_at);
end;
$$;
revoke execute on function app.preview_ticket_reclass_due(uuid, text, text, text) from public, anon;
grant execute on function app.preview_ticket_reclass_due(uuid, text, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- (3) Người bị khiếu nại
-- ---------------------------------------------------------------------------
-- app.list_complaint_subjects(ticket): nhân sự đang hoạt động của cơ sở ticket (cùng điều kiện assert_staff_in_branch), kèm vai trò;
-- giáo viên, trợ giảng đang dạy lớp của học sinh gắn ticket xếp trước (teaches_student). Ai gọi: TICKET · Sửa của cơ sở ticket.
create or replace function app.list_complaint_subjects(p_ticket_id uuid)
returns table (id uuid, display_name text, role_names text[], teaches_student boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  t app.ticket;
begin
  select * into t from app.ticket where app.ticket.id = p_ticket_id;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ticket.');
  end if;
  perform app.assert_can('TICKET', 'SUA', t.branch_id);
  return query
    select u.id, u.display_name,
           array(select r.name from app.user_role ur join app.role r on r.code = ur.role_code
                  where ur.user_id = u.id and ur.is_active order by r.sort_order),
           exists (select from app.class_slot sl
                     join app.enrollment_class ec on ec.class_id = sl.class_id and ec.end_date is null
                     join app.enrollment e on e.id = ec.enrollment_id
                    where sl.teacher_id = u.id and sl.is_active and t.student_id is not null and e.student_id = t.student_id) as teaches
      from app.user_account u
     -- Cùng điều kiện app.assert_staff_in_branch bản 863 (thành viên cơ sở theo app.user_in_branch).
     where app.user_in_branch(u.id, t.branch_id) and not u.is_locked and u.student_code is null and u.parent_code is null
       and exists (select from app.user_role ur where ur.user_id = u.id and ur.is_active and ur.role_code not in ('PARENT', 'STUDENT'))
     order by teaches desc, u.display_name, u.id
     limit app.get_setting_int('list_page_size_max');
end;
$$;
revoke execute on function app.list_complaint_subjects(uuid) from public, anon;
grant execute on function app.list_complaint_subjects(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- (4) Người phụ trách theo đội
-- ---------------------------------------------------------------------------
drop function app.list_ticket_assignees(uuid);
create or replace function app.list_ticket_assignees(p_branch_id uuid default null)
returns table (id uuid, display_name text, role_names text[], role_codes text[])
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid := coalesce(p_branch_id, app.current_branch_id());
begin
  perform app.assert_can('TICKET', 'SUA', v_branch);
  return query
    select u.id, u.display_name,
           array(select r.name from app.user_role ur join app.role r on r.code = ur.role_code
                  where ur.user_id = u.id and ur.is_active and 'crm' = any (r.portals) order by r.sort_order),
           -- 988 (Soi UX CSKH dòng 10): mã vai trò để hộp Giao ticket lọc người theo đội (TICKET_TEAM.extra.roles).
           array(select ur.role_code from app.user_role ur join app.role r on r.code = ur.role_code
                  where ur.user_id = u.id and ur.is_active and 'crm' = any (r.portals) order by r.sort_order)
      from app.user_account u
     -- Bản 865 (Thành viên cơ sở): người thuộc cơ sở theo app.user_in_branch, không phải tài khoản phụ huynh.
     where app.user_in_branch(u.id, v_branch) and not u.is_locked and u.student_code is null and u.parent_code is null
       and exists (select from app.user_role ur join app.role r on r.code = ur.role_code
                    where ur.user_id = u.id and ur.is_active and 'crm' = any (r.portals))
     order by u.display_name, u.id
     limit app.get_setting_int('list_page_size_max');
end;
$$;

revoke execute on function app.list_ticket_assignees(uuid) from public, anon, authenticated;
grant execute on function app.list_ticket_assignees(uuid) to authenticated;

-- Vai trò thuộc mỗi đội (đề xuất, sửa được ở Danh mục; chờ Chat chốt «Đào tạo»): CSKH, Đào tạo → CSKH (vận hành lớp); Kế toán → Kế toán; Quản lý cơ sở → Trưởng cơ sở.
update app.catalog_item set extra = coalesce(catalog_item.extra, '{}'::jsonb) || jsonb_build_object('roles', v.roles)
  from (values ('CSKH', '["CSKH"]'::jsonb), ('DAO_TAO', '["CSKH"]'::jsonb), ('KE_TOAN', '["ACCOUNTANT"]'::jsonb), ('QL_CO_SO', '["BRANCH_MANAGER"]'::jsonb)) v (code, roles)
 where catalog_item.catalog_code = 'TICKET_TEAM' and catalog_item.code = v.code;
