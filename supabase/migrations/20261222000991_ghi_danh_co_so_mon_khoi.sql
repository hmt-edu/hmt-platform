-- Migration 991 (Code E, 22/12/2026, Chat cấp số 23:31; Soi UX Đào tạo dòng 39 GD-01, mức Cao; rủi ro CAO vì đổi hàm đọc danh sách ghi danh).
-- Danh sách Ghi danh chưa tách được theo cơ sở, môn, khối (UX-F03). Nay:
--   * enrollment_list: trả thêm branch_id, branch_code, subject_code, subject_name, grade_code, grade_name; p_filters nhận subject_code[], grade_code[].
--   * enrollment_group_counts: nhóm thêm theo 'branch', 'subject', 'grade'.
--   * enrollment_group_label: nhãn cho ba trường nhóm mới.
-- Khối của một ghi danh = khối của lớp đang xếp (Chat chọn (a) 23:44 22/12): ghi danh không có cột khối, gói có khoảng khối;
-- chưa có lớp thì khối trống (nhóm «Chưa có», lọc Khối không khớp).
-- Thân hàm chép nguyên bản đang chạy, chỉ thêm các dòng ghi «991»: enrollment_list chép bản 980 (#1677: giờ tặng, ngày vào lớp,
-- hết giờ dự kiến; Ra soát 02:18 23/12, để không mất ba cột của 980), enrollment_group_counts chép bản 957. Quyền, phạm vi cơ sở không đổi.
-- Chỉ mục: không thêm. Khối đọc một dòng app.enrollment_class đang mở theo chỉ mục sẵn có (enrollment_id, như cur_class_id) rồi
-- app.class theo khoá chính; môn so trên app.enrollment đã lọc phạm vi; nhãn đọc app.catalog_item, app.branch theo khoá.

select set_config('hmt.migration', 'on', false);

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
  -- 991: lọc Môn (mã danh mục SUBJECT của ghi danh) và Khối (khối của lớp đang xếp, Chat chọn (a) 23:44 22/12).
  v_subject text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'subject_code', '[]'::jsonb)));
  v_grade text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'grade_code', '[]'::jsonb)));
  v_result jsonb;
