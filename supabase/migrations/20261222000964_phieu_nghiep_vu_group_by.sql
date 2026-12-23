-- Migration 964 (Code D, 22/12/2026, Chat cấp số; Soi UX CS-05 dòng 16): Group By ở máy chủ cho màn Phiếu nghiệp vụ.
-- Trước: danh sách phiếu không có Group By. Nay nhóm theo Loại phiếu, Trạng thái, Cơ sở, Người tạo (một hoặc hai cấp, như màn Ticket).
-- (1) app.ticket_task_filter_rows(p_filters): điều kiện lọc của danh sách tách ra một chỗ (chép nguyên từ list_ticket_tasks bản 683)
--     và thêm lọc created_by (để mở nhóm «Người tạo» tải đúng dòng). Hàm chạy quyền người gọi: RLS của ticket_task áp như cũ.
-- (2) app.list_ticket_tasks: chép bản 683, chỉ đổi phần lọc sang hàm (1).
-- (3) app.ticket_task_group_counts(p_filters, p_fields): số phiếu theo nhóm, dạng {total, groups[k1,l1,k2,l2,count]} như ticket_group_counts.
--     Nhãn Loại phiếu, Trạng thái do giao diện gắn (chữ chỉ nằm ở phieuTypes.ts); máy chủ gắn nhãn Cơ sở, Người tạo.
-- SQL động: không. Chỉ mục: không thêm (ticket_task đã có chỉ mục branch_id, status_code, created_at; nhóm đếm quét cùng tập dòng với danh sách).

