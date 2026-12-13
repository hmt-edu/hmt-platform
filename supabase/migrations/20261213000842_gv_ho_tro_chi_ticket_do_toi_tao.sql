-- Migration 842 (Code E, 14/12/2026): danh sách «Hỗ trợ» của giáo viên chỉ hiện yêu cầu do chính người đó tạo hoặc được giao cho người đó.
-- Anh Trường chốt 14/12/2026 00:54 (QUYẾT ĐỊNH ANH), theo canvas «Chỉ thấy yêu cầu do bạn tạo»: bỏ phạm vi cũ «Tôi và lớp của tôi» (R-GV-25, 764).
-- Chỉ đổi điều kiện phạm vi của app.teacher_ticket_list (create or replace, không đổi chữ ký, cột trả về, quyền gọi). Admin như cũ.
-- app.teacher_class_tickets (tab «Yêu cầu» của một lớp) GIỮ NGUYÊN: chưa có quyết định đổi.
-- Không thêm chỉ mục: lọc theo created_by dùng ticket_created_by_idx, theo assignee_id dùng ticket_assignee_status_idx (đều có từ trước); phạm vi nay không gọi tập lớp nữa.

create or replace function app.teacher_ticket_list(p_limit integer default null, p_offset integer default 0, p_class_id uuid default null,
                                                   p_filter text default null, p_search text default null, p_ticket_type text default null,
                                                   p_group_code text default null, p_status_codes text[] default null,
                                                   p_priority_code text default null, p_from date default null, p_to date default null,
                                                   p_group_by text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_statuses text[] := app.teacher_ticket_filter_statuses(p_filter);
  v_search text := nullif(app.fold_text(btrim(coalesce(p_search, ''))), '');
  v_admin boolean;
  v_me uuid := (select auth.uid());
  v_total bigint;
  v_rows jsonb;
  v_counts jsonb;
  v_groups jsonb;
begin
  if not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng xem được ticket lớp mình.');
  end if;
  perform app.require_feature('AFTERSALE', app.current_branch_id());
  if p_filter is not null and v_statuses is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Bộ lọc trạng thái không có.');
  end if;
  -- 762: giá trị lọc, nhóm hợp lệ.
  if (p_ticket_type is not null and p_ticket_type not in ('GV', 'DN', 'KN'))
     or (p_priority_code is not null and p_priority_code not in ('KHAN', 'CAO', 'THUONG', 'THAP'))
     or (p_status_codes is not null and not p_status_codes <@ array['MOI', 'DA_GIAO', 'DANG_XU_LY', 'CHO_THONG_TIN', 'DA_XU_LY', 'DA_DONG', 'DA_HUY'])
     or (p_group_by is not null and p_group_by not in ('STATUS', 'GROUP', 'CLASS', 'PRIORITY')) then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Bộ lọc hoặc cách nhóm không hợp lệ.');
  end if;
  v_admin := app.has_role_or_admin('{}');
  with scope as materialized (
    select t from app.ticket t
     -- 842 (anh Trường chốt 14/12/2026 00:54, canvas «Chỉ thấy yêu cầu do bạn tạo»): giáo viên, trợ giảng chỉ thấy yêu cầu DO MÌNH TẠO hoặc ĐƯỢC GIAO CHO MÌNH (Chat 02:52)
     -- (bỏ phạm vi «Tôi và lớp của tôi»). Admin như cũ: mọi ticket gắn lớp hoặc do giáo viên báo.
     where (p_class_id is null or t.class_id = p_class_id)
       and case when v_admin then t.class_id is not null or t.ticket_type = 'GV'
                else t.branch_id = app.current_branch_id() and (t.created_by = v_me or t.assignee_id = v_me) end
       -- 762: lọc loại, nhóm, mức ưu tiên, khoảng ngày tạo (giờ Việt Nam).
       and (p_ticket_type is null or t.ticket_type = p_ticket_type)
       and (p_group_code is null or exists (select from app.ticket_category c where c.code = t.category_code and c.parent_code = p_group_code))
       and (p_priority_code is null or t.priority_code = p_priority_code)
       and (p_from is null or (t.created_at at time zone 'Asia/Ho_Chi_Minh')::date >= p_from)
       and (p_to is null or (t.created_at at time zone 'Asia/Ho_Chi_Minh')::date <= p_to)
       -- 762: tìm theo mã ticket, tiêu đề, tên học sinh (giáo viên thấy tên học sinh, R-GV-13 chỉ ẩn phụ huynh); không dấu.
       and (v_search is null
            or app.fold_text(concat_ws(' ', t.code, t.title, (select s.full_name from app.student s where s.id = t.student_id))) like '%' || v_search || '%')
  ), f as (
    -- Luật khung GV2-06: chip lọc theo nhóm trạng thái; 762: thêm lọc trạng thái cụ thể.
    select s.t,
           case p_group_by when 'STATUS' then (s.t).status_code
                           when 'GROUP' then (select c.parent_code from app.ticket_category c where c.code = (s.t).category_code)
                           when 'CLASS' then (s.t).class_id::text
                           when 'PRIORITY' then (s.t).priority_code end as group_key
      from scope s
     where (v_statuses is null or (s.t).status_code = any (v_statuses))
       and (p_status_codes is null or (s.t).status_code = any (p_status_codes))
  ), page as (
    select * from f order by f.group_key nulls last, (f.t).created_at desc, (f.t).id limit v_limit offset v_offset
  )
  select (select count(*) from f),
         coalesce(jsonb_agg(app.ticket_row(p.t)
           || jsonb_build_object(
                'class_code', (select k.code from app.class k where k.id = (p.t).class_id),
                'student_name', (select s.full_name from app.student s where s.id = (p.t).student_id),
                'nature_code', (select c.nature_code from app.ticket_category c where c.code = (p.t).category_code),
                'session', app.ticket_session_json((p.t).id),
                -- R-GV-25: chỉ người tạo, người được giao (và Admin) mở được chi tiết có trao đổi.
                'can_open', v_admin or v_me = (p.t).created_by or v_me is not distinct from (p.t).assignee_id,
                -- 762: mã để giao diện nhóm, lọc.
                'category_code', (p.t).category_code, 'class_id', (p.t).class_id, 'group_key', p.group_key)
           order by p.group_key nulls last, (p.t).created_at desc, (p.t).id), '[]'::jsonb),
         (select coalesce(jsonb_object_agg(x.status_code, x.n), '{}'::jsonb)
            from (select (s.t).status_code, count(*) as n from scope s group by (s.t).status_code) x),
         -- 762: số mỗi nhóm trên toàn tập đã lọc (không theo trang).
         coalesce((select jsonb_agg(jsonb_build_object('key', g.group_key, 'name', g.name, 'count', g.n) order by g.group_key nulls last)
                     from (select f.group_key, count(*) as n,
                                  case p_group_by
                                    when 'STATUS' then (select ci.name from app.catalog_item ci where ci.catalog_code = 'TICKET_STATUS' and ci.code = f.group_key)
                                    when 'GROUP' then (select c.name from app.ticket_category c where c.code = f.group_key)
                                    when 'CLASS' then (select k.code from app.class k where k.id::text = f.group_key)
                                    when 'PRIORITY' then (select ci.name from app.catalog_item ci where ci.catalog_code = 'TICKET_PRIORITY' and ci.code = f.group_key)
                                  end as name
                             from f where p_group_by is not null group by f.group_key) g), '[]'::jsonb)
    into v_total, v_rows, v_counts, v_groups
    from page p;
  return jsonb_build_object('total', v_total, 'rows', v_rows, 'status_counts', v_counts, 'groups', v_groups);
end;
$$;
revoke execute on function app.teacher_ticket_list(integer, integer, uuid, text, text, text, text, text[], text, date, date, text) from public, anon, authenticated;
grant execute on function app.teacher_ticket_list(integer, integer, uuid, text, text, text, text, text[], text, date, date, text) to authenticated;
