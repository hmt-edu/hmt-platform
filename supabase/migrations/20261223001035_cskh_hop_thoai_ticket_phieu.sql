-- Migration 1035 (Code D, 23/12/2026; Chat 12:09 cấp số, thay mig 988 của PR #1696 chưa gộp): bốn chỗ hộp thoại ticket và phiếu (Soi UX CSKH)
-- cần máy chủ. Không đổi bảng, ma trận quyền.
-- (1) app.get_task_form_options: lớp mới kèm khối, lịch, giáo viên (dòng 26; số chỗ còn đã có). Vá thân đang chạy.
-- (2) app.ticket_reclass_due (mới, hàm trong): công thức hạn khi đổi loại, nhóm con, mức độ (AS-07), tách từ app.reclassify_ticket (vá thân
--     đang chạy: chỉ thay đoạn tính hạn bằng lời gọi hàm này). app.preview_ticket_reclass_due (mới): hộp Phân loại lại xem trước hạn mới
--     (dòng 39), cùng một công thức.
-- (3) app.list_complaint_subjects (mới): người bị khiếu nại chọn được là MỌI nhân sự đang hoạt động của cơ sở ticket, kể cả giáo viên, trợ giảng
--     (đúng điều kiện app.assert_staff_in_branch mà update_ticket_complaint kiểm khi lưu); giáo viên của lớp học sinh xếp trước (dòng 32).
-- (4) app.list_ticket_assignees: thêm cột role_codes (vá thân đang chạy; kiểu trả về đổi nên xoá rồi tạo lại, cấp lại quyền); danh mục
--     TICKET_TEAM thêm extra.roles (vai trò thuộc đội, sửa được ở Danh mục) để hộp Giao ticket lọc người theo đội (dòng 10). Đội chưa khai vai
--     trò thì không lọc.
-- SQL động: chỉ trong pg_temp.patch_fn (vá thân đang chạy). Chỉ mục: không thêm (đọc theo ticket, cơ sở đã có chỉ mục).
select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text[], boolean);
-- Vá thân hàm đang chạy: mỗi cặp (chữ cũ, chữ mới) phải khớp đúng 1 lần, không thì dừng. p_drop: kiểu trả về đổi nên phải xoá hàm trước.
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[], p_drop boolean default false) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1035: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  if p_drop then
    execute format('drop function %s', p_fn);
  end if;
  execute v_def;
end;
$f$;

-- ---------------------------------------------------------------------------
-- (1) Lớp mới trong hộp Tạo phiếu
-- ---------------------------------------------------------------------------
select pg_temp.patch_fn('app.get_task_form_options(uuid)'::regprocedure, array[
$o$               'id', c.id, 'code', c.code, 'subject_code', c.subject_code, 'seats_left', app.class_seats_left(c.id),
$o$,
$n$               'id', c.id, 'code', c.code, 'subject_code', c.subject_code, 'seats_left', app.class_seats_left(c.id),
               -- 1035 (Soi UX CSKH dòng 26): lịch và giáo viên của lớp, để chọn lớp mới không phải mở màn Lớp (cùng cách viết với danh sách lớp, mig 865).
               'grade_code', c.grade_code,
               'schedule_text', (select string_agg(format('%s %s–%s', app.weekday_label(s.weekday::integer), to_char(s.start_time, 'HH24:MI'), to_char(s.end_time, 'HH24:MI')),
                                                   '; ' order by s.weekday, s.start_time)
                                   from app.class_slot s where s.class_id = c.id and s.is_active),
               'teacher_names', (select string_agg(distinct app.staff_display_name(sl.teacher_id), ', ') from app.class_slot sl
                                  where sl.class_id = c.id and sl.is_active and sl.teacher_id is not null),
$n$]);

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

select pg_temp.patch_fn('app.reclassify_ticket(uuid, text, text, text, text, text)'::regprocedure, array[
$o$  v_note text;
$o$,
$n$  v_note text;
  v_res_due timestamptz;
  v_resp_due timestamptz;
$n$,
$o$  v_old_res := app.ticket_resolve_hours(t.ticket_type, t.priority_code, t.category_code);
  select r.response_hours into v_old_resp from app.ticket_sla_rule r where r.ticket_type = t.ticket_type and r.priority_code = t.priority_code;
  v_new_res := app.ticket_resolve_hours(p_type, p_priority, p_category);
  select r.response_hours into v_new_resp from app.ticket_sla_rule r where r.ticket_type = p_type and r.priority_code = p_priority;
$o$,
$n$  -- 1035: công thức hạn tách ra app.ticket_reclass_due để hộp Phân loại lại xem trước đúng con số sẽ lưu.
  select d.resolve_due_at, d.response_due_at into v_res_due, v_resp_due from app.ticket_reclass_due(t, p_type, p_priority, p_category) d;
$n$,
$o$    resolve_due_at = created_at + make_interval(hours => v_new_res) + (t.resolve_due_at - (t.created_at + make_interval(hours => v_old_res))),
    response_due_at = created_at + make_interval(hours => v_new_resp) + (t.response_due_at - (t.created_at + make_interval(hours => v_old_resp)))
$o$,
$n$    resolve_due_at = v_res_due,
    response_due_at = v_resp_due
$n$]);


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
select pg_temp.patch_fn('app.list_ticket_assignees(uuid)'::regprocedure, array[
$o$role_names text[])$o$,
$n$role_names text[], role_codes text[])$n$,
$o$                  where ur.user_id = u.id and ur.is_active and 'crm' = any (r.portals) order by r.sort_order)
      from app.user_account u$o$,
$n$                  where ur.user_id = u.id and ur.is_active and 'crm' = any (r.portals) order by r.sort_order),
           -- 1035 (Soi UX CSKH dòng 10): mã vai trò để hộp Giao ticket lọc người theo đội (TICKET_TEAM.extra.roles).
           array(select ur.role_code from app.user_role ur join app.role r on r.code = ur.role_code
                  where ur.user_id = u.id and ur.is_active and 'crm' = any (r.portals) order by r.sort_order)
      from app.user_account u$n$], true);
revoke execute on function app.list_ticket_assignees(uuid) from public, anon, authenticated;
grant execute on function app.list_ticket_assignees(uuid) to authenticated;

-- Vai trò thuộc mỗi đội (đề xuất, sửa được ở Danh mục; chờ Chat chốt «Đào tạo»): CSKH, Đào tạo → CSKH (vận hành lớp); Kế toán → Kế toán; Quản lý cơ sở → Trưởng cơ sở.
update app.catalog_item set extra = coalesce(catalog_item.extra, '{}'::jsonb) || jsonb_build_object('roles', v.roles)
  from (values ('CSKH', '["CSKH"]'::jsonb), ('DAO_TAO', '["CSKH"]'::jsonb), ('KE_TOAN', '["ACCOUNTANT"]'::jsonb), ('QL_CO_SO', '["BRANCH_MANAGER"]'::jsonb)) v (code, roles)
 where catalog_item.catalog_code = 'TICKET_TEAM' and catalog_item.code = v.code;

drop function pg_temp.patch_fn(regprocedure, text[], boolean);
