-- Migration 784 (Code D, 02/12/2026, thẻ D2 phần ĐỌC, Chat cấp số 05:22, rủi ro CAO vì đổi hàm đọc danh sách ghi danh).
-- Cờ «Lệch lịch» (mig 781) hiện ra ở màn ĐỌC. Chỉ create or replace các hàm đọc, KHÔNG đổi bảng, dữ liệu, quyền (revoke/grant giữ nguyên).
-- Thân hàm chép nguyên bản mới nhất, chỉ thêm đoạn ghi «784»:
--   app.enrollment_list (bản 772): bộ lọc p_filters.schedule_off (true/false); mỗi dòng trả schedule_off (boolean) và schedule_off_reason.
--   app.enrollment_group_counts (bản 772): cùng bộ lọc schedule_off, để mở nhóm lá ra đúng số dòng.
--   app.list_classes (bản 775): bộ lọc schedule_off (lớp có/không có em đang lệch); mỗi dòng trả schedule_off_count.
--   app.class_group_counts (bản 775): cùng bộ lọc schedule_off.
-- Quyền xem và phạm vi cơ sở như hàm cũ (app.enrollment_read_scope; app.permission_scope('CLASS', 'XEM')), không đổi.
-- Chỉ mục: lọc lớp dùng enrollment_class_schedule_off_idx (class_id) đã có ở mig 781; cờ ở ghi danh đọc qua chỉ mục enrollment_id của enrollment_class.

