-- Migration 1010 (Code D, 23/12/2026; Soi UX Đào tạo dòng 11): danh sách Lớp (LOP-01) sắp xếp được theo Môn, Cơ sở, Sĩ số, Khai giảng
-- (tăng và giảm) ngoài Mã lớp. Sắp ở máy chủ trên toàn bộ dòng đã lọc, rồi mới phân trang.
-- app.list_classes: chép bản 865 (mới nhất trên main), chỉ đổi phần sắp xếp (CTE s, page, thứ tự gộp dòng). Các giá trị p_sort cũ giữ nguyên nghĩa.
-- Sĩ số chỉ tính khi sắp theo Sĩ số. Không SQL động. Không thêm chỉ mục (sắp trên tập đã lọc theo phạm vi, vài trăm lớp mỗi cơ sở).

CREATE OR REPLACE FUNCTION app.list_classes(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'code_asc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('CLASS', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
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
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and c.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and c.branch_id = any (v_my_branches)))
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
  ), s as (
    -- 1010 (Soi UX Đào tạo dòng 11): sắp theo Môn, Cơ sở, Sĩ số ở máy chủ (thêm vào Mã lớp, Khai giảng). Giá trị sắp tính sau khi lọc.
    select g.*,
           (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = g.subject_code) as sort_subject,
           (select b2.code from app.branch b2 where b2.id = g.branch_id) as sort_branch,
           case when p_sort in ('size_asc', 'size_desc') then
             (select count(*) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
               where ec.class_id = g.id and ec.end_date is null and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')) end as sort_size
      from g
  ), page as (
    -- Code F 03:59: giá trị trống luôn xuống cuối, cả khi sắp giảm (start_date của lớp là not null; còn tên môn có thể trống).
    select s.*, row_number() over (
             order by case when p_sort = 'code_desc' then s.code end desc nulls last,
                      case when p_sort = 'start_desc' then s.start_date end desc nulls last,
                      case when p_sort = 'start_asc' then s.start_date end asc nulls last,
                      case when p_sort = 'subject_asc' then s.sort_subject end asc nulls last,
                      case when p_sort = 'subject_desc' then s.sort_subject end desc nulls last,
                      case when p_sort = 'branch_asc' then s.sort_branch end asc nulls last,
                      case when p_sort = 'branch_desc' then s.sort_branch end desc nulls last,
                      case when p_sort = 'size_asc' then s.sort_size end asc nulls last,
                      case when p_sort = 'size_desc' then s.sort_size end desc nulls last,
                      s.code) as ord
      from s
     order by ord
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
             order by p.ord), '[]'::jsonb))
    into v_result
    from page p join app.branch b on b.id = p.branch_id;
  return v_result;
end;
$function$;

