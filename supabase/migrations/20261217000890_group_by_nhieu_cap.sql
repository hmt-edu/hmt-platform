-- Group By nhiều cấp, nhiều trường (anh Trường chốt Q-13 16:33 17/12/2026; việc 6.1 PR 1, chỉ cơ sở dữ liệu, không đụng giao diện).
-- Trước đây ba hàm đếm nhóm (cơ hội, lead, phiếu test) chỉ nhận tối đa hai trường. Nay:
--  1. Số cấp tối đa là tham số list_group_by_max_levels (mặc định 3); vượt trần báo HMT_GROUP_BY_QUA_NHIEU_CAP.
--  2. Cơ hội và lead nhóm thẳng theo 14 trường + hai trường ngày (created_at, next_appointment_at); trường ngày nhận mức gom
--     'ngay' | 'tuan' | 'thang' (thiếu thì 'thang') qua tham số p_date_levels, ví dụ {"created_at": "tuan"}.
--  3. Cấm nhóm theo parent_name, parent_phone, student_name: báo HMT_GROUP_BY_TRUONG_CAM.
--  4. Kết quả: giữ nguyên 'total' và 'groups' (mỗi dòng lá có k1, l1, k2, l2, count như cũ, thêm keys, labels theo thứ tự trường truyền vào),
--     thêm 'tree' lồng đúng thứ tự trường: mỗi nút có key, label, count (tổng đã cộng ở máy chủ) và children.
-- Kiểm quyền và phạm vi xem giữ nguyên trong từng hàm (phần lọc không đổi so với mig 863 và 774).

-- Tham số số cấp tối đa (không viết cứng 3 trong code).
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values ('list_group_by_max_levels', 'Group By: số cấp tối đa', 'INT', 'cấp', 1, 5, '3', false, null, null,
        'Số trường tối đa được chọn trong bảng Group By của Lead, Cơ hội, Phiếu Test (nhóm lồng nhiều tầng).')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- ---------------------------------------------------------------------------
-- Hàm trợ giúp nội bộ (không cấp cho giao diện; chỉ ba hàm đếm nhóm bên dưới gọi).
-- ---------------------------------------------------------------------------

-- Kiểm danh sách trường nhóm. Lỗi: HMT_GROUP_BY_TRUONG_CAM, HMT_NHOM_SAI, HMT_GROUP_BY_QUA_NHIEU_CAP.
create or replace function app.assert_group_by_fields(p_fields text[], p_allowed text[], p_date_fields text[], p_date_levels jsonb)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_max integer := app.get_setting_int('list_group_by_max_levels');
begin
  -- Luật: cấm nhóm theo tên hoặc số điện thoại (định danh người, mỗi người một nhóm).
  if exists (select from unnest(coalesce(p_fields, array[]::text[])) x where x in ('parent_name', 'parent_phone', 'student_name')) then
    perform app.raise_error('HMT_GROUP_BY_TRUONG_CAM', 'Không nhóm theo tên hoặc số điện thoại được. Chọn trường khác.');
  end if;
  -- Luật: phải chọn ít nhất một trường.
  if coalesce(cardinality(p_fields), 0) = 0 then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn ít nhất một trường để nhóm.');
  end if;
  -- Luật: không vượt số cấp tối đa trong Cài đặt.
  if cardinality(p_fields) > v_max then
    perform app.raise_error('HMT_GROUP_BY_QUA_NHIEU_CAP', format('Chỉ được nhóm tối đa %s cấp.', v_max));
  end if;
  -- Luật: chỉ nhóm theo các trường cho phép.
  if exists (select from unnest(p_fields) x where x <> all (p_allowed)) then
    perform app.raise_error('HMT_NHOM_SAI', 'Trường nhóm không nằm trong danh sách cho phép của màn này.');
  end if;
  -- Luật: các cấp phải khác nhau.
  if (select count(distinct x) from unnest(p_fields) x) <> cardinality(p_fields) then
    perform app.raise_error('HMT_NHOM_SAI', 'Các cấp nhóm phải là các trường khác nhau.');
  end if;
  -- Luật: mức gom của trường ngày chỉ là ngày, tuần hoặc tháng.
  if p_date_levels is not null and jsonb_typeof(p_date_levels) = 'object'
     and exists (select from jsonb_each_text(p_date_levels) e
                  where e.key = any (p_date_fields) and e.value not in ('ngay', 'tuan', 'thang')) then
    perform app.raise_error('HMT_NHOM_SAI', 'Mức gom theo ngày chỉ là ngày, tuần hoặc tháng.');
  end if;