create or replace function app.enrollment_list(
  p_filters jsonb default '{}'::jsonb, p_sort text default 'code_desc', p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.enrollment_read_scope();
  v_my_branch uuid := app.current_branch_id();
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
     where (v_scope = 'TOAN_HE_THONG' or e.branch_id = v_my_branch)
       and (v_branch is null or e.branch_id = v_branch)
       and (cardinality(v_status) = 0 or e.status_code = any (v_status))
       and (cardinality(v_mode) = 0 or e.delivery_mode_code = any (v_mode))
       and (v_student is null or e.student_id = v_student)
       and (v_parent is null or e.parent_id = v_parent)
       and (v_order is null or e.order_id = v_order)
       and (v_q is null or e.search_text like '%' || v_q || '%' or app.fold_text(st.full_name) like '%' || v_q || '%')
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
$$;

create or replace function app.enrollment_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.enrollment_read_scope();
  v_my_branch uuid := app.current_branch_id();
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
     where (v_scope = 'TOAN_HE_THONG' or e.branch_id = v_my_branch)
       and (v_branch is null or e.branch_id = v_branch)
       and (cardinality(v_status) = 0 or e.status_code = any (v_status))
       and (cardinality(v_mode) = 0 or e.delivery_mode_code = any (v_mode))
       and (v_student is null or e.student_id = v_student)
       and (v_parent is null or e.parent_id = v_parent)
       and (v_order is null or e.order_id = v_order)
       and (v_q is null or e.search_text like '%' || v_q || '%' or app.fold_text(st.full_name) like '%' || v_q || '%')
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
$$;

create or replace function app.list_classes(p_filters jsonb default '{}'::jsonb, p_sort text default 'code_asc',
                                            p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('CLASS', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_operating text[] := array(select jsonb_array_elements_text(p_filters -> 'operating'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_subject text := nullif(p_filters ->> 'subject_code', '');
  v_grade text := nullif(p_filters ->> 'grade_code', '');
  v_type text := nullif(p_filters ->> 'class_type_code', '');
  v_org text := nullif(p_filters ->> 'org_code', ''); -- 775
  v_off boolean := nullif(p_filters ->> 'schedule_off', '')::boolean; -- 784: lọc «Có em lệch lịch» (true) hoặc không (false)
  v_search text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp học.');
  end if;
  -- 775: hình thức tổ chức chỉ nhận CHUNG hoặc RIENG.
  if v_org is not null and v_org not in ('CHUNG', 'RIENG') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Hình thức tổ chức không hợp lệ.');
  end if;
  with f as not materialized (
    select c.*, app.class_operating_status(c.id) as operating_status
      from app.class c
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and c.branch_id = v_my_branch)
            or (v_scope = 'DUOC_PHAN_CONG' and app.is_assigned_to_class(c.id)))
       and (cardinality(v_status) = 0 or c.status_code = any (v_status))
       and (v_branch is null or c.branch_id = v_branch)
       and (v_subject is null or c.subject_code = v_subject)
       and (v_grade is null or c.grade_code = v_grade)
       -- 775: «Phân loại» Cơ bản/Nâng cao khớp cả lớp riêng cùng cấp (private_type_code, mig 771); giá trị cũ LR vẫn lọc mọi lớp riêng
       -- (Favorites đã lưu không gãy); LR_CHUA_CAP là nhóm lá «lớp riêng chưa có cấp». «Hình thức tổ chức»: CHUNG là lớp không phải LR, RIENG là lớp LR.
       and (v_type is null or coalesce(c.private_type_code, c.class_type_code) = v_type or (v_type = 'LR' and c.class_type_code = 'LR')
            or (v_type = 'LR_CHUA_CAP' and c.class_type_code = 'LR' and c.private_type_code is null))
       and (v_org is null or (c.class_type_code = 'LR') = (v_org = 'RIENG'))
       -- 784: có ít nhất một dòng xếp lớp đang mở bị cờ «Lệch lịch» (mig 781), dùng enrollment_class_schedule_off_idx (class_id).
       and (v_off is null or v_off = exists (select from app.enrollment_class ec where ec.class_id = c.id and ec.end_date is null
                                                and ec.schedule_off_at is not null and ec.schedule_off_resolved_at is null))
       and (v_search is null or c.search_text like '%' || v_search || '%')
  ), g as (
    select * from f where cardinality(v_operating) = 0 or f.operating_status = any (v_operating)
  ), page as (
    select * from g
     order by case when p_sort = 'code_desc' then g.code end desc,
              case when p_sort = 'start_desc' then g.start_date end desc,
              g.code
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from g),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'legacy_ref', p.legacy_ref,
             'branch_id', p.branch_id, 'branch_code', b.code,
             'subject_code', p.subject_code, 'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = p.subject_code),
             'grade_code', p.grade_code,
             'class_type_code', p.class_type_code, 'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = p.class_type_code),
             -- 775: phân loại Cơ bản/Nâng cao của lớp riêng (mig 771).
             'private_type_code', p.private_type_code,
             'private_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = p.private_type_code),
             'level_code', p.level_code, 'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = p.level_code),
             'status_code', p.status_code, 'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_STATUS' and ci.code = p.status_code),
             'operating_status', p.operating_status,
             'max_students', p.max_students,
             'enrolled', (select count(*) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                           where ec.class_id = p.id and ec.end_date is null and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')),
             'seats_left', app.class_seats_left(p.id),
             -- 784: số em đang lệch lịch ở lớp (cột «Em lệch lịch»).
             'schedule_off_count', (select count(*) from app.enrollment_class ec where ec.class_id = p.id and ec.end_date is null
                                       and ec.schedule_off_at is not null and ec.schedule_off_resolved_at is null),
             'start_date', p.start_date, 'expected_end_date', p.expected_end_date, 'total_sessions', p.total_sessions,
             'group_name', (select cg.display_name from app.class_group cg where cg.id = p.group_id),
             -- Lịch học và giáo viên theo khung giờ đang dùng (khung LOP-01: cột Lịch học, Giáo viên).
             'schedule', coalesce((select jsonb_agg(jsonb_build_object('weekday', sl.weekday, 'start_time', sl.start_time, 'end_time', sl.end_time,
                                                                         'teacher_name', app.staff_display_name(sl.teacher_id), 'room_name', (select r.name from app.room r where r.id = sl.room_id)) order by sl.weekday, sl.start_time)
                                     from app.class_slot sl where sl.class_id = p.id and sl.is_active), '[]'::jsonb),
             'teacher_names', (select string_agg(distinct app.staff_display_name(sl.teacher_id), ', ') from app.class_slot sl
                                where sl.class_id = p.id and sl.is_active and sl.teacher_id is not null))
             order by case when p_sort = 'code_desc' then p.code end desc, case when p_sort = 'start_desc' then p.start_date end desc, p.code), '[]'::jsonb))
    into v_result
    from page p join app.branch b on b.id = p.branch_id;
  return v_result;
end;
$$;

