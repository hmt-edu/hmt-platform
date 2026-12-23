-- Migration 994 (Code D, 23/12/2026, Chat cấp số; Soi UX Đào tạo dòng 122, 81): danh sách Yêu cầu buổi (YC-01) theo khuôn danh sách chung K03.
-- Trước: chỉ hai nút Chờ duyệt / Tất cả, không tìm, không Filters, Group By, không lọc cơ sở.
-- (1) app.session_request_filter_rows(p_filters) (hàm trong): quyền xem (SESSION · XEM, như bản 865) + điều kiện lọc một chỗ:
--     status (mảng) hoặc status_code, kind, class_id, branch_id, created_by, q (mã yêu cầu hoặc mã lớp), date_from, date_to (ngày buổi).
-- (2) app.list_session_requests: chép bản 865 (mới nhất trên main), chỉ đổi phần lọc sang hàm (1), thêm sắp xếp (p_filters.sort) và branch_code.
-- (3) app.session_request_group_label, app.session_request_group_counts(p_filters, p_fields): Group By ở máy chủ theo Loại, Tình trạng,
--     Cơ sở, Lớp (một hoặc hai cấp) như ticket_task_group_counts (mig 964). Nhãn Loại, Tình trạng do giao diện gắn.
-- SQL động: không. Chỉ mục: không thêm (session_request_list_idx (branch_id, status_code, created_at desc), session_request_class_idx có sẵn;
-- tìm theo mã quét trong phạm vi cơ sở, bảng nhỏ: vài trăm dòng mỗi năm mỗi cơ sở).

create or replace function app.session_request_filter_rows(p_filters jsonb default '{}'::jsonb)
returns setof app.session_request
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('SESSION', 'XEM');
  v_status text[] := case when jsonb_typeof(p_filters -> 'status') = 'array'
                          then array(select jsonb_array_elements_text(p_filters -> 'status'))
                          when nullif(p_filters ->> 'status_code', '') is not null then array[p_filters ->> 'status_code'] end;
  v_kind text := nullif(p_filters ->> 'kind', '');
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_creator uuid := nullif(p_filters ->> 'created_by', '')::uuid;
  v_q text := nullif(btrim(coalesce(p_filters ->> 'q', '')), '');
  v_from date := nullif(p_filters ->> 'date_from', '')::date;
  v_to date := nullif(p_filters ->> 'date_to', '')::date;
begin
  -- Luật quyền (bản 865): cần SESSION · XEM phạm vi Cơ sở hoặc Toàn hệ thống; «được phân công» không xem danh sách này.
  if v_scope is null or v_scope = 'DUOC_PHAN_CONG' then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem yêu cầu buổi.');
  end if;
  return query
    select r.* from app.session_request r
     where (v_scope = 'TOAN_HE_THONG' or app.in_my_branches(r.branch_id))
       and (v_status is null or r.status_code = any (v_status))
       and (v_kind is null or r.kind = v_kind)
       and (v_class is null or r.class_id = v_class)
       and (v_branch is null or r.branch_id = v_branch)
       and (v_creator is null or r.created_by = v_creator)
       and (v_from is null or r.session_date >= v_from)
       and (v_to is null or r.session_date <= v_to)
       and (v_q is null or r.code ilike '%' || v_q || '%'
            or exists (select from app.class c where c.id = r.class_id and c.code ilike '%' || v_q || '%'));
end;
$$;
revoke execute on function app.session_request_filter_rows(jsonb) from public, anon, authenticated;

-- (2) Chép bản 865.
CREATE OR REPLACE FUNCTION app.list_session_requests(p_filters jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('SESSION', 'XEM');
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100); -- allow-number: trần phân trang theo quy ước hiệu năng
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_sort text := coalesce(nullif(p_filters ->> 'sort', ''), 'created_desc');
  v_can_approve text := app.permission_scope('SESSION', 'DUYET');
  v_total bigint;
  v_rows jsonb;
