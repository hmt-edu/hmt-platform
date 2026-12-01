-- Migration 775 (Code C, 01/12/2026, Gói 2, Chat cấp số 20:08): màn ĐỌC lớp theo «lớp riêng cũng chia Cơ bản/Nâng cao» (mig 771, #1058).
-- Chỉ create or replace 3 hàm ĐỌC (quyền gọi giữ nguyên), không đổi bảng, dữ liệu, quyền. Thân hàm chép nguyên bản mới nhất, chỉ thêm đoạn ghi «775»:
--   app.list_classes (bản 307): trả private_type_code/name; lọc «Phân loại» CB/NC khớp cả lớp riêng cùng cấp (giá trị cũ LR vẫn lọc
--     lớp riêng); thêm lọc «Hình thức tổ chức» org_code = CHUNG | RIENG.
--   app.class_group_counts (bản 309): cùng bộ lọc với list_classes (mở nhóm lá ra đúng số lớp); nhóm «Phân loại» theo cấp thật,
--     lớp riêng chưa có cấp ở nhóm LR_CHUA_CAP (list_classes lọc được đúng khoá này).
--   app.teacher_class_overview (bản 766, giữ 'start_date', 'state'): trả private_type_name cho tên lớp cổng GV (R-GV-13: không thêm
--     SĐT, phụ huynh, tiền).
-- Lỗi mới: HMT_THAM_SO_SAI khi org_code lạ.
-- Chỉ mục: không thêm. Điều kiện mới là phép so trên cùng hàng app.class mà hai hàm đã quét (bộ lọc «Phân loại» cũ cũng không dùng chỉ mục).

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

CREATE OR REPLACE FUNCTION app.teacher_class_overview(p_class_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c app.class;
  v_hours integer;
  v_result jsonb;
begin
  select * into c from app.class where id = p_class_id;
  -- Luật R-GV-08: chỉ lớp được phân công cho người gọi (lớp không tồn tại cũng trả cùng một lỗi, không lộ lớp của người khác).
  if c.id is null or app.permission_scope('CLASS', 'XEM') is null or not app.is_assigned_to_class(c.id) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp này hoặc lớp không tồn tại.');
  end if;
  v_hours := app.get_setting_int('teacher_session_complete_hours', c.branch_id)::integer;
  select jsonb_build_object(
    'class', jsonb_build_object(
      'id', c.id, 'code', c.code, 'total_sessions', c.total_sessions, 'curriculum_ref', c.curriculum_ref,
      -- 766: ngày khai giảng và trạng thái lớp, cùng công thức với danh sách lớp (app.teacher_my_classes).
      'start_date', c.start_date,
      'state', case when c.status_code = 'DA_DONG' then 'DA_KET_THUC'
                    when c.start_date > (now() at time zone 'Asia/Ho_Chi_Minh')::date then 'CHUA_KHAI_GIANG' else 'DANG_HOC' end,
      'grade_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'GRADE' and ci.code = c.grade_code),
      'branch_name', (select b.name from app.branch b where b.id = c.branch_id),
      'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
      'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.class_type_code),
      'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = c.level_code),
      -- 775: lớp riêng có Cơ bản/Nâng cao (mig 771), để tên lớp cổng GV ghi đủ cấp.
      'private_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.private_type_code)),
    -- Luật R-GV-13: chỉ tên giáo viên, trợ giảng, phòng; không có thông tin phụ huynh.
    'slots', coalesce((select jsonb_agg(jsonb_build_object(
                'weekday', sl.weekday, 'start_time', sl.start_time, 'end_time', sl.end_time,
                'room_name', (select r.name from app.room r where r.id = sl.room_id),
                'teacher_name', app.staff_display_name(sl.teacher_id), 'assistant_name', app.staff_display_name(sl.assistant_id))
                order by sl.weekday, sl.start_time)
                from app.class_slot sl where sl.class_id = c.id and sl.is_active), '[]'::jsonb),
    -- Luật R-GV-13: học sinh chỉ gồm tên, mã, điểm danh, điểm tiêu chí.
    'students', coalesce((select jsonb_agg(jsonb_build_object(
                'student_id', st.id, 'student_code', st.code, 'full_name', st.full_name,
                'attendance_marked', (select count(*) from app.session_attendance sa
                                       where sa.class_id = c.id and sa.student_id = st.id and sa.is_active and sa.teacher_status_code is not null),
                'attendance_present', (select count(*) from app.session_attendance sa
                                        where sa.class_id = c.id and sa.student_id = st.id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')),
                -- Luật R-GV-02, R-GV-03, R-GV-04: chỉ điểm Đã đánh giá, tiêu chí đang bật, em có mặt; không làm tròn.
                'avg_score', (select avg(sc.score)::numeric
                                from app.session_review_score sc
                                join app.session_review_criterion rc on rc.id = sc.session_criterion_id
                                join app.session_attendance sa on sa.id = sc.attendance_id
                               where sa.class_id = c.id and sa.student_id = st.id and rc.enabled and sc.state = 'DA_DANH_GIA'
                                 and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')))
                order by st.full_name, st.id)
                from (select distinct e.student_id from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                       where ec.class_id = c.id and ec.end_date is null) x
                join app.student st on st.id = x.student_id), '[]'::jsonb),
    'sessions', coalesce((select jsonb_agg(jsonb_build_object(
                'id', y.id, 'session_no', y.session_no, 'session_date', y.session_date, 'start_time', y.start_time, 'end_time', y.end_time,
                'status_code', y.status_code, 'type_code', y.type_code,
                'type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = y.type_code),
                'deadline_at', y.deadline_at,
                -- Buổi DONE: null (không dùng updated_at). Chỉ buổi chưa Done mà quá hạn mới có nhãn.
                'timeliness', case when y.status_code in ('NHAP', 'DA_CHOT') and y.deadline_at < now() then 'TRE_HAN' else null end,
                'homework_text', (select sc2.homework_text from app.session_content sc2 where sc2.session_id = y.id))
                order by y.session_date desc, y.start_time desc)
                from (select s.*, app.session_ends_at(s.id) + make_interval(hours => v_hours) as deadline_at
                        from app.class_session s where s.class_id = c.id and s.status_code <> 'DA_THAY'
                       order by s.session_date desc, s.start_time desc limit 100) y), '[]'::jsonb)) -- allow-number: tối đa 100 buổi hiện trên màn lớp (như hồ sơ lớp)
    into v_result;
  return v_result;
end;
$function$;
