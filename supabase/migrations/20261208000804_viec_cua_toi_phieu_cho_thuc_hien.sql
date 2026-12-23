-- Migration 804 (KHO #25, RS-1205-04): «Việc của tôi» và Trang chủ thêm tín hiệu «phiếu nghiệp vụ đã duyệt, chờ Thực hiện» (TASK_EXECUTE).
-- Vì sao: phiếu Đã duyệt chỉ báo qua chuông (801), đọc xong là mất dấu, phiếu nằm «Đã duyệt» mãi.
-- Không đổi bảng, không đổi quyền: ai thấy = ai được bấm Thực hiện (Ticket · Thực hiện phiếu, migration 626).
-- Chat chốt 08/12: người tạo không có quyền Thực hiện thì chuông không ghi «chờ bạn» mà ghi đã chuyển tới vai trò có quyền; việc về tay những người có quyền.

-- Chỉ mục (lý do): lọc phiếu Đã duyệt theo cơ sở và người tạo; chỉ giữ dòng đang chờ thực hiện nên rất nhỏ.
create index ticket_task_approved_idx on app.ticket_task (branch_id, created_by) where status_code = 'DA_DUYET';

-- app.user_can_execute_ticket_task: một người (không nhất thiết là người đang gọi) có được Thực hiện phiếu ở cơ sở này không.
-- Hàm trong. Đọc đúng ma trận quyền (R-CS-02): vai trò đang dùng, tài khoản không khoá, phạm vi Toàn hệ thống hoặc đúng cơ sở của mình.
create function app.user_can_execute_ticket_task(p_user uuid, p_branch uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select from app.user_account ua
      join app.user_role ur on ur.user_id = ua.id and ur.is_active
      join app.permission p on p.role_code = ur.role_code and p.is_active and p.module_code = 'TICKET' and p.action_code = 'THUC_HIEN'
     where ua.id = p_user and not ua.is_locked
       and (p.scope_code = 'TOAN_HE_THONG' or (p.scope_code = 'CO_SO' and ua.branch_id = p_branch)));
$$;
revoke execute on function app.user_can_execute_ticket_task(uuid, uuid) from public, anon, authenticated;

-- app.tg_ticket_task_notify_approved: như migration 801, chỉ đổi câu báo khi người tạo không được Thực hiện.
-- Tên vai trò lấy từ ma trận quyền (các vai có quyền trong phạm vi cơ sở), không viết cứng.
create or replace function app.tg_ticket_task_notify_approved()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_next text;
begin
  if new.status_code = 'DA_DUYET' and old.status_code is distinct from 'DA_DUYET' then
    if app.user_can_execute_ticket_task(new.created_by, new.branch_id) then
      v_next := 'chờ bạn Thực hiện';
    else
      select 'đã chuyển tới ' || string_agg(r.name, ', ' order by r.name) || ' để Thực hiện' into v_next
        from app.permission p join app.role r on r.code = p.role_code
       where p.is_active and p.module_code = 'TICKET' and p.action_code = 'THUC_HIEN' and p.scope_code = 'CO_SO';
    end if;
    -- Báo người tạo phiếu (nếu còn tài khoản).
    insert into app.notification (user_id, kind, title, entity_id, actor_id)
    select ua.id, 'PHIEU_DA_DUYET', 'Phiếu ' || new.code || ' đã được duyệt, ' || coalesce(v_next, 'chờ Thực hiện'), new.id, auth.uid()
      from app.user_account ua
     where ua.id = new.created_by and not ua.is_locked;
  elsif old.status_code = 'DA_DUYET' and new.status_code is distinct from 'DA_DUYET' then
    -- Phiếu đã Thực hiện hoặc Huỷ: tự hết nhắc.
    update app.notification set read_at = now()
     where kind = 'PHIEU_DA_DUYET' and entity_id = new.id and read_at is null;
  end if;
  return new;
end;
$$;

-- app.work_tasks_to_execute: phiếu nghiệp vụ Đã duyệt chưa Thực hiện. Hàm trong, chỉ app.list_my_work gọi.
-- Quyền: Ticket · Thực hiện phiếu (R-CS-02, R-V2-24), phạm vi Toàn hệ thống hoặc Cơ sở. «Của tôi» = phiếu mình tạo, hoặc phiếu mà người tạo không được
-- Thực hiện (ví dụ Tư vấn): khi đó mọi người có quyền ở cơ sở đều thấy. Người không có quyền thì không thấy gì.
-- Nhóm Hôm nay (như việc chờ duyệt); mốc thời gian là lúc duyệt. Thực hiện hoặc Huỷ thì dòng tự mất.
create function app.work_tasks_to_execute(p_mine boolean, p_branch uuid)
returns setof app.work_item
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('TICKET', 'THUC_HIEN');
  v_my uuid := app.current_branch_id();
  v_me uuid := auth.uid();
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    return;
  end if;
  return query
  select 'TASK_EXECUTE', 'TICKET_TASK', k.id, t.parent_id, null::text, 'TODAY',
         'Phiếu ' || k.code || coalesce(' · ' || s.full_name, ''), 'Đã duyệt, chờ thực hiện', k.approved_at,
         'OPEN_TASK', k.created_by, k.branch_id
    from app.ticket_task k
    join app.ticket t on t.id = k.ticket_id
    left join app.student s on s.id = t.student_id
   where k.status_code = 'DA_DUYET'
     and (v_scope = 'TOAN_HE_THONG' or k.branch_id = v_my)
     and (p_branch is null or k.branch_id = p_branch)
     and (not p_mine or k.created_by = v_me or not app.user_can_execute_ticket_task(k.created_by, k.branch_id));
end;
$$;
revoke execute on function app.work_tasks_to_execute(boolean, uuid) from public, anon, authenticated;

-- app.list_my_work: chép nguyên bản 703 (ai gọi, đầu vào, kết quả, «Để sau»), chỉ thêm nguồn phiếu chờ Thực hiện.
create or replace function app.list_my_work(p_filters jsonb default '{}'::jsonb, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, true);
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_my uuid := app.current_branch_id();
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_window integer := app.get_setting_int('work_now_window_hours', v_my);
  v_until timestamptz := (((now() at time zone 'Asia/Ho_Chi_Minh')::date + app.get_setting_int('work_soon_days', v_my)::integer + 1)::timestamp
                          at time zone 'Asia/Ho_Chi_Minh');
  v_result jsonb;
begin
  if auth.uid() is null or not app.current_user_ready() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem việc của tôi.');
  end if;
  with i as materialized (
    select w.*, z.snoozed_until, coalesce('P:' || w.parent_id, 'T:' || w.phone, w.signal || ':' || w.entity_id) as group_key,
           case w.urgency when 'NOW' then 1 when 'TODAY' then 2 else 3 end as rank -- allow-number: thứ tự ba nhóm gấp
      from (
        select * from app.work_appointments(v_mine, v_branch, v_until, v_window)
        union all select * from app.work_tests(v_mine, v_branch, v_until, v_window)
        union all select * from app.work_approvals(v_branch)
        union all select * from app.work_sessions(v_mine, v_branch, v_window)
        union all select * from app.work_absent_today(v_mine, v_branch)
        union all select * from app.work_renewals(v_mine, v_branch)
        union all select * from app.work_tickets_overdue(v_mine, v_branch)
        union all select * from app.work_debts_overdue(v_mine, v_branch)
        union all select * from app.work_tasks_to_execute(v_mine, v_branch)
      ) w
      left join lateral (
        select max(sn.snooze_until) as snoozed_until, bool_or(sn.user_id = auth.uid()) as by_me
          from app.work_snooze sn
         where sn.signal = w.signal and sn.entity_id = w.entity_id and sn.snooze_until > now()
      ) z on true
     -- Lọc theo người chỉ ở chế độ cả đội; việc chờ duyệt là của người gọi nên không theo bộ lọc này.
     where (v_mine or v_owner is null or (w.owner_id = v_owner and w.signal <> 'APPROVAL'))
       -- «Để sau»: chỉ ẩn với chính người đã hoãn, ở chế độ của tôi.
       and not (v_mine and coalesce(z.by_me, false))
  ), cards as (
    select i.group_key, min(i.rank) as rank, min(i.due_at) as due_at,
           (array_agg(i.parent_id) filter (where i.parent_id is not null))[1] as parent_id, max(i.phone) as phone
      from i group by i.group_key
  ), page as (
    select * from cards order by rank, due_at nulls last, group_key limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'counts', (select jsonb_build_object('now', count(*) filter (where rank = 1), 'today', count(*) filter (where rank = 2), -- allow-number: thứ tự ba nhóm gấp
                                                'soon', count(*) filter (where rank = 3)) from i), -- allow-number: thứ tự ba nhóm gấp
           'total_cards', (select count(*) from cards),
           'cards', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'group_key', p.group_key, 'parent_id', p.parent_id, 'parent_name', par.full_name, 'phone', coalesce(par.phone, p.phone),
                      'urgency', case p.rank when 1 then 'NOW' when 2 then 'TODAY' else 'SOON' end, -- allow-number: thứ tự ba nhóm gấp
                      'items', (select jsonb_agg(jsonb_build_object(
                                         'signal', x.signal, 'entity_type', x.entity_type, 'entity_id', x.entity_id, 'urgency', x.urgency,
                                         'title', x.title, 'why', x.why, 'due_at', x.due_at, 'action', x.action, 'snoozed_until', x.snoozed_until,
                                         'owner_name', app.staff_display_name(x.owner_id), 'branch_code', b.code)
                                         order by x.rank, x.due_at nulls last, x.signal, x.entity_id)
                                  from i x left join app.branch b on b.id = x.branch_id where x.group_key = p.group_key))
                      order by p.rank, p.due_at nulls last, p.group_key)
               from page p left join app.parent par on par.id = p.parent_id), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$$;
