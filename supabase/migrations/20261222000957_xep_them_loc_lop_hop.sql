-- Migration 957 (Code D, 22/12/2026, Chat cấp số 17:26; Soi UX LOP-03 «Xếp thêm», rủi ro CAO vì đổi hàm đọc danh sách ghi danh).
-- «Xếp thêm» ở Học sinh của lớp mở Chờ xếp lớp: trước chỉ lọc được theo cơ sở (PR #1635), còn lẫn ghi danh khác môn, khác khối
-- nên người xếp phải dò từng dòng. Nay p_filters nhận fits_class_id: chỉ giữ ghi danh XẾP ĐƯỢC vào lớp đó theo cùng luật môn, khối
-- của hộp Xếp lớp (app.enrollment_matching_classes, mig 931): có gói thì app.package_matches_class_subject(môn gói, môn lớp) và khối lớp
-- nằm trong khoảng khối của gói; không gói thì đúng môn của ghi danh, không lọc khối.
-- Thân app.enrollment_list và app.enrollment_group_counts chép nguyên bản đang chạy (mig 865), chỉ thêm các dòng ghi «957».
-- Quyền, phạm vi cơ sở không đổi (app.enrollment_read_scope, app.my_branch_ids). Luật xếp lớp (app.assign_enrollment_class) không đổi.
-- Chỉ mục: không thêm. Hàm con đọc một dòng app.class theo khoá chính và một dòng app.sales_package theo khoá chính.

select set_config('hmt.migration', 'on', false);

-- Ghi danh (gói, môn) có xếp được vào lớp p_class_id theo môn, khối không (R-GD-06; mig 931 cho ghi danh không gói).
-- Hàm con nội bộ của hai hàm đọc dưới; không kiểm quyền (hàm gọi đã lọc phạm vi). Lớp không tồn tại thì false.
create or replace function app.enrollment_fits_class(p_package_id uuid, p_subject_code text, p_class_id uuid)
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce((
    select case
             when p_package_id is null then app.package_matches_class_subject(p_subject_code, c.subject_code)
             else exists (
               select from app.sales_package p
                where p.id = p_package_id
                  and app.package_matches_class_subject(p.subject_code, c.subject_code)
                  and (p.grade_from_code is null
                       or (c.grade_code >= p.grade_from_code and c.grade_code <= coalesce(p.grade_to_code, p.grade_from_code))))
           end
      from app.class c where c.id = p_class_id), false)
$$;

-- Hàm con nội bộ: chỉ hai hàm đọc security definer dưới gọi (như mig 944).
revoke execute on function app.enrollment_fits_class(uuid, text, uuid) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION app.enrollment_list(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'code_desc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.enrollment_read_scope();
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'status', '[]'::jsonb)));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_student uuid := nullif(p_filters ->> 'student_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_order uuid := nullif(p_filters ->> 'order_id', '')::uuid;
  v_off boolean := nullif(p_filters ->> 'schedule_off', '')::boolean; -- 784: lọc «Lệch lịch» (true: chỉ đang lệch; false: không lệch)
  -- E65: hình thức học (mã danh mục STUDY_MODE; chuỗi hoặc mảng) và «chưa có lớp» cho nhóm Group By.
  v_mode text[] := case jsonb_typeof(p_filters -> 'delivery_mode_code') when 'array' then array(select jsonb_array_elements_text(p_filters -> 'delivery_mode_code'))
                        when 'string' then array[p_filters ->> 'delivery_mode_code'] else array[]::text[] end;
  v_no_class boolean := coalesce((p_filters ->> 'no_class')::boolean, false);
  v_fits uuid := nullif(p_filters ->> 'fits_class_id', '')::uuid; -- 957: chỉ ghi danh hợp với lớp này (Xếp thêm, Soi UX LOP-03)
  v_result jsonb;
begin
  -- Luật phạm vi: không phải toàn hệ thống thì chỉ thấy cơ sở của mình.
  with f as not materialized (
    select e.*, st.full_name as student_name, st.code as student_code,
           (select ec.class_id from app.enrollment_class ec where ec.enrollment_id = e.id and ec.end_date is null limit 1) as cur_class_id,
           -- 784: lý do lệch lịch của dòng xếp lớp đang mở (null: không lệch hoặc đã gỡ cờ), cờ lưu sẵn ở mig 781.
           (select ec.schedule_off_reason from app.enrollment_class ec where ec.enrollment_id = e.id and ec.end_date is null
               and ec.schedule_off_at is not null and ec.schedule_off_resolved_at is null limit 1) as off_reason
      from app.enrollment e
      join app.student st on st.id = e.student_id
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and e.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and e.branch_id = any (v_my_branches)))
       and (v_branch is null or e.branch_id = v_branch)
       and (cardinality(v_status) = 0 or e.status_code = any (v_status))
       and (cardinality(v_mode) = 0 or e.delivery_mode_code = any (v_mode))
       and (v_student is null or e.student_id = v_student)
       and (v_parent is null or e.parent_id = v_parent)
       and (v_order is null or e.order_id = v_order)
       and (v_q is null or e.search_text like '%' || v_q || '%' or app.fold_text(st.full_name) like '%' || v_q || '%')
       -- 957: Luật R-GD-06 như hộp Xếp lớp: có gói thì đúng môn, khối của gói; không gói (nạp đầu kỳ) thì đúng môn của ghi danh.
       and (v_fits is null or app.enrollment_fits_class(e.package_id, e.subject_code, v_fits))
  ), g as not materialized (
    select f.*, coalesce((select sum(l.hours) from app.hour_ledger l where l.enrollment_id = f.id), 0)::numeric(6, 2) as remaining_hours
      from f where (v_class is null or f.cur_class_id = v_class) and (not v_no_class or f.cur_class_id is null)
         and (v_off is null or v_off = (f.off_reason is not null))
  ), page as (
    select o.* from (
      select g.*, row_number() over (
        order by case p_sort when 'code_asc' then g.code end asc, case p_sort when 'student_asc' then g.student_name end asc,
                 case p_sort when 'student_desc' then g.student_name end desc, case p_sort when 'remaining_asc' then g.remaining_hours end asc,
                 case p_sort when 'remaining_desc' then g.remaining_hours end desc, g.code desc) as ord
        from g) o
     order by o.ord limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from g),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'student_id', p.student_id, 'student_name', p.student_name, 'student_code', p.student_code,
             'package_code', pk.code, 'package_name', pk.name, 'delivery_mode_code', p.delivery_mode_code, 'delivery_mode_name', dm.name,
             'class_id', p.cur_class_id, 'class_code', cl.code,
             'granted_hours', (select coalesce(sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = p.id and l.entry_type in ('CAP_MUA', 'CAP_TANG', 'DAU_KY')),
             'used_hours', (select coalesce(-sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = p.id and l.entry_type = 'TRU_BUOI'),
             'remaining_hours', p.remaining_hours, 'status_code', p.status_code, 'status_name', sn.name,
             'schedule_off', p.off_reason is not null, 'schedule_off_reason', p.off_reason)
             order by p.ord), '[]'::jsonb))
    into v_result
    from page p
    left join app.sales_package pk on pk.id = p.package_id
    left join app.catalog_item dm on dm.catalog_code = 'STUDY_MODE' and dm.code = p.delivery_mode_code
    left join app.class cl on cl.id = p.cur_class_id
    left join app.catalog_item sn on sn.catalog_code = p.status_catalog and sn.code = p.status_code;
  return v_result;