create or replace function app.ticket_task_filter_rows(p_filters jsonb default '{}'::jsonb)
returns setof app.ticket_task
language plpgsql
stable
set search_path = ''
as $$
declare
  v_q text := nullif(btrim(coalesce(p_filters ->> 'q', '')), '');
  v_status text := nullif(p_filters ->> 'status_code', '');
  v_type text := nullif(p_filters ->> 'task_type', '');
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_creator uuid := nullif(p_filters ->> 'created_by', '')::uuid;
  v_for_me boolean := coalesce((p_filters ->> 'cho_toi')::boolean, false);
  v_for_acc boolean := coalesce((p_filters ->> 'cho_ke_toan')::boolean, false);
  v_can_approve boolean := app.has_permission('TICKET', 'DUYET');
  v_is_acc boolean := exists (select from app.user_role ur where ur.user_id = auth.uid() and ur.is_active and ur.role_code in ('ACCOUNTANT', 'ADMIN'));
  -- Luật R-CS-07 (N0 #18): cấp Quản lý cơ sở chỉ Trưởng cơ sở hoặc Admin thấy trong «Chờ tôi duyệt».
  v_is_mgr boolean := exists (select from app.user_role ur where ur.user_id = auth.uid() and ur.is_active and ur.role_code in ('BRANCH_MANAGER', 'ADMIN'));
begin
  return query
    select k.*
      from app.ticket_task k
      join app.ticket t on t.id = k.ticket_id
     where (v_status is null or k.status_code = v_status)
       and (v_type is null or k.task_type = v_type)
       and (v_branch is null or k.branch_id = v_branch)
       and (v_creator is null or k.created_by = v_creator)
       and (v_q is null or k.code ilike '%' || v_q || '%' or t.code ilike '%' || v_q || '%')
       and (not v_for_me or (k.status_code = 'CHO_DUYET' and v_can_approve and (k.created_by is distinct from auth.uid() or ('KE_TOAN' = any (k.levels) and 'ADMIN' = any (app.current_roles())))
                             and case when k.levels[k.current_level] = 'KE_TOAN' then v_is_acc else v_is_mgr end))
       and (not v_for_acc or (k.status_code = 'CHO_DUYET' and k.levels[k.current_level] = 'KE_TOAN'));
end;
$$;
revoke execute on function app.ticket_task_filter_rows(jsonb) from public, anon;
grant execute on function app.ticket_task_filter_rows(jsonb) to authenticated;

create or replace function app.list_ticket_tasks(p_filters jsonb default '{}'::jsonb, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_total bigint;
  v_rows jsonb;
begin
  -- 964: điều kiện lọc chuyển vào app.ticket_task_filter_rows (dùng chung với app.ticket_task_group_counts, một chỗ).
  with f as (
    select r.id, r.created_at from app.ticket_task_filter_rows(p_filters) r)
  select (select count(*) from f),
         coalesce((select jsonb_agg(jsonb_build_object(
                    'id', k.id, 'code', k.code, 'task_type', k.task_type, 'status_code', k.status_code,
                    'level', k.current_level, 'level_total', cardinality(k.levels),
                    'next_role', case when k.status_code = 'CHO_DUYET' then k.levels[k.current_level] end,
                    'next_approver', case when k.status_code = 'CHO_DUYET' then app.ticket_task_next_approver(k.branch_id, k.levels[k.current_level]) end,
                    'ticket_id', k.ticket_id, 'ticket_code', t.code,
                    'student_name', (select s.full_name from app.student s where s.id = t.student_id),
                    'branch_code', (select b.code from app.branch b where b.id = k.branch_id),
                    'created_at', k.created_at, 'due_at', t.resolve_due_at) order by k.created_at desc, k.id)
                   from (select f.id from f order by f.created_at desc, f.id limit v_limit offset v_offset) x
                   join app.ticket_task k on k.id = x.id join app.ticket t on t.id = k.ticket_id), '[]'::jsonb)
    into v_total, v_rows;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;

-- Nhãn nhóm: Cơ sở (mã + tên), Người tạo (tên hiển thị); Loại phiếu, Trạng thái để giao diện gắn (null).
create or replace function app.ticket_task_group_label(p_field text, p_key text)
returns text
language sql
stable
set search_path = ''
as $$
  select case
           when p_key is null or p_key = '' then null
           when p_field = 'branch' then (select b.code || ' ' || b.name from app.branch b where b.id = p_key::uuid)
           when p_field = 'creator' then app.staff_display_name(p_key::uuid)
         end;
$$;
revoke execute on function app.ticket_task_group_label(text, text) from public, anon;
grant execute on function app.ticket_task_group_label(text, text) to authenticated;

-- app.ticket_task_group_counts: số phiếu nghiệp vụ theo nhóm (Group By màn CS-05). Ai gọi: người xem được phiếu (RLS như danh sách).
-- Vào: bộ lọc như list_ticket_tasks; trường nhóm theo cấp (type, status, branch, creator). Ra: {total, groups}.
create or replace function app.ticket_task_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau (Group By K1_nhom).
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('type', 'status', 'branch', 'creator'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (loại phiếu, trạng thái, cơ sở, người tạo).');
  end if;
  with f as not materialized (
    select r.task_type, r.status_code, r.branch_id, r.created_by from app.ticket_task_filter_rows(p_filters) r
  ), keyed as (
    select case v_f1 when 'type' then f.task_type when 'status' then f.status_code
                     when 'branch' then f.branch_id::text when 'creator' then f.created_by::text end as k1,
           case v_f2 when 'type' then f.task_type when 'status' then f.status_code
                     when 'branch' then f.branch_id::text when 'creator' then f.created_by::text end as k2
      from f
  ), grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(x.k1, ''), 'l1', app.ticket_task_group_label(v_f1, x.k1),
             'k2', case when v_f2 is null then null else coalesce(x.k2, '') end,
             'l2', case when v_f2 is null then null else app.ticket_task_group_label(v_f2, x.k2) end,
             'count', x.n) order by x.k1 nulls first, x.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped x;
  return v_result;
end;
$$;
revoke execute on function app.ticket_task_group_counts(jsonb, text[]) from public, anon;
grant execute on function app.ticket_task_group_counts(jsonb, text[]) to authenticated;