begin
  -- 994: quyền xem và điều kiện lọc chuyển vào app.session_request_filter_rows (dùng chung với nhóm đếm, một chỗ).
  with f as (
    select r.* from app.session_request_filter_rows(p_filters) r
  ), page as (
    -- 994: sắp xếp ở máy chủ (mặc định mới tạo trước; theo ngày buổi; theo mã).
    select * from f
     order by case when v_sort = 'session_date_asc' then session_date end asc,
              case when v_sort = 'session_date_desc' then session_date end desc,
              case when v_sort = 'code_asc' then code end asc,
              created_at desc, code desc
     limit v_limit offset v_offset
  )
  select (select count(*) from f),
         coalesce(jsonb_agg(jsonb_build_object(
           'id', p.id, 'code', p.code, 'kind', p.kind, 'status_code', p.status_code,
           'class_id', p.class_id, 'class_code', c.code,
           'branch_code', (select b.code from app.branch b where b.id = p.branch_id),
           'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
           'student_count', case when p.kind in ('BO_TRO', 'HOC_BU') then (select count(*) from app.session_request_student rs where rs.request_id = p.id and rs.is_active)
                                 else (select count(distinct e.student_id) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                                        where ec.class_id = c.id and ec.end_date is null) end,
           'student_names', case when p.kind in ('BO_TRO', 'HOC_BU') then (select coalesce(jsonb_agg(st.full_name order by st.full_name), '[]'::jsonb)
                                                               from app.session_request_student rs join app.student st on st.id = rs.student_id
                                                              where rs.request_id = p.id and rs.is_active) else '[]'::jsonb end,
           'teacher_name', app.staff_display_name(p.teacher_id),
           'session_date', p.session_date, 'start_time', p.start_time, 'end_time', p.end_time,
           'room_name', (select rm.name from app.room rm where rm.id = p.room_id),
           'note', p.note, 'reason', p.reason, 'session_type_code', p.session_type_code,
           'exam', case when p.session_type_code is not null then jsonb_build_object('scope', p.exam_scope, 'max_score', p.exam_max_score, 'mode', p.exam_mode,
                         'max_memory', p.exam_max_memory, 'max_understand', p.exam_max_understand, 'max_apply', p.exam_max_apply) end, 'created_at', p.created_at, 'created_by_name', app.staff_display_name(p.created_by),
           'reject_reason_code', p.reject_reason_code, 'reject_note', p.reject_note, 'created_session_id', p.created_session_id,
           'can_approve', p.status_code = 'CHO_DUYET' and (v_can_approve = 'TOAN_HE_THONG' or (v_can_approve = 'CO_SO' and app.in_my_branches(p.branch_id))))
           order by case when v_sort = 'session_date_asc' then p.session_date end asc,
                    case when v_sort = 'session_date_desc' then p.session_date end desc,
                    case when v_sort = 'code_asc' then p.code end asc,
                    p.created_at desc, p.code desc), '[]'::jsonb)
    into v_total, v_rows
    from page p join app.class c on c.id = p.class_id;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$function$;


-- (3) Nhãn nhóm: Cơ sở (mã + tên), Lớp (mã); Loại, Tình trạng để giao diện gắn (null).
create or replace function app.session_request_group_label(p_field text, p_key text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
           when p_key is null or p_key = '' then null
           when p_field = 'branch' then (select b.code || ' ' || b.name from app.branch b where b.id = p_key::uuid)
           when p_field = 'class' then (select c.code from app.class c where c.id = p_key::uuid)
         end;
$$;
revoke execute on function app.session_request_group_label(text, text) from public, anon, authenticated;

-- app.session_request_group_counts: số yêu cầu buổi theo nhóm (Group By màn YC-01). Ai gọi: người xem được danh sách (quyền ở hàm (1)).
-- Vào: bộ lọc như list_session_requests; trường nhóm theo cấp (kind, status, branch, class). Ra: {total, groups[k1,l1,k2,l2,count]}.
create or replace function app.session_request_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau (Group By K1_nhom).
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('kind', 'status', 'branch', 'class'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (loại, tình trạng, cơ sở, lớp).');
  end if;
  with f as not materialized (
    select r.kind, r.status_code, r.branch_id, r.class_id from app.session_request_filter_rows(p_filters) r
  ), keyed as (
    select case v_f1 when 'kind' then f.kind when 'status' then f.status_code
                     when 'branch' then f.branch_id::text when 'class' then f.class_id::text end as k1,
           case v_f2 when 'kind' then f.kind when 'status' then f.status_code
                     when 'branch' then f.branch_id::text when 'class' then f.class_id::text end as k2
      from f
  ), grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(x.k1, ''), 'l1', app.session_request_group_label(v_f1, x.k1),
             'k2', case when v_f2 is null then null else coalesce(x.k2, '') end,
             'l2', case when v_f2 is null then null else app.session_request_group_label(v_f2, x.k2) end,
             'count', x.n) order by x.k1 nulls first, x.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped x;
  return v_result;
end;
$$;
revoke execute on function app.session_request_group_counts(jsonb, text[]) from public, anon;
grant execute on function app.session_request_group_counts(jsonb, text[]) to authenticated;