end;
$$;

-- Khoá nhóm theo mức gom: ngày YYYY-MM-DD; tuần = ngày đầu tuần (thứ Hai) YYYY-MM-DD; tháng YYYY-MM. Theo giờ Asia/Ho_Chi_Minh.
create or replace function app.group_date_key(p_ts timestamptz, p_level text)
returns text
language sql
stable
set search_path = ''
as $$
  select case p_level
    when 'ngay' then to_char((p_ts at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD')
    when 'tuan' then to_char(date_trunc('week', p_ts at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD')
    else to_char(p_ts at time zone 'Asia/Ho_Chi_Minh', 'YYYY-MM') end;
$$;

-- Nhãn hiển thị của khoá ngày.
create or replace function app.group_date_label(p_level text, p_key text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_level
    when 'ngay' then to_char(p_key::date, 'DD/MM/YYYY')
    when 'tuan' then 'Tuần từ ' || to_char(p_key::date, 'DD/MM/YYYY')
    else 'Tháng ' || substr(p_key, 6, 2) || '/' || substr(p_key, 1, 4) end; -- allow-number: vị trí ký tự trong khoá YYYY-MM, không phải số nghiệp vụ
$$;

-- Mảng khoá nhóm của một dòng (theo thứ tự trường truyền vào). Trường ngày gom theo mức trong p_date_levels, mặc định tháng.
create or replace function app.group_key_values(p_row jsonb, p_fields text[], p_date_levels jsonb)
returns text[]
language sql
stable
set search_path = ''
as $$
  select coalesce(array_agg(
           case when t.f in ('created_at', 'next_appointment_at')
                then app.group_date_key(nullif(p_row ->> t.f, '')::timestamptz, coalesce(nullif(p_date_levels ->> t.f, ''), 'thang'))
                else nullif(p_row ->> t.f, '') end
           order by t.ord), array[]::text[])
    from unnest(p_fields) with ordinality as t(f, ord);
$$;

-- Nhãn của một giá trị nhóm. Chỗ rỗng là «Chưa có».
create or replace function app.group_label(p_kind text, p_field text, p_key text, p_date_levels jsonb)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when coalesce(p_key, '') = '' then 'Chưa có'
    when p_field in ('created_at', 'next_appointment_at')
      then app.group_date_label(coalesce(nullif(p_date_levels ->> p_field, ''), 'thang'), p_key)
    when p_kind = 'LEAD' then app.lead_group_label(p_field, p_key)
    when p_kind = 'OPPORTUNITY' then app.opportunity_group_label(p_field, p_key)
    when p_kind = 'STUDENT_TEST' then app.student_test_group_label(p_field, p_key)
    else p_key end;
$$;

-- Dựng cây nhóm lồng từ các dòng lá {ks, n}; số đếm từng nút cộng ở máy chủ. Đệ quy theo từng cấp.
create or replace function app.group_tree_build(p_rows jsonb, p_level integer, p_kind text, p_fields text[], p_date_levels jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_nodes jsonb := '[]'::jsonb;
  r record;
begin
  for r in
    select q.k, q.n, q.sub_rows
      from (select nullif(e -> 'ks' ->> (p_level - 1), '') as k, sum((e ->> 'n')::bigint) as n, jsonb_agg(e) as sub_rows
              from jsonb_array_elements(p_rows) e
             group by 1) q
     order by coalesce(q.k, '')
  loop
    v_nodes := v_nodes || jsonb_build_array(jsonb_build_object(
      'key', coalesce(r.k, ''),
      'label', app.group_label(p_kind, p_fields[p_level], r.k, p_date_levels),
      'count', r.n,
      'children', case when p_level < cardinality(p_fields)
                       then app.group_tree_build(r.sub_rows, p_level + 1, p_kind, p_fields, p_date_levels)
                       else '[]'::jsonb end));
  end loop;
  return v_nodes;
end;
$$;

-- Kết quả đếm nhóm: total, groups (dòng lá phẳng, giữ k1/l1/k2/l2 như cũ, thêm keys/labels) và tree (lồng).
create or replace function app.group_counts_result(p_kind text, p_fields text[], p_date_levels jsonb, p_rows jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_groups jsonb;
  v_total bigint;
begin
  select coalesce(sum((e ->> 'n')::bigint), 0) into v_total from jsonb_array_elements(p_rows) e;
  select coalesce(jsonb_agg(x.g order by x.sort_key), '[]'::jsonb) into v_groups
    from (
      select array(select coalesce(k, '') from jsonb_array_elements_text(e -> 'ks') with ordinality t(k, o) order by o) as sort_key,
             jsonb_build_object(
               'keys', (select coalesce(jsonb_agg(coalesce(t.k, '') order by t.o), '[]'::jsonb) from jsonb_array_elements_text(e -> 'ks') with ordinality t(k, o)),
               'labels', (select coalesce(jsonb_agg(app.group_label(p_kind, p_fields[t.o::integer], t.k, p_date_levels) order by t.o), '[]'::jsonb)
                            from jsonb_array_elements_text(e -> 'ks') with ordinality t(k, o)),
               'k1', coalesce(e -> 'ks' ->> 0, ''), 'l1', app.group_label(p_kind, p_fields[1], e -> 'ks' ->> 0, p_date_levels),
               'k2', case when cardinality(p_fields) >= 2 then coalesce(e -> 'ks' ->> 1, '') else null end, -- allow-number: giữ k1/k2 cho giao diện cũ (cấp 1, 2), không phải số nghiệp vụ
               'l2', case when cardinality(p_fields) >= 2 then app.group_label(p_kind, p_fields[2], e -> 'ks' ->> 1, p_date_levels) else null end, -- allow-number: giữ k1/k2 cho giao diện cũ (cấp 1, 2)
               'count', (e ->> 'n')::bigint) as g
        from jsonb_array_elements(p_rows) e
    ) x;
  return jsonb_build_object('total', v_total, 'groups', v_groups,
                            'tree', app.group_tree_build(p_rows, 1, p_kind, p_fields, p_date_levels));
end;
$$;

revoke execute on function app.assert_group_by_fields(text[], text[], text[], jsonb), app.group_date_key(timestamptz, text),
  app.group_date_label(text, text), app.group_key_values(jsonb, text[], jsonb), app.group_label(text, text, text, jsonb),
  app.group_tree_build(jsonb, integer, text, text[], jsonb), app.group_counts_result(text, text[], jsonb, jsonb)
  from public, anon, authenticated;

-- Hai hàm đếm lead, cơ hội đổi chữ ký (thêm p_date_levels): bỏ chữ ký cũ rồi tạo lại. Lời gọi cũ chỉ truyền hai tham số vẫn chạy (tham số mới có mặc định).
drop function app.lead_group_counts(jsonb, text[]);
drop function app.opportunity_group_counts(jsonb, text[]);


-- app.lead_group_counts: bản trước 20261213000863. Group By nhiều cấp (tối đa theo tham số), trường ngày có mức gom.
CREATE OR REPLACE FUNCTION app.lead_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[], p_date_levels jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('LEAD', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_batch uuid := nullif(p_filters ->> 'import_batch_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_trash boolean := coalesce((p_filters ->> 'trash')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách lead.');
  end if;
  -- Luật Group By nhiều cấp (mig 890): số cấp tối đa lấy từ tham số list_group_by_max_levels; cấm nhóm theo tên, SĐT; trường ngày có mức gom.
  perform app.assert_group_by_fields(p_fields, array['stage', 'substage', 'source_type', 'source', 'channel', 'study_mode', 'campaign', 'owner', 'supporter', 'branch', 'record_status', 'school', 'student_birth_year', 'need', 'created_at', 'next_appointment_at'], array['created_at', 'next_appointment_at'], p_date_levels);
  with f as not materialized (
    select l.*
      from app.lead l
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and l.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and l.branch_id = any (v_my_branches)))
       -- Bản "Đã gộp" ẩn khỏi danh sách mặc định nhưng vẫn tìm được bằng mã (R-CRM-22); "chỉ bản đã gộp" là bộ lọc riêng.
       and (case when v_trash then l.record_status in ('DA_GOP', 'DA_HUY')
                 when v_only_merged then l.record_status = 'DA_GOP'
                 else (l.record_status = 'DANG_DUNG' or (v_merged and l.record_status = 'DA_GOP')
                       or (v_q is not null and l.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or l.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or l.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or l.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or l.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or l.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or l.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or l.study_mode_code = any (v_study_mode))
       and (v_campaign is null or l.campaign_id = v_campaign)
       and (v_batch is null or l.import_batch_id = v_batch)
       and (v_branch is null or l.branch_id = v_branch)
       and (v_owner is null or l.owner_id = v_owner)
       and (not v_mine or l.owner_id = auth.uid())
       and (not v_support_mine or l.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
            or ('OWNER' = any (v_mine_roles) and l.owner_id = auth.uid())
            or ('SUPPORT' = any (v_mine_roles) and l.supporter_id = auth.uid()))
       and (v_from is null or l.created_at >= v_from)
       and (v_to is null or l.created_at < v_to)
       and (v_next_from is null or l.next_appointment_at >= v_next_from)
       and (v_next_to is null or l.next_appointment_at < v_next_to)
       and (v_next_before is null or l.next_appointment_at < v_next_before)
       and (not v_no_appt or l.next_appointment_at is null)
       and (cardinality(v_appt) = 0
            or ('OVERDUE' = any (v_appt) and l.next_appointment_at < v_day_start)
            or ('TODAY' = any (v_appt) and l.next_appointment_at >= v_day_start and l.next_appointment_at < v_day_end)
            or ('UPCOMING' = any (v_appt) and l.next_appointment_at >= v_day_end)
            or ('NONE' = any (v_appt) and l.next_appointment_at is null))
  ),
  v as (
    select to_jsonb(x) as j
      from (select f.stage_code as stage, f.substage_code as substage, f.source_type_code as source_type, f.source_code as source,
                   f.channel_code as channel, f.study_mode_code as study_mode, f.campaign_id::text as campaign, f.owner_id::text as owner,
                   f.supporter_id::text as supporter, f.branch_id::text as branch, f.record_status as record_status, f.school as school,
                   f.student_birth_year::text as student_birth_year, f.need as need, f.created_at as created_at,
                   f.next_appointment_at as next_appointment_at
              from f) x
  ),
  grouped as (
    select app.group_key_values(v.j, p_fields, p_date_levels) as ks, count(*) as n from v group by 1
  )
  select app.group_counts_result('LEAD', p_fields, p_date_levels,
           coalesce(jsonb_agg(jsonb_build_object('ks', to_jsonb(g.ks), 'n', g.n)), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.list_appointments(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_appointments(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'time_asc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$

-- app.opportunity_group_counts: bản trước 20261213000863. Group By nhiều cấp (tối đa theo tham số), trường ngày có mức gom.
CREATE OR REPLACE FUNCTION app.opportunity_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[], p_date_levels jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('OPPORTUNITY', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách cơ hội.');
  end if;
  -- Luật Group By nhiều cấp (mig 890): số cấp tối đa lấy từ tham số list_group_by_max_levels; cấm nhóm theo tên, SĐT; trường ngày có mức gom.
  perform app.assert_group_by_fields(p_fields, array['stage', 'substage', 'source_type', 'source', 'channel', 'study_mode', 'campaign', 'owner', 'supporter', 'branch', 'record_status', 'school', 'student_birth_year', 'need', 'created_at', 'next_appointment_at'], array['created_at', 'next_appointment_at'], p_date_levels);
  with f as not materialized (
    select o.*
      from app.opportunity o
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches)))
       and (case when v_only_merged then o.record_status = 'DA_GOP'
             else (v_merged or o.record_status = 'DANG_DUNG'
                   or (v_q is not null and o.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or o.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or o.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or o.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or o.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or o.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or o.study_mode_code = any (v_study_mode))
       and (v_campaign is null or o.campaign_id = v_campaign)
       and (v_branch is null or o.branch_id = v_branch)
       and (v_owner is null or o.owner_id = v_owner)
       and (not v_mine or o.owner_id = auth.uid())
       and (not v_support_mine or o.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and o.owner_id = auth.uid())
        or ('SUPPORT' = any (v_mine_roles) and o.supporter_id = auth.uid()))
       and (v_parent is null or o.parent_id = v_parent)
       and (v_lead is null or o.lead_id = v_lead)
       and (not coalesce((p_filters ->> 'direct_only')::boolean, false) or o.lead_id is null)
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
       and (v_next_from is null or o.next_appointment_at >= v_next_from)
       and (v_next_to is null or o.next_appointment_at < v_next_to)
       and (v_next_before is null or o.next_appointment_at < v_next_before)
       and (not v_no_appt or o.next_appointment_at is null)
       and (cardinality(v_appt) = 0
        or ('OVERDUE' = any (v_appt) and o.next_appointment_at < v_day_start)
        or ('TODAY' = any (v_appt) and o.next_appointment_at >= v_day_start and o.next_appointment_at < v_day_end)
        or ('UPCOMING' = any (v_appt) and o.next_appointment_at >= v_day_end)
        or ('NONE' = any (v_appt) and o.next_appointment_at is null))
  ),
  v as (
    select to_jsonb(x) as j
      from (select f.stage_code as stage, f.substage_code as substage, f.source_type_code as source_type, f.source_code as source,
                   f.channel_code as channel, f.study_mode_code as study_mode, f.campaign_id::text as campaign, f.owner_id::text as owner,
                   f.supporter_id::text as supporter, f.branch_id::text as branch, f.record_status as record_status, f.school as school,
                   f.student_birth_year::text as student_birth_year, f.need as need, f.created_at as created_at,
                   f.next_appointment_at as next_appointment_at
              from f) x
  ),
  grouped as (
    select app.group_key_values(v.j, p_fields, p_date_levels) as ks, count(*) as n from v group by 1
  )
  select app.group_counts_result('OPPORTUNITY', p_fields, p_date_levels,
           coalesce(jsonb_agg(jsonb_build_object('ks', to_jsonb(g.ks), 'n', g.n)), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.student_test_filtered(p_filters jsonb, p_scope text, p_with_status boolean)
CREATE OR REPLACE FUNCTION app.student_test_filtered(p_filters jsonb, p_scope text, p_with_status boolean DEFAULT true)
 RETURNS SETOF app.student_test
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_my_branch uuid := app.current_branch_id();

-- app.student_test_group_counts: bản trước 20261201000774. Group By nhiều cấp (tối đa theo tham số).
create or replace function app.student_test_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('STUDENT_TEST', 'XEM');
  v_allowed text[] := array['status', 'subject', 'mode', 'level', 'owner', 'grader', 'test_branch',
                            'grade', 'branch', 'created_branch', 'room', 'creator', 'exam', 'suggested_level',
                            'suggested_framework', 'cancel_reason', 'opp_stage', 'opp_substage',
                            'test_day', 'test_week', 'created_day'];
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách phiếu kiểm tra.');
  end if;
  -- Luật Group By nhiều cấp (mig 890): số cấp tối đa lấy từ tham số list_group_by_max_levels; cấm nhóm theo tên, SĐT.
  perform app.assert_group_by_fields(p_fields, v_allowed, array[]::text[], '{}'::jsonb);
  with f as materialized (
    select * from app.student_test_filtered(p_filters, v_scope)
  ),
  v as (
    select f.status_code as status, f.subject_code as subject, f.mode_code as mode, f.level_code as level,
           f.owner_id::text as owner, f.grader_id::text as grader, f.test_branch_id::text as test_branch,
           f.grade_code as grade, f.branch_id::text as branch, f.created_branch_id::text as created_branch,
           f.room_id::text as room, f.created_by::text as creator, nullif(f.exam_name, '') as exam,
           f.suggested_level_code as suggested_level, f.suggested_framework_code as suggested_framework,
           f.cancel_reason_code as cancel_reason, o.stage_code as opp_stage, o.substage_code as opp_substage,
           to_char((f.scheduled_at at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD') as test_day,
           to_char(date_trunc('week', f.scheduled_at at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD') as test_week,
           to_char((f.created_at at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD') as created_day
      from f
      join app.opportunity o on o.id = f.opportunity_id
  ),
  grouped as (
    select app.group_key_values(to_jsonb(v), p_fields, '{}'::jsonb) as ks, count(*) as n from v group by 1
  )
  select app.group_counts_result('STUDENT_TEST', p_fields, '{}'::jsonb,
           coalesce(jsonb_agg(jsonb_build_object('ks', to_jsonb(g.ks), 'n', g.n)), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$$;


-- Nhãn nhóm của lead và cơ hội: thêm kênh, chiến dịch, người hỗ trợ, trạng thái bản ghi (bản trước: 20261213000851).
create or replace function app.lead_group_label(p_field text, p_key text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when coalesce(p_key, '') = '' then 'Chưa có'
    when p_field = 'stage' then coalesce((select name from app.catalog_item where catalog_code = 'LEAD_STAGE' and code = p_key), p_key)
    when p_field = 'substage' then coalesce((select name from app.catalog_item where catalog_code = 'LEAD_SUBSTAGE' and code = p_key), p_key)
    when p_field = 'source_type' then coalesce((select name from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = p_key), p_key)
    when p_field = 'source' then coalesce((select name from app.catalog_item where catalog_code = 'SOURCE' and code = p_key), p_key)
    when p_field = 'channel' then coalesce((select name from app.catalog_item where catalog_code = 'SOURCE_CHANNEL' and code = p_key), p_key)
    when p_field = 'study_mode' then coalesce((select name from app.catalog_item where catalog_code = 'STUDY_MODE' and code = p_key), p_key)
    when p_field = 'campaign' then coalesce((select name from app.campaign where id = p_key::uuid), p_key)
    when p_field in ('owner', 'supporter') then coalesce(app.staff_display_name(p_key::uuid), p_key)
    when p_field = 'branch' then coalesce((select code || ' ' || name from app.branch where id = p_key::uuid), p_key)
    when p_field = 'record_status' then case p_key when 'DANG_DUNG' then 'Đang dùng' when 'DA_GOP' then 'Đã gộp' else p_key end
    else p_key end;
$$;

create or replace function app.opportunity_group_label(p_field text, p_key text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when coalesce(p_key, '') = '' then 'Chưa có'
    when p_field = 'stage' then coalesce((select name from app.catalog_item where catalog_code = 'OPP_STAGE' and code = p_key), p_key)
    when p_field = 'substage' then coalesce((select name from app.catalog_item where catalog_code = 'OPP_SUBSTAGE' and code = p_key), p_key)
    when p_field = 'source_type' then coalesce((select name from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = p_key), p_key)
    when p_field = 'source' then coalesce((select name from app.catalog_item where catalog_code = 'SOURCE' and code = p_key), p_key)
    when p_field = 'channel' then coalesce((select name from app.catalog_item where catalog_code = 'SOURCE_CHANNEL' and code = p_key), p_key)
    when p_field = 'study_mode' then coalesce((select name from app.catalog_item where catalog_code = 'STUDY_MODE' and code = p_key), p_key)
    when p_field = 'campaign' then coalesce((select name from app.campaign where id = p_key::uuid), p_key)
    when p_field in ('owner', 'supporter') then coalesce(app.staff_display_name(p_key::uuid), p_key)
    when p_field = 'branch' then coalesce((select code || ' ' || name from app.branch where id = p_key::uuid), p_key)
    when p_field = 'record_status' then case p_key when 'DANG_DUNG' then 'Đang dùng' when 'DA_GOP' then 'Đã gộp' else p_key end
    else p_key end;
$$;

-- Quyền gọi: chỉ người đã đăng nhập; mỗi hàm tự kiểm quyền bên trong.
revoke execute on function app.lead_group_counts(jsonb, text[], jsonb), app.opportunity_group_counts(jsonb, text[], jsonb) from public, anon;
grant execute on function app.lead_group_counts(jsonb, text[], jsonb), app.opportunity_group_counts(jsonb, text[], jsonb) to authenticated;