begin
  -- Luật phạm vi: không phải toàn hệ thống thì chỉ thấy cơ sở của mình.
  with f as not materialized (
    select e.*, st.full_name as student_name, st.code as student_code,
           (select ec.class_id from app.enrollment_class ec where ec.enrollment_id = e.id and ec.end_date is null limit 1) as cur_class_id,
           -- 991: khối của lớp đang xếp (chưa có lớp thì null, nhóm «Chưa có»).
           (select cl.grade_code from app.enrollment_class ec join app.class cl on cl.id = ec.class_id
             where ec.enrollment_id = e.id and ec.end_date is null limit 1) as cur_grade_code,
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
       -- 991: Luật lọc Môn: mã môn của ghi danh nằm trong danh sách chọn.
       and (cardinality(v_subject) = 0 or e.subject_code = any (v_subject))
  ), g as not materialized (
    select f.*, coalesce((select sum(l.hours) from app.hour_ledger l where l.enrollment_id = f.id), 0)::numeric(6, 2) as remaining_hours
      from f where (v_class is null or f.cur_class_id = v_class) and (not v_no_class or f.cur_class_id is null)
         and (v_off is null or v_off = (f.off_reason is not null))
         -- 991: Luật lọc Khối: khối của lớp đang xếp nằm trong danh sách chọn (chưa có lớp thì không khớp).
         and (cardinality(v_grade) = 0 or f.cur_grade_code = any (v_grade))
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
             -- 980 (Soi UX GD-01 dòng 40): giờ tặng, ngày vào lớp hiện tại, hết giờ dự kiến; chỉ tính cho dòng của trang.
             'gifted_hours', (select coalesce(sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = p.id and l.entry_type = 'CAP_TANG'),
             'class_start_date', (select ec.start_date from app.enrollment_class ec where ec.enrollment_id = p.id and ec.end_date is null order by ec.start_date desc limit 1),
             'expected_end', app.enrollment_projected_end(p.id),
             'remaining_hours', p.remaining_hours, 'status_code', p.status_code, 'status_name', sn.name,
             'schedule_off', p.off_reason is not null, 'schedule_off_reason', p.off_reason,
             -- 991: cột Cơ sở, Môn, Khối (khối của lớp đang xếp).
             'branch_id', p.branch_id, 'branch_code', br.code, 'subject_code', p.subject_code, 'subject_name', sj.name,
             'grade_code', p.cur_grade_code, 'grade_name', gr.name)
             order by p.ord), '[]'::jsonb))
    into v_result
    from page p
    left join app.sales_package pk on pk.id = p.package_id
    left join app.catalog_item dm on dm.catalog_code = 'STUDY_MODE' and dm.code = p.delivery_mode_code
    left join app.class cl on cl.id = p.cur_class_id
    left join app.catalog_item sn on sn.catalog_code = p.status_catalog and sn.code = p.status_code
    left join app.branch br on br.id = p.branch_id
    left join app.catalog_item sj on sj.catalog_code = 'SUBJECT' and sj.code = p.subject_code
    left join app.catalog_item gr on gr.catalog_code = 'GRADE' and gr.code = p.cur_grade_code;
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
  -- 991: lọc Môn (mã danh mục SUBJECT của ghi danh) và Khối (khối của lớp đang xếp, Chat chọn (a) 23:44 22/12).
  v_subject text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'subject_code', '[]'::jsonb)));
  v_grade text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'grade_code', '[]'::jsonb)));
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật Đ35: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('mode', 'class', 'status', 'branch', 'subject', 'grade')) -- 991: thêm Cơ sở, Môn, Khối
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (hình thức học, lớp, tình trạng, cơ sở, môn, khối).');
  end if;
  with f as not materialized (
    select e.*,
           (select ec.class_id from app.enrollment_class ec where ec.enrollment_id = e.id and ec.end_date is null limit 1) as cur_class_id,
           -- 991: khối của lớp đang xếp (chưa có lớp thì null, nhóm «Chưa có»).
           (select cl.grade_code from app.enrollment_class ec join app.class cl on cl.id = ec.class_id
             where ec.enrollment_id = e.id and ec.end_date is null limit 1) as cur_grade_code,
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
       -- 991: Luật lọc Môn: mã môn của ghi danh nằm trong danh sách chọn.
       and (cardinality(v_subject) = 0 or e.subject_code = any (v_subject))
  ), g as not materialized (
    select f.* from f where (v_class is null or f.cur_class_id = v_class) and (not v_no_class or f.cur_class_id is null)
         and (v_off is null or v_off = (f.off_reason is not null))
         -- 991: Luật lọc Khối: khối của lớp đang xếp nằm trong danh sách chọn (chưa có lớp thì không khớp).
         and (cardinality(v_grade) = 0 or f.cur_grade_code = any (v_grade))
  ), keyed as (
    select case v_f1 when 'mode' then g.delivery_mode_code when 'class' then g.cur_class_id::text when 'status' then g.status_code
                     when 'branch' then g.branch_id::text when 'subject' then g.subject_code when 'grade' then g.cur_grade_code end as k1, -- 991
           case v_f2 when 'mode' then g.delivery_mode_code when 'class' then g.cur_class_id::text when 'status' then g.status_code
                     when 'branch' then g.branch_id::text when 'subject' then g.subject_code when 'grade' then g.cur_grade_code end as k2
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


-- Nhãn nhóm Group By của Ghi danh (bản 512 thêm ba trường 991). Hàm con nội bộ, không cấp quyền gọi thẳng.
create or replace function app.enrollment_group_label(p_field text, p_key text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when p_key is null then null
              when p_field = 'mode' then (select c.name from app.catalog_item c where c.catalog_code = 'STUDY_MODE' and c.code = p_key)
              when p_field = 'class' then (select cl.code from app.class cl where cl.id = p_key::uuid)
              when p_field = 'status' then (select c.name from app.catalog_item c where c.catalog_code = 'ENROLLMENT_STATUS' and c.code = p_key)
              -- 991: Cơ sở hiện bằng mã (như branchLabel), Môn, Khối bằng tên danh mục.
              when p_field = 'branch' then (select b.code from app.branch b where b.id = p_key::uuid)
              when p_field = 'subject' then (select c.name from app.catalog_item c where c.catalog_code = 'SUBJECT' and c.code = p_key)
              when p_field = 'grade' then (select c.name from app.catalog_item c where c.catalog_code = 'GRADE' and c.code = p_key)
         end;
$$;
revoke execute on function app.enrollment_group_label(text, text) from public, anon, authenticated;