create or replace function app.class_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('CLASS', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_operating text[] := array(select jsonb_array_elements_text(p_filters -> 'operating'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_subject text := nullif(p_filters ->> 'subject_code', '');
  v_grade text := nullif(p_filters ->> 'grade_code', '');
  v_type text := nullif(p_filters ->> 'class_type_code', '');
  v_org text := nullif(p_filters ->> 'org_code', ''); -- 775
  v_off boolean := nullif(p_filters ->> 'schedule_off', '')::boolean; -- 784: lọc «Có em lệch lịch» (true) hoặc không (false)
  v_search text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp học.');
  end if;
  -- 775: hình thức tổ chức chỉ nhận CHUNG hoặc RIENG.
  if v_org is not null and v_org not in ('CHUNG', 'RIENG') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Hình thức tổ chức không hợp lệ.');
  end if;
  -- Luật: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau (Group By K1_nhom).
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('subject', 'grade', 'type', 'branch', 'status', 'operating'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (môn, khối, phân loại, cơ sở, tình trạng duyệt, vận hành).');
  end if;
  with f as not materialized (
    select c.*, app.class_operating_status(c.id) as operating_status
      from app.class c
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and c.branch_id = v_my_branch)
            or (v_scope = 'DUOC_PHAN_CONG' and app.is_assigned_to_class(c.id)))
       and (cardinality(v_status) = 0 or c.status_code = any (v_status))
       and (v_branch is null or c.branch_id = v_branch)
       and (v_subject is null or c.subject_code = v_subject)
       and (v_grade is null or c.grade_code = v_grade)
       -- 775: «Phân loại» Cơ bản/Nâng cao khớp cả lớp riêng cùng cấp (private_type_code, mig 771); giá trị cũ LR vẫn lọc mọi lớp riêng
       -- (Favorites đã lưu không gãy); LR_CHUA_CAP là nhóm lá «lớp riêng chưa có cấp». «Hình thức tổ chức»: CHUNG là lớp không phải LR, RIENG là lớp LR.
       and (v_type is null or coalesce(c.private_type_code, c.class_type_code) = v_type or (v_type = 'LR' and c.class_type_code = 'LR')
            or (v_type = 'LR_CHUA_CAP' and c.class_type_code = 'LR' and c.private_type_code is null))
       and (v_org is null or (c.class_type_code = 'LR') = (v_org = 'RIENG'))
       -- 784: có ít nhất một dòng xếp lớp đang mở bị cờ «Lệch lịch» (mig 781), dùng enrollment_class_schedule_off_idx (class_id).
       and (v_off is null or v_off = exists (select from app.enrollment_class ec where ec.class_id = c.id and ec.end_date is null
                                                and ec.schedule_off_at is not null and ec.schedule_off_resolved_at is null))
       and (v_search is null or c.search_text like '%' || v_search || '%')
  ), g as (
    select * from f where cardinality(v_operating) = 0 or f.operating_status = any (v_operating)
  ), keyed as (
    -- 775: nhóm «Phân loại» theo cấp thật: lớp riêng vào Cơ bản/Nâng cao; lớp riêng chưa có cấp ở nhóm riêng LR_CHUA_CAP (mở nhóm lọc đúng
    -- khoá này, không dùng lại giá trị cũ LR vốn khớp mọi lớp riêng).
    select case v_f1 when 'subject' then g.subject_code when 'grade' then g.grade_code when 'type' then case when g.class_type_code = 'LR' and g.private_type_code is null then 'LR_CHUA_CAP' else coalesce(g.private_type_code, g.class_type_code) end
                     when 'branch' then g.branch_id::text when 'status' then g.status_code when 'operating' then g.operating_status end as k1,
           case v_f2 when 'subject' then g.subject_code when 'grade' then g.grade_code when 'type' then case when g.class_type_code = 'LR' and g.private_type_code is null then 'LR_CHUA_CAP' else coalesce(g.private_type_code, g.class_type_code) end
                     when 'branch' then g.branch_id::text when 'status' then g.status_code when 'operating' then g.operating_status end as k2
      from g
  ), grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             -- 775: nhãn nhóm lớp riêng chưa có cấp (khoá không có trong danh mục).
             'k1', coalesce(x.k1, ''),
             'l1', case when v_f1 = 'type' and x.k1 = 'LR_CHUA_CAP' then 'Lớp riêng chưa chọn Cơ bản/Nâng cao' else app.class_group_label(v_f1, x.k1) end,
             'k2', case when v_f2 is null then null else coalesce(x.k2, '') end,
             'l2', case when v_f2 is null then null
                        when v_f2 = 'type' and x.k2 = 'LR_CHUA_CAP' then 'Lớp riêng chưa chọn Cơ bản/Nâng cao'
                        else app.class_group_label(v_f2, x.k2) end,
             'count', x.n) order by x.k1 nulls first, x.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped x;
  return v_result;
end;
$$;
