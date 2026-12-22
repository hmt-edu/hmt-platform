-- 972 (Q-135, Chat 19:28 và 18:10, Code D 22/12/2026): Việc của tôi báo CSKH về bảo lưu.
--   (1) «Sắp hết bảo lưu»: bảo lưu Đang bảo lưu (không phải bản nạp cũ) có ngày học lại trong vòng hold_return_notice_days ngày
--       (tham số mới, mặc định 3, ghi đè theo cơ sở). CSKH gọi phụ huynh xác nhận em đi học lại; lịch đêm (968) tự kết thúc đúng ngày.
--   (2) «Bảo lưu tới hạn, cần xác nhận»: bản NẠP từ dữ liệu cũ (is_legacy_import, 968) đã qua ngày hết hạn. Lịch đêm không tự kết thúc
--       bản này (nhiều em thực tế vẫn nghỉ); CSKH hỏi rồi bấm Tiếp tục học, Gia hạn hoặc Dừng học trên ghi danh.
--   Người nhận: CSKH của lớp đang học (class.cskh_id), như việc «Vắng hôm nay». Quyền: Ghi danh · Xem, phạm vi cơ sở như các việc khác.
--   Một tín hiệu mới HOLD_DUE (thực thể ENROLLMENT), mở trang ghi danh. list_my_work (bản 865) chép lại, chỉ thêm một dòng union.
-- Chỉ mục: dùng enrollment_hold_due_idx (end_date, chỉ Đang bảo lưu) có từ mig 215, không thêm.
select set_config('hmt.migration', 'on', false);

insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('hold_return_notice_days', 'Bảo lưu: báo CSKH trước ngày học lại', 'INT', 'ngày', 0, 30, '3', true, 'VAN_HANH_LOP', null,
   'Việc của tôi báo CSKH «Sắp hết bảo lưu» khi còn chừng này ngày tới ngày học lại (Q-135). 0: chỉ báo đúng ngày.')
on conflict (key) do nothing;

select set_config('hmt.migration', '', false);

-- app.work_holds_due: hai việc bảo lưu cho CSKH. Hàm trong (list_my_work gọi), quyền Ghi danh · Xem.
create or replace function app.work_holds_due(p_mine boolean, p_branch uuid)
returns setof app.work_item
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('ENROLLMENT', 'XEM');
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_me uuid := auth.uid();
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    return;
  end if;
  return query
  with th as materialized (
    select br.id, app.get_setting_int('hold_return_notice_days', br.id)::integer as days from app.branch br
  ), h as (
    select h.id as hold_id, h.end_date, h.is_legacy_import, e.id as enrollment_id, e.code as enrollment_code, e.branch_id,
           st.parent_id, st.full_name,
           (select c.cskh_id from app.enrollment_class ec join app.class c on c.id = ec.class_id
             where ec.enrollment_id = e.id and ec.end_date is null order by ec.start_date desc limit 1) as cskh_id
      from app.enrollment_hold h
      join app.enrollment e on e.id = h.enrollment_id
      join app.student st on st.id = e.student_id
      join th on th.id = e.branch_id
     where h.status_code = 'DANG_BAO_LUU' and h.end_date is not null
       -- Luật (1): bản thường, còn ≤ N ngày tới ngày học lại (ngày học lại chưa qua: lịch đêm kết thúc đúng ngày).
       and ((not h.is_legacy_import and h.end_date >= v_today and h.end_date <= v_today + th.days)
       -- Luật (2): bản nạp cũ đã tới hoặc qua ngày hết hạn.
         or (h.is_legacy_import and h.end_date <= v_today))
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and e.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and e.branch_id = any (v_my_branches)))
       and (p_branch is null or e.branch_id = p_branch)
  )
  select 'HOLD_DUE', 'ENROLLMENT', h.enrollment_id, h.parent_id, null::text,
         case when h.is_legacy_import or h.end_date <= v_today + 1 then 'NOW' else 'SOON' end, -- allow-number: học lại hôm nay hoặc mai thì gấp
         case when h.is_legacy_import then 'Bảo lưu tới hạn, cần xác nhận · ' else 'Sắp hết bảo lưu · ' end || h.full_name || ' · ' || h.enrollment_code,
         case when h.is_legacy_import then 'Bản nạp từ dữ liệu cũ hết hạn ' || to_char(h.end_date, 'DD/MM/YYYY') || ': hỏi phụ huynh rồi Tiếp tục học, Gia hạn hoặc Dừng học'
              else 'Học lại ngày ' || to_char(h.end_date, 'DD/MM/YYYY') || ': gọi phụ huynh xác nhận' end,
         (h.end_date::timestamp at time zone 'Asia/Ho_Chi_Minh'), 'OPEN_ENROLLMENT', h.cskh_id, h.branch_id
    from h
   where (not p_mine or h.cskh_id = v_me);
end;
$$;
revoke all on function app.work_holds_due(boolean, uuid) from public, anon, authenticated;

-- app.list_my_work (bản 865): thêm việc bảo lưu (dòng «972»), phần còn lại giữ nguyên.
CREATE OR REPLACE FUNCTION app.list_my_work(p_filters jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, true);
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_my uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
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
        union all select * from app.work_holds_due(v_mine, v_branch) -- 972: bảo lưu sắp hết, bản nạp cũ tới hạn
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
$function$;