end;
$function$;


CREATE OR REPLACE FUNCTION app.enrollment_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.enrollment_read_scope();
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'status', '[]'::jsonb)));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_student uuid := nullif(p_filters ->> 'student_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_order uuid := nullif(p_filters ->> 'order_id', '')::uuid;
  v_off boolean := nullif(p_filters ->> 'schedule_off', '')::boolean; -- 784: lọc «Lệch lịch» (true: chỉ đang lệch; false: không lệch)
  v_mode text[] := case jsonb_typeof(p_filters -> 'delivery_mode_code') when 'array' then array(select jsonb_array_elements_text(p_filters -> 'delivery_mode_code'))
                        when 'string' then array[p_filters ->> 'delivery_mode_code'] else array[]::text[] end;
  v_no_class boolean := coalesce((p_filters ->> 'no_class')::boolean, false);
  v_fits uuid := nullif(p_filters ->> 'fits_class_id', '')::uuid; -- 957: chỉ ghi danh hợp với lớp này (Xếp thêm, Soi UX LOP-03)
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật Đ35: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('mode', 'class', 'status'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (hình thức học, lớp, tình trạng).');
  end if;
  with f as not materialized (
    select e.*,
           (select ec.class_id from app.enrollment_class ec where ec.enrollment_id = e.id and ec.end_date is null limit 1) as cur_class_id,
           -- 784: lý do lệch lịch của dòng xếp lớp đang mở (null: không lệch hoặc đã gỡ cờ), cờ lưu sẵn ở mig 781.
           (select ec.schedule_off_reason from app.enrollment_class ec where ec.enrollment_id = e.id and ec.end_date is null
               and ec.schedule_off_at is not null and ec.schedule_off_resolved_at is null limit 1) as off_reason
      from app.enrollment e
      join app.student st on st.id = e.student_id
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and e.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and e.branch_id = any (v_my_branches)))
       and (v_branch is null or e.branch_id = v_branch)
       and (cardinality(v_status) = 0 or e.status_code = any (v_status))
       and (cardinality(v_mode) = 0 or e.delivery_mode_code = any (v_mode))
       and (v_student is null or e.student_id = v_student)
       and (v_parent is null or e.parent_id = v_parent)
       and (v_order is null or e.order_id = v_order)
       and (v_q is null or e.search_text like '%' || v_q || '%' or app.fold_text(st.full_name) like '%' || v_q || '%')
       -- 957: Luật R-GD-06 như hộp Xếp lớp: có gói thì đúng môn, khối của gói; không gói (nạp đầu kỳ) thì đúng môn của ghi danh.
       and (v_fits is null or app.enrollment_fits_class(e.package_id, e.subject_code, v_fits))
  ), g as not materialized (
    select f.* from f where (v_class is null or f.cur_class_id = v_class) and (not v_no_class or f.cur_class_id is null)
         and (v_off is null or v_off = (f.off_reason is not null))
  ), keyed as (
    select case v_f1 when 'mode' then g.delivery_mode_code when 'class' then g.cur_class_id::text when 'status' then g.status_code end as k1,
           case v_f2 when 'mode' then g.delivery_mode_code when 'class' then g.cur_class_id::text when 'status' then g.status_code end as k2
      from g
  ), grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.enrollment_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.enrollment_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

