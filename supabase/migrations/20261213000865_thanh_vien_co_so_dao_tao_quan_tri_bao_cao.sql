-- Mig 865 (Code C, anh duyệt 13/12/2026): «Thành viên cơ sở» PR 5/5, nhóm Đào tạo (ghi danh, lớp, buổi, học sinh, ticket, Việc của tôi), Quản trị, Báo cáo,
-- và các hàm tìm «NGƯỜI của cơ sở» (người duyệt ticket, người thực hiện, người nhận việc, giáo viên trong buổi học).
-- Cách vá như mig 863, 864 (thân hàm lấy từ bản đang chạy bằng pg_get_functiondef): cơ sở chính + thành viên; một cơ sở giữ phép so bằng (giữ chỉ mục);
-- «khác cơ sở mình» thành app.in_my_branches; «người thuộc cơ sở» (user_account.branch_id = X) thành app.user_in_branch(người, X).
-- Báo cáo: phạm vi hẹp xem MỌI cơ sở của mình (chốt anh 13/12); chọn một cơ sở thì cơ sở đó phải thuộc mình.
-- Mặc định khi tạo mới, công tắc tính năng, cổng Giáo viên (cơ sở chính): giữ nguyên.
-- Số lượng hàm được kiểm trước và sau; lệch thì migration dừng (HMT_VA_LECH_SO_LUONG).

-- Kiểm trước: các hàm sắp vá chưa dùng cơ sở thành viên (đúng 59 hàm), lệch thì dừng.
do $$
declare v_n integer;
begin
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = any (array['absent_today_group_counts','absent_today_list','attendance_rows','class_group_counts','class_student_group_counts','enrollment_assign_options','enrollment_group_counts','enrollment_ledger','enrollment_list','enrollment_matching_classes','enrollment_queue','enrollment_record','enrollment_same_class_peers','expiring_enrollment_rows','get_class_record','get_student_record','list_class_form_options','list_class_students','list_classes','list_holiday_sessions','list_my_work','list_session_requests','list_students','lms_giveable_sessions','lms_list_assignments','record_ticket_counts','report_overview','report_teacher_late','report_teaching_hours','session_day_attendance','session_group_counts','session_list','session_pending_group_counts','session_pending_list','session_visible','snooze_work','student_group_counts','student_summary_base','teacher_class_tickets','teacher_create_ticket','teacher_reminders','teacher_ticket_list','teaching_hours_view','ticket_visible','week_sessions','work_absent_today','work_appointments','work_debts_overdue','work_renewals','work_sessions','work_tasks_to_execute','work_tests','work_tickets_overdue','list_ticket_assignees','list_upsale_assignees','user_can_at_branch','ticket_task_next_approver','user_can_execute_ticket_task','change_session_staff'])
     and p.prosrc !~ 'my_branch_ids|in_my_branches|user_in_branch|v_my_branches';
  if v_n <> 59 then -- allow-number: số hàm đã đếm khi dò, để kiểm vá đủ (không phải số nghiệp vụ)
    raise exception 'HMT_VA_LECH_SO_LUONG: % hàm chưa vá, cần 59', v_n;
  end if;
end $$;

-- app.absent_today_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.absent_today_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('ATTENDANCE', 'SUA');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; -- Luật R-HT-07: ngày theo giờ Việt Nam.
  v_now_local time := (now() at time zone 'Asia/Ho_Chi_Minh')::time;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_kind text := nullif(p_filters ->> 'kind', '');
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền ghi điểm danh vận hành.');
  end if;
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('status'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (tình trạng).');
  end if;
  with f as not materialized (
    select case when coalesce(sa.teacher_status_code, sa.ops_status_code) in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP') then 'VANG' else 'CHUA_DEN' end as kind
      from app.session_attendance sa
      join app.class_session s on s.id = sa.session_id
      join app.class c on c.id = s.class_id
      join app.student st on st.id = sa.student_id
     where s.session_date = v_today and s.status_code = 'DA_CHOT' and sa.is_active
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
       and (v_branch is null or s.branch_id = v_branch)
       and (v_q is null or app.fold_text(st.full_name) like '%' || v_q || '%' or app.fold_text(st.code) like '%' || v_q || '%' or c.search_text like '%' || v_q || '%')
       and (coalesce(sa.teacher_status_code, sa.ops_status_code) in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP')
            or (coalesce(sa.teacher_status_code, sa.ops_status_code) is null and s.start_time <= v_now_local))
  ), g as (
    select * from f where v_kind is null or f.kind = v_kind
  ), keyed as (
    select case v_f1 when 'status' then g.kind end as k1,
           case v_f2 when 'status' then g.kind end as k2
      from g
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', case g.k1 when 'VANG' then 'Vắng' when 'CHUA_DEN' then 'Chưa tới' else g.k1 end,
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else case g.k2 when 'VANG' then 'Vắng' when 'CHUA_DEN' then 'Chưa tới' else g.k2 end end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.absent_today_list(p_filters jsonb, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.absent_today_list(p_filters jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('ATTENDANCE', 'SUA');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; -- Luật R-HT-07: ngày theo giờ Việt Nam.
  v_now_local time := (now() at time zone 'Asia/Ho_Chi_Minh')::time;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_kind text := nullif(p_filters ->> 'kind', '');
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_result jsonb;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền ghi điểm danh vận hành.');
  end if;
  with f as not materialized (
    select sa.*, s.session_date, s.start_time, c.code as class_code, c.subject_catalog, c.subject_code, st.full_name as student_name,
           coalesce(sa.teacher_status_code, sa.ops_status_code) as effective_status_code,
           case when coalesce(sa.teacher_status_code, sa.ops_status_code) in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP') then 'VANG' else 'CHUA_DEN' end as kind
      from app.session_attendance sa
      join app.class_session s on s.id = sa.session_id
      join app.class c on c.id = s.class_id
      join app.student st on st.id = sa.student_id
     where s.session_date = v_today and s.status_code = 'DA_CHOT' and sa.is_active
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
       and (v_branch is null or s.branch_id = v_branch)
       and (v_q is null or app.fold_text(st.full_name) like '%' || v_q || '%' or app.fold_text(st.code) like '%' || v_q || '%' or c.search_text like '%' || v_q || '%')
       and (coalesce(sa.teacher_status_code, sa.ops_status_code) in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP')
            or (coalesce(sa.teacher_status_code, sa.ops_status_code) is null and s.start_time <= v_now_local))
  ), g as (
    select * from f where v_kind is null or f.kind = v_kind
  ), page as (
    select * from g order by g.start_time, g.student_name, g.id limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from g),
           'rows', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'session_id', p.session_id, 'student_id', p.student_id, 'student_name', p.student_name, 'class_code', p.class_code, 'subject_name', sub.name,
                      'session_date', p.session_date, 'start_time', to_char(p.start_time, 'HH24:MI'), 'kind', p.kind, 'ops_status_code', p.ops_status_code,
                      'effective_status_code', p.effective_status_code, 'contact_reason_code', p.contact_reason_code, 'contact_reason_name', rs.name, 'ops_note', p.ops_note)
                    order by p.start_time, p.student_name, p.id)
               from page p
               join app.catalog_item sub on sub.catalog_code = p.subject_catalog and sub.code = p.subject_code
               left join app.catalog_item rs on rs.catalog_code = p.contact_reason_catalog and rs.code = p.contact_reason_code), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$function$;

-- app.attendance_rows(p_from date, p_to date, p_branch uuid, p_all_branches boolean)
CREATE OR REPLACE FUNCTION app.attendance_rows(p_from date, p_to date, p_branch uuid, p_all_branches boolean)
 RETURNS TABLE(attendance_id uuid, session_id uuid, student_id uuid, branch_id uuid, class_id uuid, session_date date, start_time time without time zone, end_time time without time zone, session_no integer, session_status text, teacher_id uuid, room_id uuid, ops_status text, teacher_status text, effective text, contact_reason_catalog text, contact_reason_code text, ops_note text, needs_call boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select sa.id, s.id, sa.student_id, s.branch_id, s.class_id, s.session_date, s.start_time, s.end_time, s.session_no, s.status_code,
         s.teacher_id, s.room_id, sa.ops_status_code, sa.teacher_status_code, coalesce(sa.teacher_status_code, sa.ops_status_code),
         sa.contact_reason_catalog, sa.contact_reason_code, sa.ops_note,
         coalesce(coalesce(sa.teacher_status_code, sa.ops_status_code) in ('DI_MUON', 'VANG_CO_PHEP', 'VANG_KHONG_PHEP'),
                  (s.session_date + s.start_time) <= (now() at time zone 'Asia/Ho_Chi_Minh'))
    from app.class_session s
    join app.session_attendance sa on sa.session_id = s.id and sa.is_active
   where s.session_date between p_from and p_to and s.status_code in ('DA_CHOT', 'DONE')
     and (p_all_branches or app.in_my_branches(s.branch_id))
     and (p_branch is null or s.branch_id = p_branch)
$function$;

-- app.class_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.class_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('CLASS', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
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
$function$;

-- app.class_student_group_counts(p_class_id uuid, p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.class_student_group_counts(p_class_id uuid, p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('CLASS', 'XEM');
  c app.class;
  v_q text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_state text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'state', '[]'::jsonb)));
  v_delivery text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'delivery', '[]'::jsonb)));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  select * into c from app.class where id = p_class_id;
  -- Luật quyền (như list_class_students): không thấy lớp thì như không có.
  if c.id is null
     or v_scope is null
     or (v_scope = 'CO_SO' and not app.in_my_branches(c.branch_id))
     or (v_scope = 'DUOC_PHAN_CONG' and not app.is_assigned_to_class(c.id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp này hoặc lớp không tồn tại.');
  end if;
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('state', 'branch', 'delivery'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (tình trạng, cơ sở phụ trách, hình thức học).');
  end if;
  with g as (
    select ec.end_date, e.branch_id, e.delivery_mode_code, e.student_id, ec.id as ec_id, ec.start_date
      from app.enrollment_class ec
      join app.enrollment e on e.id = ec.enrollment_id
      join app.student st on st.id = e.student_id
     where ec.class_id = c.id
       and (v_q is null or app.fold_text(st.full_name || ' ' || st.code || ' ' || e.code) like '%' || v_q || '%')
       and (cardinality(v_state) = 0
            or ('DANG_HOC' = any (v_state) and ec.end_date is null)
            or ('DA_ROI' = any (v_state) and ec.end_date is not null))
       and (cardinality(v_delivery) = 0 or e.delivery_mode_code = any (v_delivery))
       and (v_branch is null or e.branch_id = v_branch)
  ), g1 as (
    -- A-23-13: cùng cách đếm với app.list_class_students: một dòng đang học mỗi em.
    select g.*, row_number() over (partition by g.student_id, (g.end_date is null) order by g.start_date, g.ec_id) as rn from g
  ), keyed as (
    select case v_f1 when 'state' then case when g1.end_date is null then 'DANG_HOC' else 'DA_ROI' end when 'branch' then g1.branch_id::text when 'delivery' then g1.delivery_mode_code end as k1,
           case v_f2 when 'state' then case when g1.end_date is null then 'DANG_HOC' else 'DA_ROI' end when 'branch' then g1.branch_id::text when 'delivery' then g1.delivery_mode_code end as k2
      from g1 where g1.end_date is not null or g1.rn = 1
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.class_student_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.class_student_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.enrollment_assign_options(p_enrollment_id uuid)
CREATE OR REPLACE FUNCTION app.enrollment_assign_options(p_enrollment_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('ENROLLMENT', 'SUA');
  e app.enrollment;
  v_siblings jsonb;
  v_groups jsonb := '[]'::jsonb;
  v_pairs jsonb;
  g record;
  s record;
  v_pick jsonb;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xếp lớp.');
  end if;
  select * into e from app.enrollment where id = p_enrollment_id;
  if e.id is null or (v_scope = 'CO_SO' and not app.in_my_branches(e.branch_id)) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'code', x.code, 'package_id', x.package_id, 'package_code', pk.code, 'package_name', pk.name,
           'delivery_mode_code', x.delivery_mode_code) order by x.created_at, x.code), '[]'::jsonb) into v_siblings
    from app.enrollment x left join app.sales_package pk on pk.id = x.package_id
   where x.student_id = e.student_id and x.branch_id = e.branch_id and x.status_code = 'CHO_XEP_LOP';

  -- Nhóm lớp: với từng nhóm, mỗi ghi danh chờ chọn lớp phù hợp đầu tiên thuộc nhóm.
  for g in select distinct c ->> 'group_id' as group_id, c ->> 'group_name' as group_name
             from app.enrollment x
             cross join lateral jsonb_array_elements(app.enrollment_matching_classes(x.package_id, x.branch_id, x.student_id)) c
            where x.student_id = e.student_id and x.branch_id = e.branch_id and x.status_code = 'CHO_XEP_LOP' and x.package_id is not null
              and c ->> 'group_id' is not null
            order by group_name, group_id
  loop
    v_pairs := '[]'::jsonb;
    for s in select x.id, x.code, x.package_id, x.package_id is not null as has_pkg from app.enrollment x
              where x.student_id = e.student_id and x.branch_id = e.branch_id and x.status_code = 'CHO_XEP_LOP' order by x.created_at, x.code loop
      select c into v_pick from jsonb_array_elements(app.enrollment_matching_classes(s.package_id, e.branch_id, e.student_id)) c
       where c ->> 'group_id' = g.group_id and (c ->> 'clash_sessions')::integer = 0 limit 1;
      if v_pick is not null then
        v_pairs := v_pairs || jsonb_build_array(jsonb_build_object('enrollment_id', s.id, 'enrollment_code', s.code, 'class', v_pick));
      end if;
    end loop;
    if jsonb_array_length(v_pairs) > 0 then
      v_groups := v_groups || jsonb_build_array(jsonb_build_object('group_id', g.group_id, 'group_name', g.group_name, 'pairs', v_pairs));
    end if;
  end loop;

  return jsonb_build_object(
    'enrollment', jsonb_build_object('id', e.id, 'code', e.code, 'status_code', e.status_code, 'student_id', e.student_id,
                    'student_name', (select full_name from app.student where id = e.student_id), 'package_id', e.package_id,
                    'delivery_mode_code', e.delivery_mode_code),
    'siblings', v_siblings,
    -- GD-03 (canvas GD03_nhac_mem): nhắc mềm, KHÔNG chặn: em chỉ có ghi danh một trong hai môn Đại, Hình (Toán 7+) mà chưa có môn kia.
    'sibling_hint', (select jsonb_build_object('have_subject_code', e.subject_code, 'missing_subject_code', m.code,
                                               'have_subject_name', hv.name, 'missing_subject_name', m.name)
                       from (select case e.subject_code when 'DAI' then 'HINH' when 'HINH' then 'DAI' end as code) o
                       join app.catalog_item m on m.catalog_code = 'SUBJECT' and m.code = o.code
                       join app.catalog_item hv on hv.catalog_code = 'SUBJECT' and hv.code = e.subject_code
                      where o.code is not null
                        and not exists (select from app.enrollment x
                                         where x.student_id = e.student_id and x.branch_id = e.branch_id and x.id <> e.id and x.subject_code = o.code
                                           and x.status_code not in ('DUNG', 'HOAN_PHI', 'CHUYEN_LOP', 'HOAN_THANH'))),
    -- G20 (anh OK 23/11): mỗi lớp thêm `same_class_enrollments`: mã các ghi danh KHÁC của chính em đang còn trong lớp đó (Đã xếp lớp, Đang học). Giao diện chỉ NHẮC, không chặn (R-GIO-04: một em hai ghi danh cùng lớp vẫn hợp lệ).
    'classes', case when e.package_id is null then '[]'::jsonb else
      (select coalesce(jsonb_agg(c || jsonb_build_object('same_class_enrollments', coalesce((
                select jsonb_agg(x.code order by x.code)
                  from app.enrollment_class ec join app.enrollment x on x.id = ec.enrollment_id
                 where ec.class_id = (c ->> 'id')::uuid and ec.end_date is null and x.student_id = e.student_id and x.id <> e.id
                   and x.status_code in ('DA_XEP_LOP', 'DANG_HOC')), '[]'::jsonb)) order by ord), '[]'::jsonb)
         from jsonb_array_elements(app.enrollment_matching_classes(e.package_id, e.branch_id, e.student_id)) with ordinality as t (c, ord)) end,
    'groups', v_groups);
end;
$function$;

-- app.enrollment_group_counts(p_filters jsonb, p_fields text[])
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

-- app.enrollment_ledger(p_id uuid, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.enrollment_ledger(p_id uuid, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.enrollment_read_scope();
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  e app.enrollment;
  v_result jsonb;
begin
  select * into e from app.enrollment where id = p_id;
  if e.id is null or (v_scope = 'CO_SO' and not app.in_my_branches(e.branch_id)) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  with run as (
    select l.*, sum(l.hours) over (order by l.seq) as balance from app.hour_ledger l where l.enrollment_id = e.id
  ), page as (
    select * from run order by seq desc limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from run),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'on_date', (p.created_at at time zone 'Asia/Ho_Chi_Minh')::date, 'entry_type', p.entry_type,
             'entry_name', case p.entry_type when 'CAP_MUA' then 'Cấp từ phiếu thu' when 'CAP_TANG' then 'Cấp giờ tặng' when 'DAU_KY' then 'Số dư đầu kỳ'
                                              when 'TRU_BUOI' then 'Trừ buổi' when 'DIEU_CHINH' then 'Điều chỉnh' when 'CHUYEN_PHI' then 'Phiếu chuyển phí' end,
             'class_code', c.code, 'session_no', s.session_no, 'session_date', s.session_date, 'receipt_code', null,
             'adjusted_by', case when p.entry_type = 'DIEU_CHINH' then ua.display_name end,
             'reason_name', rn.name, 'note', p.note,
             'ticket_code', case when p.entry_type = 'CHUYEN_PHI' then p.source_ref end,
             'hours', p.hours, 'balance', p.balance) order by p.seq desc), '[]'::jsonb))
    into v_result
    from page p
    left join app.class_session s on s.id = p.session_id
    left join app.class c on c.id = s.class_id
    left join app.user_account ua on ua.id = p.created_by
    left join app.catalog_item rn on rn.catalog_code = p.reason_catalog and rn.code = p.reason_code;
  return v_result;
end;
$function$;

-- app.enrollment_list(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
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

-- app.enrollment_matching_classes(p_package_id uuid, p_branch_id uuid, p_student_id uuid)
CREATE OR REPLACE FUNCTION app.enrollment_matching_classes(p_package_id uuid, p_branch_id uuid DEFAULT NULL::uuid, p_student_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text;
  v_branch uuid;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  p app.sales_package;
  v_result jsonb;
begin
  v_scope := coalesce(app.permission_scope('ENROLLMENT', 'SUA'), app.permission_scope('SALES_ORDER', 'SUA'));
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền chọn lớp.');
  end if;
  v_branch := case when v_scope = 'TOAN_HE_THONG' then coalesce(p_branch_id, app.current_branch_id()) else case when p_branch_id is not null and app.in_my_branches(p_branch_id) then p_branch_id else app.current_branch_id() end end;
  select * into p from app.sales_package where id = p_package_id;
  if p.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy gói.');
  end if;

  select coalesce(jsonb_agg(x.j order by x.code), '[]'::jsonb) into v_result
    from (
      select c.code,
             jsonb_build_object(
               'id', c.id, 'code', c.code, 'subject_name', sub.name, 'class_type_name', ct.name, 'level_name', lv.name, 'grade_code', c.grade_code,
               'group_id', c.group_id, 'group_name', g.display_name, 'delivery_mode_code', c.delivery_mode_code,
               'schedule_text', (select string_agg(format('%s %s–%s', app.weekday_label(s.weekday::integer), to_char(s.start_time, 'HH24:MI'), to_char(s.end_time, 'HH24:MI')),
                                                         '; ' order by s.weekday, s.start_time)
                                   from app.class_slot s where s.class_id = c.id and s.is_active),
               'teacher_name', (select ua.display_name from app.class_slot s join app.user_account ua on ua.id = s.teacher_id
                                 where s.class_id = c.id and s.is_active order by s.weekday, s.start_time limit 1),
               'seats_left', app.class_seats_left(c.id),
               'has_sessions', exists (select from app.class_session x where x.class_id = c.id and x.status_code in ('NHAP', 'DA_CHOT', 'DONE')),
               'class_start_date', c.start_date,
               'weekdays', coalesce((select jsonb_agg(distinct s.weekday) from app.class_slot s where s.class_id = c.id and s.is_active), '[]'::jsonb),
               'upcoming', coalesce((select jsonb_agg(jsonb_build_object('date', u.session_date, 'session_no', u.session_no) order by u.session_date, u.start_time)
                                       from (select x.session_date, x.session_no, x.start_time,
                                                    row_number() over (order by x.session_date, x.start_time) as rn
                                               from app.class_session x where x.class_id = c.id and x.status_code in ('NHAP', 'DA_CHOT')
                                                and x.session_date >= v_today) u
                                      where u.rn <= 8 -- allow-number: ít nhất số buổi gợi ý như trước
                                         or u.session_date <= (v_today + interval '1 month')::date), '[]'::jsonb), -- allow-number: lịch chọn ngày vào lớp phủ một tháng
               'clash_sessions', case when p_student_id is null then 0 else (
                 select count(*) from app.enrollment e
                   join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null and ec.class_id <> c.id
                   join app.class_session b on b.class_id = ec.class_id and b.status_code in ('NHAP', 'DA_CHOT')
                   join app.class_session a on a.class_id = c.id and a.status_code in ('NHAP', 'DA_CHOT') and a.session_date = b.session_date
                        and b.start_time < a.end_time and a.start_time < b.end_time
                  where e.student_id = p_student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC') and a.session_date >= v_today) end
               ,
               -- GD-03 (canvas GD03_trung_gio): buổi trùng đầu tiên (ngày, giờ, lớp em đang học) để hiện câu «Trùng buổi …».
               'clash_first', case when p_student_id is null then null else (
                 select jsonb_build_object('date', a.session_date, 'start_time', a.start_time, 'end_time', a.end_time, 'class_code', bc.code)
                   from app.enrollment e
                   join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null and ec.class_id <> c.id
                   join app.class bc on bc.id = ec.class_id
                   join app.class_session b on b.class_id = ec.class_id and b.status_code in ('NHAP', 'DA_CHOT')
                   join app.class_session a on a.class_id = c.id and a.status_code in ('NHAP', 'DA_CHOT') and a.session_date = b.session_date
                        and b.start_time < a.end_time and a.start_time < b.end_time
                  where e.student_id = p_student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC') and a.session_date >= v_today
                  order by a.session_date, a.start_time limit 1) end
             ) as j
        from app.class c
        join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
        join app.catalog_item ct on ct.catalog_code = c.class_type_catalog and ct.code = c.class_type_code
        left join app.catalog_item lv on lv.catalog_code = c.level_catalog and lv.code = c.level_code
        left join app.class_group g on g.id = c.group_id
       -- Luật R-GD-08: lớp đã duyệt, đúng cơ sở, còn chỗ; R-GD-06: đúng môn và khối của gói.
       where c.status_code = 'DA_DUYET' and c.branch_id = v_branch
         and app.package_matches_class_subject(p.subject_code, c.subject_code)
         and (p.grade_from_code is null or (c.grade_code >= p.grade_from_code and c.grade_code <= coalesce(p.grade_to_code, p.grade_from_code)))
         and coalesce(app.class_seats_left(c.id), 1) > 0
    ) x;
  return v_result;
end;
$function$;

-- app.enrollment_queue(p_filters jsonb, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.enrollment_queue(p_filters jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('ENROLLMENT', 'SUA');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_mode text := nullif(p_filters ->> 'delivery_mode_code', '');
  v_result jsonb;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem hàng chờ xếp lớp.');
  end if;
  with f as not materialized (
    select e.id, e.code, e.student_id, st.full_name as student_name, e.package_id, e.delivery_mode_code, e.created_at
      from app.enrollment e join app.student st on st.id = e.student_id
     where e.status_code = 'CHO_XEP_LOP'
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and e.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and e.branch_id = any (v_my_branches)))
       and (v_branch is null or e.branch_id = v_branch)
       and (v_mode is null or e.delivery_mode_code = v_mode)
       and (v_q is null or e.search_text like '%' || v_q || '%' or app.fold_text(st.full_name) like '%' || v_q || '%')
  ), page as (
    select * from f order by f.created_at, f.code limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'student_id', p.student_id, 'student_name', p.student_name,
             'package_code', pk.code, 'package_name', pk.name, 'delivery_mode_code', p.delivery_mode_code, 'delivery_mode_name', dm.name,
             'waiting_since', (p.created_at at time zone 'Asia/Ho_Chi_Minh')::date) order by p.created_at, p.code), '[]'::jsonb))
    into v_result
    from page p
    left join app.sales_package pk on pk.id = p.package_id
    left join app.catalog_item dm on dm.catalog_code = 'STUDY_MODE' and dm.code = p.delivery_mode_code;
  return v_result;
end;
$function$;

-- app.enrollment_record(p_id uuid)
CREATE OR REPLACE FUNCTION app.enrollment_record(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.enrollment_read_scope();
  e app.enrollment;
begin
  select * into e from app.enrollment where id = p_id;
  if e.id is null or (v_scope = 'CO_SO' and not app.in_my_branches(e.branch_id)) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  return jsonb_build_object(
    'enrollment', (select jsonb_build_object(
        'id', e.id, 'code', e.code, 'legacy_ref', e.legacy_ref, 'status_code', e.status_code, 'status_name', sn.name,
        'student_id', st.id, 'student_code', st.code, 'student_name', st.full_name,
        'parent_id', pa.id, 'parent_code', pa.code, 'parent_name', pa.full_name,
        'package_code', pk.code, 'package_name', pk.name, 'delivery_mode_code', e.delivery_mode_code, 'delivery_mode_name', dm.name,
        'order_id', e.order_id, 'order_code', so.code, 'branch_code', br.code, 'branch_name', br.name,
        'enrolled_on', (e.created_at at time zone 'Asia/Ho_Chi_Minh')::date, 'start_date', e.start_date,
        'expected_end_date', app.enrollment_expected_end(e.id), 'package_deadline', null,
        -- GD-02 (canvas GD02_bao_luu, GD02_hoan_phi): ngày bảo lưu đang chạy và mã phiếu chi hoàn phí; chỉ đọc.
        'hold_start', (select h.start_date from app.enrollment_hold h where h.enrollment_id = e.id and h.status_code = 'DANG_BAO_LUU'
                        order by h.created_at desc limit 1),
        'hold_end', (select h.end_date from app.enrollment_hold h where h.enrollment_id = e.id and h.status_code = 'DANG_BAO_LUU'
                      order by h.created_at desc limit 1),
        'refund_voucher_code', (select pv.code from app.refund_request rr join app.payment_voucher pv on pv.refund_request_id = rr.id
                                 where rr.enrollment_id = e.id order by pv.created_at desc limit 1))
      from app.student st, app.parent pa, app.branch br
      left join app.sales_package pk on pk.id = e.package_id
      left join app.catalog_item dm on dm.catalog_code = 'STUDY_MODE' and dm.code = e.delivery_mode_code
      left join app.sales_order so on so.id = e.order_id
      left join app.catalog_item sn on sn.catalog_code = e.status_catalog and sn.code = e.status_code
      where st.id = e.student_id and pa.id = e.parent_id and br.id = e.branch_id),
    'hours', jsonb_build_object(
      'granted', (select coalesce(sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = e.id and l.entry_type in ('CAP_MUA', 'DAU_KY')),
      'gifted', (select coalesce(sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = e.id and l.entry_type = 'CAP_TANG'),
      'used', (select coalesce(-sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = e.id and l.entry_type = 'TRU_BUOI'),
      'remaining', app.enrollment_hours_balance(e.id),
      -- GD-02 (canvas GD02_hoc_truoc, R-GD-12): hạn mức âm của «cho học trước» = max_sessions_ahead buổi × giờ một buổi của lớp đang học; null khi ghi danh không học trước.
      'negative_limit_sessions', case when e.pay_later_enabled then app.get_setting_int('max_sessions_ahead', e.branch_id) end,
      'negative_limit_hours', case when e.pay_later_enabled then
         (select app.get_setting_int('max_sessions_ahead', e.branch_id)
                 * max(extract(epoch from (s.end_time - s.start_time)) / 3600.0) -- allow-number: 3600 giây một giờ
            from app.enrollment_class ec join app.class_slot s on s.class_id = ec.class_id and s.is_active
           where ec.enrollment_id = e.id and ec.end_date is null) end),
    'classes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'class_id', ec.class_id, 'class_code', c.code, 'start_date', ec.start_date, 'end_date', ec.end_date, 'end_reason', ec.end_reason,
               'studied_hours', (select coalesce(-sum(l.hours), 0) from app.hour_ledger l join app.class_session s on s.id = l.session_id
                                  where l.enrollment_id = e.id and l.entry_type = 'TRU_BUOI' and s.class_id = ec.class_id))
             order by ec.start_date, ec.created_at)
        from app.enrollment_class ec join app.class c on c.id = ec.class_id where ec.enrollment_id = e.id), '[]'::jsonb),
    'tickets', 0);
end;
$function$;

-- app.enrollment_same_class_peers(p_id uuid)
CREATE OR REPLACE FUNCTION app.enrollment_same_class_peers(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.enrollment_read_scope();
  e app.enrollment;
  v_class uuid;
  v_total numeric;
  v_peers jsonb;
begin
  select * into e from app.enrollment where id = p_id;
  -- Luật: ngoài phạm vi cơ sở thì coi như không có.
  if e.id is null or (v_scope = 'CO_SO' and not app.in_my_branches(e.branch_id)) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  -- Lớp hiện tại: dòng xếp lớp chưa kết thúc.
  select ec.class_id into v_class from app.enrollment_class ec where ec.enrollment_id = e.id and ec.end_date is null limit 1;
  if v_class is null then
    return jsonb_build_object('class_id', null, 'class_code', null, 'total_remaining', null, 'peers', '[]'::jsonb);
  end if;
  -- Luật: «cùng lớp» = cùng học sinh, dòng xếp lớp chưa kết thúc ở cùng lớp, ghi danh khác.
  select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'code', o.code, 'remaining', app.enrollment_hours_balance(o.id)) order by o.code), '[]'::jsonb)
    into v_peers
    from app.enrollment o
    join app.enrollment_class oc on oc.enrollment_id = o.id and oc.class_id = v_class and oc.end_date is null
   where o.student_id = e.student_id and o.id <> e.id;
  -- Luật: giờ còn của lớp = tổng giờ còn của các ghi danh cùng học sinh ở lớp này (kể cả ghi danh đang xem).
  select app.enrollment_hours_balance(e.id) + coalesce(sum((p ->> 'remaining')::numeric), 0)
    into v_total from jsonb_array_elements(v_peers) p;
  return jsonb_build_object('class_id', v_class, 'class_code', (select c.code from app.class c where c.id = v_class),
                            'total_remaining', v_total, 'peers', v_peers);
end;
$function$;

-- app.expiring_enrollment_rows(p_class uuid, p_scope text)
CREATE OR REPLACE FUNCTION app.expiring_enrollment_rows(p_class uuid, p_scope text)
 RETURNS TABLE(student_id uuid, class_id uuid, branch_id uuid, hours_left numeric, enrollment_codes text[], projected_end date, validity_date date, status_code text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  return query
  with base as (
    -- Mỗi ghi danh còn hiệu lực gắn với lớp hiện tại (dòng ghi danh vào lớp chưa kết thúc), kèm giờ còn của chính ghi danh đó.
    select e.student_id, ec.class_id, e.id as enrollment_id, e.code as enrollment_code, e.branch_id, ec.start_date,
           coalesce((select sum(h.hours) from app.hour_ledger h where h.enrollment_id = e.id), 0) as hours_left
      from app.enrollment e
      join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
     where e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
       and (p_scope = 'TOAN_HE_THONG' or app.in_my_branches(e.branch_id))
       and app.feature_enabled('SAP_HET_GIO', e.branch_id)
       and (p_class is null or ec.class_id = p_class)
  ), grp as (
    select b.student_id, b.class_id, min(b.branch_id::text)::uuid as branch_id,
           sum(b.hours_left) as hours_left,
           array_agg(b.enrollment_code order by b.enrollment_code) as enrollment_codes,
           max(b.start_date) as last_start
      from base b group by b.student_id, b.class_id
  ), calc as (
    select g.*,
           coalesce((select sum(extract(epoch from (s.end_time - s.start_time)) / 3600.0 / s.repeat_weeks) -- allow-number: 3600 giây một giờ
                       from app.class_slot s where s.class_id = g.class_id and s.is_active), 0) as weekly_hours,
           (g.last_start + make_interval(months => app.get_setting_int('package_default_validity_months', g.branch_id)::integer))::date as validity_date
      from grp g
  ), est as (
    select c.*,
           case when c.hours_left > 0 and c.weekly_hours > 0
                then v_today + ceil(c.hours_left / c.weekly_hours * 7)::integer end as projected_end -- allow-number: 7 ngày một tuần
      from calc c
  ), tagged as (
    select e.*,
           case when e.hours_left <= 0 then 'HET_GIO'
                when e.hours_left <= app.get_setting_numeric('upsale_hours_left_threshold', e.branch_id)
                  or (e.projected_end is not null and e.projected_end - v_today <= app.get_setting_int('upsale_days_left_threshold', e.branch_id)) then 'SAP_HET_GIO'
                -- Anh Trường chốt 20/11 (theo canvas GD07): «Sắp hết hạn gói» khi giờ còn nhiều nhưng hạn gói (dự báo) còn trong ngưỡng ngày; chỉ để dự báo, KHÔNG chặn gì (R-GD-07).
                when e.validity_date >= v_today
                     and e.validity_date - v_today <= app.get_setting_int('upsale_days_left_threshold', e.branch_id) then 'SAP_HET_HAN_GOI'
                when e.validity_date < v_today then 'QUA_HAN_CON_GIO' end as status_code
      from est e

  )
  select t.student_id, t.class_id, t.branch_id, t.hours_left, t.enrollment_codes, t.projected_end, t.validity_date, t.status_code
    from tagged t where t.status_code is not null;
end;
$function$;

-- app.get_class_record(p_class_id uuid)
CREATE OR REPLACE FUNCTION app.get_class_record(p_class_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('CLASS', 'XEM');
  c app.class;
begin
  select * into c from app.class where id = p_class_id;
  if c.id is null
     or v_scope is null
     or (v_scope = 'CO_SO' and not app.in_my_branches(c.branch_id))
     or (v_scope = 'DUOC_PHAN_CONG' and not app.is_assigned_to_class(c.id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp này hoặc lớp không tồn tại.');
  end if;
  return jsonb_build_object(
    'id', c.id, 'code', c.code, 'legacy_ref', c.legacy_ref,
    'branch_code', (select b.code from app.branch b where b.id = c.branch_id), 'branch_id', c.branch_id,
    'year_code', c.year_code,
    'delivery_mode_code', c.delivery_mode_code,
    'delivery_mode_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_DELIVERY' and ci.code = c.delivery_mode_code),
    'subject_code', c.subject_code, 'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
    'grade_code', c.grade_code,
    'class_type_code', c.class_type_code, 'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.class_type_code),
    -- Mig 771: lớp riêng cũng có Cơ bản/Nâng cao (anh Trường 01/12).
    'private_type_code', c.private_type_code,
    'private_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.private_type_code),
    'level_code', c.level_code, 'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = c.level_code),
    'status_code', c.status_code, 'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_STATUS' and ci.code = c.status_code),
    'operating_status', app.class_operating_status(c.id),
    'max_students', c.max_students, 'seats_left', app.class_seats_left(c.id),
    'start_date', c.start_date, 'total_sessions', c.total_sessions, 'expected_end_date', c.expected_end_date,
    'curriculum_ref', c.curriculum_ref, 'start_lesson', c.start_lesson, 'cskh_id', c.cskh_id, 'group_id', c.group_id,
    'group_name', (select cg.display_name from app.class_group cg where cg.id = c.group_id),
    'slots', coalesce((select jsonb_agg(jsonb_build_object(
               'id', sl.id, 'weekday', sl.weekday, 'start_time', sl.start_time, 'end_time', sl.end_time,
               'repeat_weeks', sl.repeat_weeks, 'first_date', sl.first_date,
               'teacher_id', sl.teacher_id, 'assistant_id', sl.assistant_id, 'room_id', sl.room_id,
               'teacher_name', app.staff_display_name(sl.teacher_id), 'assistant_name', app.staff_display_name(sl.assistant_id),
               'room_name', (select r.name from app.room r where r.id = sl.room_id)) order by sl.weekday, sl.start_time)
               from app.class_slot sl where sl.class_id = c.id and sl.is_active), '[]'::jsonb),
    'students', coalesce((select jsonb_agg(jsonb_build_object(
               'enrollment_id', e.id, 'enrollment_code', e.code, 'student_id', st.id, 'student_code', st.code, 'full_name', st.full_name,
               'start_date', ec.start_date, 'enrollment_status', e.status_code, 'hours_left', app.enrollment_hours_balance(e.id)) order by st.full_name, st.id)
               from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id join app.student st on st.id = e.student_id
              where ec.class_id = c.id and ec.end_date is null), '[]'::jsonb),
    'session_counts', coalesce((select jsonb_object_agg(x.status_code, x.n) from (
               select s.status_code, count(*) as n from app.class_session s where s.class_id = c.id and s.status_code <> 'DA_THAY' group by s.status_code) x), '{}'::jsonb),
    'sessions', coalesce((select jsonb_agg(jsonb_build_object(
               'id', y.id, 'session_no', y.session_no, 'session_date', y.session_date, 'start_time', y.start_time, 'end_time', y.end_time,
               'status_code', y.status_code, 'type_code', y.type_code, 'teacher_name', app.staff_display_name(y.teacher_id)) order by y.session_date, y.start_time)
               from (select * from app.class_session s where s.class_id = c.id and s.status_code <> 'DA_THAY'
                      order by s.session_date desc, s.start_time desc limit 100) y), '[]'::jsonb), -- allow-number: tối đa 100 buổi hiện trên hồ sơ lớp
    'clash_warnings', app.class_clash_warnings(c.id),
    -- LOP-02 (canvas 9933): «Lớp còn lại của nhóm» = các lớp KHÁC cùng nhóm lớp (R-LOP-14), mỗi lớp độc lập; chỉ liệt kê lớp người xem được (RLS theo cơ sở như danh sách).
    'group_classes', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'code', o.code,
                                  'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = o.subject_code),
                                  'status_code', o.status_code,
                                  'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_STATUS' and ci.code = o.status_code),
                                  'teacher_names', (select string_agg(distinct app.staff_display_name(sl.teacher_id), ', ') from app.class_slot sl
                                                     where sl.class_id = o.id and sl.is_active and sl.teacher_id is not null)) order by o.code)
                                 from app.class o
                                where c.group_id is not null and o.group_id = c.group_id and o.id <> c.id
                                  and (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and app.in_my_branches(o.branch_id))
                                       or (v_scope = 'DUOC_PHAN_CONG' and app.is_assigned_to_class(o.id)))), '[]'::jsonb),
    'events', coalesce((select jsonb_agg(jsonb_build_object('event_code', z.event_code, 'created_at', z.created_at, 'note', z.note,
               'actor_name', app.staff_display_name(z.created_by)) order by z.created_at desc)
               from (select * from app.class_event ev where ev.class_id = c.id order by ev.created_at desc limit 20) z), '[]'::jsonb)); -- allow-number: 20 sự kiện mới nhất
end;
$function$;

-- app.get_student_record(p_student_id uuid)
CREATE OR REPLACE FUNCTION app.get_student_record(p_student_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  s app.student;
begin
  select * into s from app.student where id = p_student_id;
  if s.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy học sinh.');
  end if;
  if v_scope is null
     or (v_scope = 'DUOC_PHAN_CONG' and not exists (select from app.enrollment e2 join app.enrollment_class ec2 on ec2.enrollment_id = e2.id
                                                     where e2.student_id = s.id and ec2.end_date is null and app.is_assigned_to_class(ec2.class_id)))
     or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and not app.in_my_branches(s.branch_id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh này.');
  end if;
  return jsonb_build_object(
    'id', s.id, 'code', s.code, 'legacy_ref', s.legacy_ref, 'full_name', s.full_name, 'birth_date', s.birth_date, 'birth_year', s.birth_year,
    'grade', s.grade, 'school', s.school, 'goal', s.goal, 'gender', s.gender,
    'branch_code', (select b.code from app.branch b where b.id = s.branch_id),
    'status', app.student_status(s.id), 'record_status', s.record_status, 'merged_into_id', s.merged_into_id,
    'created_at', s.created_at, 'updated_at', s.updated_at,
    'parent', (select jsonb_build_object('id', p.id, 'code', p.code, 'full_name', p.full_name, 'phone', case when v_scope = 'DUOC_PHAN_CONG' then null else p.phone end) from app.parent p where p.id = s.parent_id),
    'studying_at', coalesce((select jsonb_agg(distinct eb.code order by eb.code) from app.enrollment e join app.branch eb on eb.id = e.branch_id
                              where e.student_id = s.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')), '[]'::jsonb),
    'enrollments', coalesce((select jsonb_agg(jsonb_build_object(
                     'id', e.id, 'code', e.code, 'subject_code', e.subject_code,
                     'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = e.subject_code),
                     'status_code', e.status_code,
                     'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'ENROLLMENT_STATUS' and ci.code = e.status_code),
                     'class_id', c.id, 'class_code', c.code, 'hours_left', app.enrollment_hours_balance(e.id)) order by e.created_at desc)
                       from app.enrollment e
                       left join lateral (select c2.* from app.enrollment_class ec join app.class c2 on c2.id = ec.class_id
                                           where ec.enrollment_id = e.id and ec.end_date is null limit 1) c on true
                      where e.student_id = s.id), '[]'::jsonb),
    'attendance_summary', coalesce((select jsonb_object_agg(x.status, x.n) from (
                     select coalesce(sa.teacher_status_code, 'CHUA') as status, count(*) as n from app.session_attendance sa
                      where sa.student_id = s.id and sa.is_active group by 1) x), '{}'::jsonb),
    'attendance', coalesce((select jsonb_agg(jsonb_build_object(
                     'session_date', y.session_date, 'start_time', y.start_time, 'class_code', y.class_code, 'session_status', y.session_status, 'status', y.status) order by y.session_date desc, y.start_time desc)
                       from (select cs.session_date, cs.start_time, c.code as class_code, cs.status_code as session_status, sa.teacher_status_code as status
                               from app.session_attendance sa join app.class_session cs on cs.id = sa.session_id join app.class c on c.id = cs.class_id
                              where sa.student_id = s.id and sa.is_active order by cs.session_date desc, cs.start_time desc limit 20) y), '[]'::jsonb), -- allow-number: 20 buổi gần nhất trên hồ sơ
    'exam_scores', coalesce((select jsonb_agg(jsonb_build_object(
                     'session_date', z.session_date, 'class_code', z.class_code, 'total_score', z.total_score, 'max_score', z.max_score) order by z.session_date desc)
                       from (select cs.session_date, c.code as class_code, es.total_score, se.max_score
                               from app.exam_score es join app.session_attendance sa on sa.id = es.attendance_id join app.class_session cs on cs.id = es.session_id
                               join app.class c on c.id = cs.class_id left join app.session_exam se on se.session_id = es.session_id
                              where sa.student_id = s.id and es.graded order by cs.session_date desc limit 20) z), '[]'::jsonb), -- allow-number: 20 bài kiểm tra gần nhất
    'tests', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'code', t.code, 'status_code', t.status_code, 'scheduled_at', t.scheduled_at, 'score', t.score) order by t.created_at desc)
                         from app.student_test t where t.student_id = s.id), '[]'::jsonb),
    'counts', jsonb_build_object(
      'enrollments', (select count(*) from app.enrollment e where e.student_id = s.id),
      'classes', (select count(*) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.student_id = s.id and ec.end_date is null),
      'tests', (select count(*) from app.student_test t where t.student_id = s.id)));
end;
$function$;

-- app.list_class_form_options(p_branch_id uuid)
CREATE OR REPLACE FUNCTION app.list_class_form_options(p_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := coalesce(app.permission_scope('CLASS', 'TAO'), app.permission_scope('CLASS', 'SUA'));
begin
  if v_scope is null or (v_scope = 'CO_SO' and not app.in_my_branches(p_branch_id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền tạo hoặc sửa lớp ở cơ sở này.');
  end if;
  return jsonb_build_object(
    'teachers', coalesce((select jsonb_agg(jsonb_build_object('id', u.id, 'name', u.display_name, 'staff_code', u.staff_code,
                                 'has_profile', exists (select from app.teaching_profile tp where tp.user_id = u.id and tp.is_active),
                                 'subject_names', coalesce((select jsonb_agg(ci.name order by ci.sort_order) from app.teaching_profile tp join app.catalog_item ci on ci.catalog_code = 'SUBJECT' and ci.code = any (tp.subject_codes) where tp.user_id = u.id and tp.is_active), '[]'::jsonb),
                                 'grade_names', coalesce((select jsonb_agg(ci.name order by ci.sort_order) from app.teaching_profile tp join app.catalog_item ci on ci.catalog_code = 'GRADE' and ci.code = any (tp.grade_codes) where tp.user_id = u.id and tp.is_active), '[]'::jsonb)) order by u.display_name)
                            from app.user_account u where app.user_in_branch(u.id, p_branch_id) and not u.is_locked
                             and exists (select from app.user_role r where r.user_id = u.id and r.is_active and r.role_code = 'TEACHER')), '[]'::jsonb),
    'assistants', coalesce((select jsonb_agg(jsonb_build_object('id', u.id, 'name', u.display_name, 'staff_code', u.staff_code,
                                 'has_profile', exists (select from app.teaching_profile tp where tp.user_id = u.id and tp.is_active),
                                 'subject_names', coalesce((select jsonb_agg(ci.name order by ci.sort_order) from app.teaching_profile tp join app.catalog_item ci on ci.catalog_code = 'SUBJECT' and ci.code = any (tp.subject_codes) where tp.user_id = u.id and tp.is_active), '[]'::jsonb),
                                 'grade_names', coalesce((select jsonb_agg(ci.name order by ci.sort_order) from app.teaching_profile tp join app.catalog_item ci on ci.catalog_code = 'GRADE' and ci.code = any (tp.grade_codes) where tp.user_id = u.id and tp.is_active), '[]'::jsonb)) order by u.display_name)
                            from app.user_account u where app.user_in_branch(u.id, p_branch_id) and not u.is_locked
                             and exists (select from app.user_role r where r.user_id = u.id and r.is_active and r.role_code = 'TA')), '[]'::jsonb),
    'cskh', coalesce((select jsonb_agg(jsonb_build_object('id', u.id, 'name', u.display_name, 'staff_code', u.staff_code) order by u.display_name)
                            from app.user_account u where app.user_in_branch(u.id, p_branch_id) and not u.is_locked
                             and exists (select from app.user_role r where r.user_id = u.id and r.is_active and r.role_code = 'CSKH')), '[]'::jsonb),
    'rooms', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'capacity', r.capacity) order by r.sort_order, r.name)
                            from app.room r where app.user_in_branch(r.id, p_branch_id) and r.is_active), '[]'::jsonb),
    'groups', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'grade_code', g.grade_code, 'name', g.display_name) order by g.created_at desc)
                            from app.class_group g where app.user_in_branch(g.id, p_branch_id)), '[]'::jsonb));
end;
$function$;

-- app.list_class_students(p_class_id uuid, p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_class_students(p_class_id uuid, p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'name_asc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('CLASS', 'XEM');
  c app.class;
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_state text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'state', '[]'::jsonb)));
  v_delivery text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'delivery', '[]'::jsonb)));
  -- C96: cơ sở phụ trách của ghi danh (canvas LOP09); dùng để mở một nhóm Group By.
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_result jsonb;
begin
  select * into c from app.class where id = p_class_id;
  -- Luật quyền (như app.get_class_record): không thấy lớp thì như không có.
  if c.id is null
     or v_scope is null
     or (v_scope = 'CO_SO' and not app.in_my_branches(c.branch_id))
     or (v_scope = 'DUOC_PHAN_CONG' and not app.is_assigned_to_class(c.id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp này hoặc lớp không tồn tại.');
  end if;
  with f as (
    select ec.id as ec_id, ec.start_date, ec.end_date, ec.end_reason,
           e.id as enrollment_id, e.code as enrollment_code, e.status_code as enrollment_status, e.branch_id as enrollment_branch_id,
           e.delivery_mode_code, st.id as student_id, st.code as student_code, st.full_name
      from app.enrollment_class ec
      join app.enrollment e on e.id = ec.enrollment_id
      join app.student st on st.id = e.student_id
     where ec.class_id = c.id
       and (v_q is null or app.fold_text(st.full_name || ' ' || st.code || ' ' || e.code) like '%' || v_q || '%')
       and (cardinality(v_state) = 0
            or ('DANG_HOC' = any (v_state) and ec.end_date is null)
            or ('DA_ROI' = any (v_state) and ec.end_date is not null))
       and (cardinality(v_delivery) = 0 or e.delivery_mode_code = any (v_delivery))
       and (v_branch is null or e.branch_id = v_branch)
  ),
  -- A-23-13 (Đ157): một em có hai ghi danh còn hiệu lực trong cùng lớp (sau chuyển lớp, mua thêm gói) chỉ hiện MỘT dòng (ghi danh cũ nhất); dòng đã rời giữ nguyên làm lịch sử.
  f1 as (
    select f.*, row_number() over (partition by f.student_id, (f.end_date is null) order by f.start_date, f.ec_id) as rn
      from f
  ),
  d as (select * from f1 where end_date is not null or rn = 1),
  h as (
    -- Giờ còn của dòng đang học = tổng giờ còn của mọi ghi danh còn hiệu lực của em trong lớp này.
    select d.*, case when d.end_date is null
                     then (select sum(app.enrollment_hours_balance(x.enrollment_id)) from f x where x.student_id = d.student_id and x.end_date is null)
                     else app.enrollment_hours_balance(d.enrollment_id) end as hours_left
      from d
  ),
  page as (
    select h.* from h
     order by case when p_sort = 'start_desc' then h.start_date end desc,
              case when p_sort = 'hours_asc' then h.hours_left end asc,
              h.full_name, h.ec_id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from d),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.ec_id, 'student_id', p.student_id, 'student_code', p.student_code, 'full_name', p.full_name,
             'enrollment_id', p.enrollment_id, 'enrollment_code', p.enrollment_code, 'enrollment_status', p.enrollment_status,
             'branch_code', (select b.code from app.branch b where b.id = p.enrollment_branch_id),
             'delivery_mode_code', p.delivery_mode_code,
             'start_date', p.start_date, 'end_date', p.end_date, 'end_reason', p.end_reason,
             'hours_left', p.hours_left)
             order by case when p_sort = 'start_desc' then p.start_date end desc,
                      case when p_sort = 'hours_asc' then p.hours_left end asc,
                      p.full_name, p.ec_id), '[]'::jsonb))
    into v_result
    from page p;
  return v_result;
end;
$function$;

-- app.list_classes(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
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
$function$;

-- app.list_holiday_sessions(p_id uuid)
CREATE OR REPLACE FUNCTION app.list_holiday_sessions(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v app.holiday;
  v_scope text := app.permission_scope('HOLIDAY', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
begin
  select * into v from app.holiday where id = p_id;
  if v.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ngày nghỉ.');
  end if;
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem ngày nghỉ.');
  end if;
  return (
    with f as (
      select s.id, s.session_date, s.start_time, s.end_time, s.status_code, c.id as class_id, c.code as class_code, b.code as branch_code
        from app.class_session s
        join app.class c on c.id = s.class_id
        join app.branch b on b.id = s.branch_id
       where s.session_date = v.holiday_date and s.status_code in ('NHAP', 'DA_CHOT')
         and (v.branch_id is null or s.branch_id = v.branch_id)
         and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
    )
    select jsonb_build_object(
      'total', (select count(*) from f),
      'rows', coalesce((select jsonb_agg(to_jsonb(x) order by x.start_time, x.class_code)
                          from (select * from f order by start_time, class_code limit app.get_setting_int('list_page_size_max')) x), '[]'::jsonb))
  );
end;
$function$;

-- app.list_my_work(p_filters jsonb, p_limit integer, p_offset integer)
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

-- app.list_session_requests(p_filters jsonb, p_limit integer, p_offset integer)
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
  v_status text[] := case when jsonb_typeof(p_filters -> 'status') = 'array'
                          then array(select jsonb_array_elements_text(p_filters -> 'status')) end;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_can_approve text := app.permission_scope('SESSION', 'DUYET');
  v_total bigint;
  v_rows jsonb;
begin
  if v_scope is null or v_scope = 'DUOC_PHAN_CONG' then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem yêu cầu buổi.');
  end if;
  with f as (
    select r.* from app.session_request r
     where (v_scope = 'TOAN_HE_THONG' or app.in_my_branches(r.branch_id))
       and (v_status is null or r.status_code = any (v_status))
       and (v_class is null or r.class_id = v_class)
  ), page as (
    select * from f order by created_at desc, code desc limit v_limit offset v_offset
  )
  select (select count(*) from f),
         coalesce(jsonb_agg(jsonb_build_object(
           'id', p.id, 'code', p.code, 'kind', p.kind, 'status_code', p.status_code,
           'class_id', p.class_id, 'class_code', c.code,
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
           order by p.created_at desc, p.code desc), '[]'::jsonb)
    into v_total, v_rows
    from page p join app.class c on c.id = p.class_id;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$function$;

-- app.list_students(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_students(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'code_asc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_grade smallint := nullif(p_filters ->> 'grade', '')::smallint;
  v_search text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh.');
  end if;
  with f as not materialized (
    select s.*, app.student_status(s.id) as status_calc
      from app.student s
     where s.record_status = 'DANG_DUNG'
       -- Giáo viên, trợ giảng (phạm vi được phân công): chỉ học sinh đang xếp trong lớp của mình; không có số điện thoại phụ huynh (R-GV-13).
       and (v_scope = 'TOAN_HE_THONG'
            or (v_scope = 'DUOC_PHAN_CONG' and exists (select from app.enrollment e2 join app.enrollment_class ec2 on ec2.enrollment_id = e2.id
                                                        where e2.student_id = s.id and ec2.end_date is null and app.is_assigned_to_class(ec2.class_id)))
            or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches))))
       and (v_branch is null or s.branch_id = v_branch)
       and (v_grade is null or s.grade = v_grade)
       and (v_search is null or s.search_text like '%' || v_search || '%')
  ), g as (
    select * from f where cardinality(v_status) = 0 or f.status_calc = any (v_status)
  ), page as (
    select * from g
     order by case when p_sort = 'name_asc' then g.full_name end,
              case when p_sort = 'code_desc' then g.code end desc,
              g.code
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from g),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', s.id, 'code', s.code, 'legacy_ref', s.legacy_ref, 'full_name', s.full_name, 'grade', s.grade,
             'status', s.status_calc, 'branch_code', b.code,
             'parent_id', par.id, 'parent_name', par.full_name, 'parent_phone', case when v_scope = 'DUOC_PHAN_CONG' then null else par.phone end,
             'studying_at', coalesce((select jsonb_agg(distinct eb.code order by eb.code) from app.enrollment e join app.branch eb on eb.id = e.branch_id
                                       where e.student_id = s.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')), '[]'::jsonb),
             'classes', coalesce((select jsonb_agg(c.code order by c.code) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id join app.class c on c.id = ec.class_id
                                   where e.student_id = s.id and ec.end_date is null and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')), '[]'::jsonb))
             order by case when p_sort = 'name_asc' then s.full_name end, case when p_sort = 'code_desc' then s.code end desc, s.code), '[]'::jsonb))
    into v_result
    from page s join app.branch b on b.id = s.branch_id join app.parent par on par.id = s.parent_id;
  return v_result;
end;
$function$;

-- app.lms_giveable_sessions(p_class_id uuid)
CREATE OR REPLACE FUNCTION app.lms_giveable_sessions(p_class_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c app.class;
  v_scope text;
begin
  select * into c from app.class where id = p_class_id;
  v_scope := app.permission_scope('ATTENDANCE', 'SUA');
  -- Luật R-GV-08: lớp không tồn tại, lớp của người khác, thiếu quyền: cùng một lỗi (không lộ sự tồn tại).
  if c.id is null or v_scope is null
     or (v_scope = 'CO_SO' and not app.in_my_branches(c.branch_id))
     or (v_scope = 'DUOC_PHAN_CONG' and not app.is_assigned_to_class(c.id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền giao bài cho lớp này.');
  end if;
  perform app.require_feature('HOC_TAP', c.branch_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', x.id, 'session_no', x.session_no, 'session_date', x.session_date, 'start_time', x.start_time,
             'end_time', x.end_time, 'status_code', x.status_code) order by x.session_date desc, x.start_time desc, x.id)
      from (
        select s.id, s.session_no, s.session_date, s.start_time, s.end_time, s.status_code
          from app.class_session s
         where s.class_id = c.id and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')
           and (v_scope <> 'DUOC_PHAN_CONG' or (select auth.uid()) in (s.teacher_id, s.assistant_id))
         order by s.session_date desc, s.start_time desc, s.id
         limit 100 -- allow-number: tối đa 100 buổi hiện trong ô chọn (như hồ sơ lớp)
      ) x), '[]'::jsonb);
end;
$function$;

-- app.lms_list_assignments(p_class_id uuid, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.lms_list_assignments(p_class_id uuid, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c app.class;
  v_scope text;
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100); -- allow-number: trần phân trang theo quy ước hiệu năng
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_total bigint;
  v_rows jsonb;
begin
  select * into c from app.class where id = p_class_id;
  v_scope := app.permission_scope('ATTENDANCE', 'XEM');
  -- Luật R-GV-08: lớp không tồn tại, lớp của người khác, thiếu quyền: cùng một lỗi (không lộ sự tồn tại).
  if c.id is null or v_scope is null
     or (v_scope = 'CO_SO' and not app.in_my_branches(c.branch_id))
     or (v_scope = 'DUOC_PHAN_CONG' and not app.is_assigned_to_class(c.id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem bài giao của lớp này.');
  end if;
  perform app.require_feature('HOC_TAP', c.branch_id);
  select count(*) into v_total from app.lms_assignment a where a.class_id = c.id;
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', x.id, 'title', x.title, 'description', x.description, 'due_at', x.due_at, 'status', x.status, 'version', x.version,
           'audience', x.audience, 'allow_resubmit', x.allow_resubmit, 'allow_late', x.allow_late, 'session_id', x.session_id,
           'session_no', x.session_no, 'created_at', x.created_at,
           'targets', x.targets, 'submitted', x.submitted, 'graded', x.graded, 'draft_student_ids', to_jsonb(x.draft_student_ids)) order by x.created_at desc, x.id), '[]'::jsonb)
    into v_rows
    from (
      select a.*, sn.session_no,
             (select count(*) from app.lms_assignment_target t where t.assignment_id = a.id) as targets,
             (select count(*) from app.lms_submission m where m.assignment_id = a.id and m.submitted_at is not null) as submitted,
             (select count(*) from app.lms_submission m where m.assignment_id = a.id and m.graded_at is not null) as graded
        from app.lms_assignment a join app.class_session sn on sn.id = a.session_id
       where a.class_id = c.id
       order by a.created_at desc, a.id
       limit v_limit offset v_offset
    ) x;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$function$;

-- app.record_ticket_counts(p_parent_id uuid, p_student_id uuid)
CREATE OR REPLACE FUNCTION app.record_ticket_counts(p_parent_id uuid, p_student_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  -- Cùng điều kiện với chính sách ticket_read; ticket «mở» là chưa Đã xử lý, Đã đóng, Đã huỷ; quá hạn không tính lúc đang tạm dừng.
  select case when app.permission_scope('TICKET', 'XEM') is not null then
           jsonb_build_object('open', count(*),
                              'overdue', count(*) filter (where t.resolve_due_at < now() and t.paused_at is null)) end
    from app.ticket t
   where (t.parent_id = p_parent_id or t.student_id = p_student_id)
     and t.status_code not in ('DA_XU_LY', 'DA_DONG', 'DA_HUY')
     and (app.permission_scope('TICKET', 'XEM') = 'TOAN_HE_THONG'
          or (app.permission_scope('TICKET', 'XEM') = 'CO_SO' and app.in_my_branches(t.branch_id))
          or (app.permission_scope('TICKET', 'XEM') = 'DUOC_PHAN_CONG' and (t.created_by = auth.uid() or t.assignee_id = auth.uid())));
$function$;

-- app.report_overview(p_from date, p_to date, p_branch_id uuid)
CREATE OR REPLACE FUNCTION app.report_overview(p_from date, p_to date, p_branch_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('REPORT', 'XEM');
  v_branch uuid := p_branch_id;
  v_branches uuid[]; -- mig 865: phạm vi hẹp = mọi cơ sở của mình khi không chọn cơ sở
  v_active integer;
  v_hold integer;
  v_revenue bigint;
  v_rev_hours numeric;
  v_no_price numeric;
  v_cash bigint;
  v_fund bigint;
  v_fund_hours numeric;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem báo cáo.');
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    perform app.raise_error('HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Khoảng ngày không hợp lệ: ngày đến phải sau hoặc bằng ngày từ.');
  end if;
  -- Phạm vi: chỉ Toàn hệ thống được chọn cơ sở tuỳ ý; phạm vi hẹp hơn bị khoá vào cơ sở của mình.
  if v_scope <> 'TOAN_HE_THONG' then
    if v_branch is not null and not app.in_my_branches(v_branch) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xem được báo cáo của cơ sở mình.');
    end if;
    v_branches := (select app.my_branch_ids())::uuid[];
    if v_branch is null and cardinality(v_branches) = 1 then v_branch := v_branches[1]; end if;
    if v_branch is not null then v_branches := null; end if;
  end if;

  -- Luật R-BC-02: học sinh đang học = số em có ít nhất một ghi danh Đang học; em bảo lưu đếm riêng, không cộng vào.
  select count(distinct e.student_id) filter (where e.status_code = 'DANG_HOC'),
         count(distinct e.student_id) filter (where e.status_code = 'BAO_LUU'
                                               and not exists (select from app.enrollment x
                                                                where x.student_id = e.student_id and x.status_code = 'DANG_HOC'))
    into v_active, v_hold
    from app.enrollment e
   where case when v_branch is not null then e.branch_id = v_branch else (v_branches is null or e.branch_id = any (v_branches)) end;

  -- Luật R-BC-04: doanh thu ghi nhận = giờ trừ của buổi Done (kể cả huỷ có tính phí) × đơn giá ghi nhận,
  -- tính cho cơ sở nơi buổi diễn ra (R-GD-10). Học bù, học bổ trợ ghi nhận 0 đ (không có dòng trừ giờ).
  select coalesce(round(sum(-l.hours * p.unit_price)), 0)::bigint, coalesce(sum(-l.hours), 0)
    into v_revenue, v_rev_hours
    from app.hour_ledger l
    join app.class_session s on s.id = l.session_id
    join app.enrollment_recognized_prices() p on p.enrollment_id = l.enrollment_id
   where l.entry_type = 'TRU_BUOI'
     and s.type_code in ('CHINH', 'CUNG_CO')
     and s.session_date between p_from and p_to
     and (case when v_branch is not null then s.branch_id = v_branch else (v_branches is null or s.branch_id = any (v_branches)) end);

  -- Giờ đã trừ nhưng ghi danh không có giá (nạp từ hệ thống cũ): đếm riêng để không bịa số.
  select coalesce(sum(-l.hours), 0)
    into v_no_price
    from app.hour_ledger l
    join app.class_session s on s.id = l.session_id
   where l.entry_type = 'TRU_BUOI'
     and s.type_code in ('CHINH', 'CUNG_CO')
     and s.session_date between p_from and p_to
     and (case when v_branch is not null then s.branch_id = v_branch else (v_branches is null or s.branch_id = any (v_branches)) end)
     and not exists (select from app.enrollment_recognized_prices() p where p.enrollment_id = l.enrollment_id);

  -- Tiền đã thu trong khoảng (khoản tiền vào, kể cả khoản âm do đảo, R-TIEN-26), ngày theo giờ Việt Nam.
  select coalesce(sum(m.amount), 0)::bigint
    into v_cash
    from app.money_in m
   where (m.created_at at time zone 'Asia/Ho_Chi_Minh')::date between p_from and p_to
     and (case when v_branch is not null then m.branch_id = v_branch else (v_branches is null or m.branch_id = any (v_branches)) end);

  -- Luật R-BC-05: quỹ giờ còn quy ra tiền = tổng (giờ còn của từng ghi danh còn hiệu lực × đơn giá ghi nhận).
  select coalesce(round(sum(b.hours_left * p.unit_price)), 0)::bigint, coalesce(sum(b.hours_left), 0)
    into v_fund, v_fund_hours
    from (select e.id, e.branch_id, app.enrollment_hours_balance(e.id) hours_left
            from app.enrollment e
           where e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')
             and (case when v_branch is not null then e.branch_id = v_branch else (v_branches is null or e.branch_id = any (v_branches)) end)) b
    join app.enrollment_recognized_prices() p on p.enrollment_id = b.id
   where b.hours_left > 0;

  return jsonb_build_object(
    'as_of', current_date, 'from', p_from, 'to', p_to, 'branch_id', v_branch,
    'students_active', v_active, 'students_on_hold', v_hold,
    'revenue_recognized', v_revenue, 'revenue_hours', v_rev_hours, 'hours_without_price', v_no_price,
    'cash_received', v_cash, 'hours_fund_value', v_fund, 'hours_fund_hours', v_fund_hours);
end;
$function$;

-- app.report_teacher_late(p_month date, p_branch_id uuid, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.report_teacher_late(p_month date DEFAULT NULL::date, p_branch_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('REPORT', 'XEM');
  v_branch uuid := p_branch_id;
  v_branches uuid[]; -- mig 865: phạm vi hẹp = mọi cơ sở của mình khi không chọn cơ sở
  v_first date := date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date;
  v_next date := (date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date)) + interval '1 month')::date;
  v_limit integer := least(coalesce(p_limit, app.get_setting_int('list_page_size_default')), app.get_setting_int('list_page_size_max'));
  v_total bigint;
  v_rows jsonb;
  v_totals jsonb;
begin
  -- Luật quyền: phải có quyền Báo cáo · Xem; phạm vi hẹp hơn Toàn hệ thống chỉ xem cơ sở của mình.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem báo cáo.');
  end if;
  if v_scope <> 'TOAN_HE_THONG' then
    if v_branch is not null and not app.in_my_branches(v_branch) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xem được báo cáo của cơ sở mình.');
    end if;
    v_branches := (select app.my_branch_ids())::uuid[];
    if v_branch is null and cardinality(v_branches) = 1 then v_branch := v_branches[1]; end if;
    if v_branch is not null then v_branches := null; end if;
  end if;
  with per as (
    -- Mỗi buổi Done trong tháng (theo ngày buổi) tính cho giáo viên và trợ giảng của buổi (xem ghi chú lệch R-GV-09 ở đầu tệp).
    select p.user_id, s.branch_id, s.completion_late, s.completion_late_hours
      from app.class_session s
      cross join lateral (values (s.teacher_id), (s.assistant_id)) as p (user_id)
     where p.user_id is not null
       and s.status_code = 'DONE'
       and s.session_date >= v_first and s.session_date < v_next
       and (case when v_branch is not null then s.branch_id = v_branch else (v_branches is null or s.branch_id = any (v_branches)) end)
  ), agg as (
    select user_id, branch_id, count(*) as done_sessions,
           count(*) filter (where completion_late) as late_sessions,
           coalesce(sum(completion_late_hours) filter (where completion_late), 0) as late_hours
      from per group by user_id, branch_id
  ), late as (
    select a.*, app.staff_display_name(a.user_id) as name, b.code as branch_code, u.staff_code,
           case when exists (select from app.user_role r where r.user_id = a.user_id and r.role_code = 'TA' and r.is_active) then 'TRO_GIANG' else 'GIAO_VIEN' end as role
      from agg a join app.branch b on b.id = a.branch_id join app.user_account u on u.id = a.user_id
     where a.late_sessions > 0 -- CHỈ người có buổi trễ
  )
  select (select count(*) from late),
         jsonb_build_object('people', (select count(distinct user_id) from late), 'late_sessions', coalesce((select sum(late_sessions) from late), 0), 'late_hours', coalesce((select sum(late_hours) from late), 0)),
         coalesce((select jsonb_agg(jsonb_build_object('user_id', x.user_id, 'code', x.staff_code, 'role', x.role, 'name', x.name, 'branch_code', x.branch_code, 'late_sessions', x.late_sessions,
                                                       'late_hours', x.late_hours, 'done_sessions', x.done_sessions)
                                    order by x.late_hours desc, x.late_sessions desc, x.name, x.user_id)
                     from (select * from late order by late_hours desc, late_sessions desc, name, user_id
                            limit v_limit offset greatest(coalesce(p_offset, 0), 0)) x), '[]'::jsonb)
    into v_total, v_totals, v_rows;
  return jsonb_build_object('month', v_first, 'total', v_total, 'totals', v_totals, 'rows', v_rows);
end;
$function$;

-- app.report_teaching_hours(p_month date, p_branch_id uuid, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.report_teaching_hours(p_month date DEFAULT NULL::date, p_branch_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('REPORT', 'XEM');
  v_branch uuid := p_branch_id;
  v_branches uuid[]; -- mig 865: phạm vi hẹp = mọi cơ sở của mình khi không chọn cơ sở
  v_first date := date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date;
  v_next date := (date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date)) + interval '1 month')::date;
  v_limit integer := least(coalesce(p_limit, app.get_setting_int('list_page_size_default')), app.get_setting_int('list_page_size_max'));
  v_totals jsonb;
  v_total bigint;
  v_rows jsonb;
begin
  -- Luật quyền: phải có quyền Báo cáo · Xem; phạm vi hẹp hơn Toàn hệ thống chỉ xem cơ sở của mình.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem báo cáo.');
  end if;
  if v_scope <> 'TOAN_HE_THONG' then
    if v_branch is not null and not app.in_my_branches(v_branch) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xem được báo cáo của cơ sở mình.');
    end if;
    v_branches := (select app.my_branch_ids())::uuid[];
    if v_branch is null and cardinality(v_branches) = 1 then v_branch := v_branches[1]; end if;
    if v_branch is not null then v_branches := null; end if;
  end if;
  -- Luật R-GV-14: buổi Done trong tháng (theo ngày buổi) cho giáo viên và trợ giảng của buổi, theo thời lượng buổi (app.session_hours); buổi huỷ không tính.
  with agg as materialized (
    select p.user_id, s.branch_id, s.type_code, sum(app.session_hours(s.id)) as hours
      from app.class_session s
      cross join lateral (values (s.teacher_id), (s.assistant_id)) as p (user_id)
     where p.user_id is not null
       and s.status_code = 'DONE'
       and s.session_date >= v_first and s.session_date < v_next
       and (case when v_branch is not null then s.branch_id = v_branch else (v_branches is null or s.branch_id = any (v_branches)) end)
     group by p.user_id, s.branch_id, s.type_code
  ), ta as (
    select distinct r.user_id from app.user_role r where r.role_code = 'TA' and r.is_active and r.user_id in (select user_id from agg)
  ), per as (
    select a.user_id, a.branch_id, sum(a.hours) as hours,
           coalesce(sum(a.hours) filter (where a.type_code = 'CHINH'), 0) as h_chinh,
           coalesce(sum(a.hours) filter (where a.type_code = 'CUNG_CO'), 0) as h_cung_co,
           coalesce(sum(a.hours) filter (where a.type_code = 'HOC_BU'), 0) as h_hoc_bu,
           coalesce(sum(a.hours) filter (where a.type_code = 'BO_TRO'), 0) as h_bo_tro
      from agg a group by a.user_id, a.branch_id
  ), named as (
    select p.*, u.staff_code, app.staff_display_name(p.user_id) as name, b.code as branch_code,
           case when p.user_id in (select user_id from ta) then 'TRO_GIANG' else 'GIAO_VIEN' end as role
      from per p join app.user_account u on u.id = p.user_id join app.branch b on b.id = p.branch_id
  )
  select jsonb_build_object(
           'hours', coalesce((select sum(hours) from agg), 0),
           'teachers', (select count(distinct user_id) from agg where user_id not in (select user_id from ta)),
           'assistants', (select count(*) from ta),
           'by_type', jsonb_build_object('CHINH', coalesce((select sum(hours) from agg where type_code = 'CHINH'), 0),
                                         'CUNG_CO', coalesce((select sum(hours) from agg where type_code = 'CUNG_CO'), 0),
                                         'HOC_BU', coalesce((select sum(hours) from agg where type_code = 'HOC_BU'), 0),
                                         'BO_TRO', coalesce((select sum(hours) from agg where type_code = 'BO_TRO'), 0))),
         (select count(*) from named),
         coalesce((select jsonb_agg(jsonb_build_object('user_id', x.user_id, 'code', x.staff_code, 'name', x.name, 'role', x.role, 'branch_code', x.branch_code, 'hours', x.hours,
                                                       'by_type', jsonb_build_object('CHINH', x.h_chinh, 'CUNG_CO', x.h_cung_co, 'HOC_BU', x.h_hoc_bu, 'BO_TRO', x.h_bo_tro))
                                    order by x.staff_code nulls last, x.name, x.user_id, x.branch_code)
                     from (select * from named order by staff_code nulls last, name, user_id, branch_code
                            limit v_limit offset greatest(coalesce(p_offset, 0), 0)) x), '[]'::jsonb)
    into v_totals, v_total, v_rows;
  return jsonb_build_object('month', v_first, 'total', v_total, 'totals', v_totals, 'rows', v_rows);
end;
$function$;

-- app.session_day_attendance(p_filters jsonb, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.session_day_attendance(p_filters jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.session_read_scope();
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_date date := coalesce(nullif(p_filters ->> 'date', '')::date, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_teacher uuid := nullif(p_filters ->> 'teacher_id', '')::uuid;
  v_state text[] := case when jsonb_typeof(p_filters -> 'state') = 'array' then array(select jsonb_array_elements_text(p_filters -> 'state')) end;
  v_notice boolean := (p_filters ->> 'has_notice')::boolean;
  v_total bigint;
  v_rows jsonb;
begin
  -- Cờ theo cơ sở: phạm vi cơ sở bị chặn rõ ràng khi tắt; Admin chỉ thấy cơ sở đã bật (điều kiện ở f).
  if v_scope <> 'TOAN_HE_THONG' then
    perform app.require_feature('DIEM_DANH_TRONG_NGAY', app.current_branch_id());
  end if;
  with f as (
    select s.id, s.class_id, s.branch_id, s.session_no, s.start_time, s.end_time, s.status_code, s.teacher_id, s.room_id,
           a.total, a.ops, a.teacher, a.notice
      from app.class_session s
      cross join lateral (
        select count(*) as total,
               jsonb_build_object('CO_MAT', count(*) filter (where x.ops_status_code = 'CO_MAT'), 'DI_MUON', count(*) filter (where x.ops_status_code = 'DI_MUON'),
                                  'VANG_CO_PHEP', count(*) filter (where x.ops_status_code = 'VANG_CO_PHEP'), 'VANG_KHONG_PHEP', count(*) filter (where x.ops_status_code = 'VANG_KHONG_PHEP'),
                                  'CHUA', count(*) filter (where x.ops_status_code is null)) as ops,
               jsonb_build_object('CO_MAT', count(*) filter (where x.teacher_status_code = 'CO_MAT'), 'DI_MUON', count(*) filter (where x.teacher_status_code = 'DI_MUON'),
                                  'VANG_CO_PHEP', count(*) filter (where x.teacher_status_code = 'VANG_CO_PHEP'), 'VANG_KHONG_PHEP', count(*) filter (where x.teacher_status_code = 'VANG_KHONG_PHEP'),
                                  'CHUA', count(*) filter (where x.teacher_status_code is null)) as teacher,
               count(*) filter (where x.contact_reason_code = 'XIN_NGHI_HOC') as notice
          from app.session_attendance x where x.session_id = s.id and x.is_active) a
     where s.session_date = v_date and s.status_code not in ('HUY_KHONG_PHI', 'HUY_CO_PHI', 'DA_THAY')
       and (v_scope = 'TOAN_HE_THONG' or app.in_my_branches(s.branch_id))
       and app.feature_enabled('DIEM_DANH_TRONG_NGAY', s.branch_id)
       and (v_branch is null or s.branch_id = v_branch)
       and (v_teacher is null or s.teacher_id = v_teacher)
       and (v_notice is null or (a.notice > 0) = v_notice)
       and (v_state is null or (case when s.status_code = 'NHAP' then 'CHUA_CO_DANH_SACH'
                                     when a.total = 0 or a.total = (a.teacher ->> 'CHUA')::bigint then 'CHUA_GHI'
                                     when (a.teacher ->> 'CHUA')::bigint = 0 then 'GHI_DU' else 'GHI_DO' end) = any (v_state))
  ), page as (
    select * from f order by start_time, id limit v_limit offset v_offset
  )
  select (select count(*) from f),
         coalesce(jsonb_agg(jsonb_build_object(
           'session_id', p.id, 'class_id', p.class_id, 'class_code', c.code, 'session_no', p.session_no, 'branch_code', b.code,
           'start_time', to_char(p.start_time, 'HH24:MI'), 'end_time', to_char(p.end_time, 'HH24:MI'),
           'room_name', (select rm.name from app.room rm where rm.id = p.room_id), 'teacher_name', app.staff_display_name(p.teacher_id),
           'status_code', p.status_code, 'cskh_name', app.staff_display_name(c.cskh_id), 'total', p.total, 'ops', p.ops, 'teacher', p.teacher, 'notice', p.notice,
           'state', case when p.status_code = 'NHAP' then 'CHUA_CO_DANH_SACH'
                         when p.total = 0 or p.total = (p.teacher ->> 'CHUA')::bigint then 'CHUA_GHI'
                         when (p.teacher ->> 'CHUA')::bigint = 0 then 'GHI_DU' else 'GHI_DO' end)
           order by p.start_time, p.id), '[]'::jsonb)
    into v_total, v_rows
    from page p join app.class c on c.id = p.class_id join app.branch b on b.id = p.branch_id;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$function$;

-- app.session_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.session_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.session_read_scope();
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_from date := nullif(p_filters ->> 'date_from', '')::date;
  v_to date := nullif(p_filters ->> 'date_to', '')::date;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_teacher uuid := nullif(p_filters ->> 'teacher_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_status text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'status', '[]'::jsonb)));
  v_type text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'type_code', '[]'::jsonb)));
  v_no_teacher boolean := coalesce((p_filters ->> 'no_teacher')::boolean, false);
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  -- B-29-01: cùng bộ lọc nhãn với session_list.
  v_labels text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'labels', '[]'::jsonb)));
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật Đ35: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('date', 'class', 'branch', 'teacher', 'type', 'status'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (ngày, lớp, cơ sở, giáo viên, loại buổi, tình trạng).');
  end if;
  with f as not materialized (
    select s.*
      from app.class_session s
      join app.class c on c.id = s.class_id
     where s.status_code <> 'DA_THAY'
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
       and (v_branch is null or s.branch_id = v_branch)
       and (v_from is null or s.session_date >= v_from)
       and (v_to is null or s.session_date <= v_to)
       and (v_class is null or s.class_id = v_class)
       and (v_teacher is null or s.teacher_id = v_teacher)
       and (cardinality(v_status) = 0 or s.status_code = any (v_status))
       and (cardinality(v_type) = 0 or s.type_code = any (v_type))
       and (not v_no_teacher or s.teacher_id is null)
       and (v_q is null or c.search_text like '%' || v_q || '%')
       and (cardinality(v_labels) = 0 or (app.session_labels(s) -> 'codes') ?| v_labels)
  ), keyed as (
    select case v_f1 when 'date' then f.session_date::text when 'class' then f.class_id::text when 'branch' then f.branch_id::text
                     when 'teacher' then f.teacher_id::text when 'type' then f.type_code when 'status' then f.status_code end as k1,
           case v_f2 when 'date' then f.session_date::text when 'class' then f.class_id::text when 'branch' then f.branch_id::text
                     when 'teacher' then f.teacher_id::text when 'type' then f.type_code when 'status' then f.status_code end as k2
      from f
  ), grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.session_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.session_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.session_list(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.session_list(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'time_asc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.session_read_scope();
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_from date := nullif(p_filters ->> 'date_from', '')::date;
  v_to date := nullif(p_filters ->> 'date_to', '')::date;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_teacher uuid := nullif(p_filters ->> 'teacher_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_status text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'status', '[]'::jsonb)));
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_desc boolean := p_sort = 'time_desc';
  -- E65: loại buổi (mảng mã) và «chưa có giáo viên», dùng khi mở nhóm Group By.
  v_type text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'type_code', '[]'::jsonb)));
  v_no_teacher boolean := coalesce((p_filters ->> 'no_teacher')::boolean, false);
  -- B-29-01: lọc theo nhãn (mảng mã, có bất kỳ nhãn nào thì khớp; hợp đồng D-29-01).
  v_labels text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'labels', '[]'::jsonb)));
  v_result jsonb;
begin
  with f as not materialized (
    select s.*
      from app.class_session s
      join app.class c on c.id = s.class_id
     where s.status_code <> 'DA_THAY'
       -- Luật phạm vi: không phải toàn hệ thống thì chỉ thấy cơ sở của mình.
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
       and (v_branch is null or s.branch_id = v_branch)
       and (v_from is null or s.session_date >= v_from)
       and (v_to is null or s.session_date <= v_to)
       and (v_class is null or s.class_id = v_class)
       and (v_teacher is null or s.teacher_id = v_teacher)
       and (cardinality(v_status) = 0 or s.status_code = any (v_status))
       and (cardinality(v_type) = 0 or s.type_code = any (v_type))
       and (not v_no_teacher or s.teacher_id is null)
       and (v_q is null or c.search_text like '%' || v_q || '%')
       and (cardinality(v_labels) = 0 or (app.session_labels(s) -> 'codes') ?| v_labels)
  ), page as (
    select * from f
     order by case when v_desc then null else f.session_date end asc, case when v_desc then null else f.start_time end asc,
              case when v_desc then f.session_date end desc, case when v_desc then f.start_time end desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'id', p.id, 'session_date', p.session_date, 'start_time', to_char(p.start_time, 'HH24:MI'), 'end_time', to_char(p.end_time, 'HH24:MI'),
                      'class_id', c.id, 'class_code', c.code, 'subject_name', sub.name, 'branch_code', b.code, 'session_no', p.session_no,
                      'type_code', p.type_code, 'type_name', ty.name, 'teacher_name', t.display_name, 'room_name', r.name,
                      'status_code', p.status_code, 'status_name', st.name,
                      'note', case when p.status_code = 'DA_CHOT' then app.session_pending_reason(p.id)
                                 when p.status_code in ('HUY_CO_PHI', 'HUY_KHONG_PHI') then
                                   (select ci.name || coalesce(' · ' || p.cancel_note, '') from app.catalog_item ci
                                     where ci.catalog_code = 'SESSION_CANCEL_REASON' and ci.code = p.cancel_reason_code) end,
                      -- B-29-01: nhãn và tiến độ (app.session_labels, cùng hàm với cổng Giáo viên).
                      'labels', lb.v -> 'labels', 'progress', lb.v -> 'progress',
                      -- B-30-15 (GV2-08 cột «Hạn hoàn tất»): giờ kết thúc + teacher_session_complete_hours của cơ sở buổi; chỉ buổi Đã chốt, Done.
                      'complete_due_at', case when p.status_code in ('DA_CHOT', 'DONE') then
                                           ((p.session_date + p.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh')
                                           + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', p.branch_id)::integer) end)
                    order by case when v_desc then null else p.session_date end asc, case when v_desc then null else p.start_time end asc,
                             case when v_desc then p.session_date end desc, case when v_desc then p.start_time end desc, p.id)
               from page p
               join app.class c on c.id = p.class_id
               join app.branch b on b.id = p.branch_id
               join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
               join app.catalog_item ty on ty.catalog_code = p.type_catalog and ty.code = p.type_code
               join app.catalog_item st on st.catalog_code = p.status_catalog and st.code = p.status_code
               left join app.user_account t on t.id = p.teacher_id
               left join app.room r on r.id = p.room_id
               cross join lateral (select app.session_labels(p::app.class_session) as v) lb), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$function$;

-- app.session_pending_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.session_pending_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.session_read_scope();
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_kind text := nullif(p_filters ->> 'kind', '');
  v_teacher uuid := nullif(p_filters ->> 'teacher_id', '')::uuid;
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('teacher'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (giáo viên).');
  end if;
  with f as not materialized (
    select s.teacher_id,
           ((s.session_date + s.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh')
             + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', s.branch_id)::integer) as deadline
      from app.class_session s join app.class c on c.id = s.class_id
     where s.status_code = 'DA_CHOT'
       and ((s.session_date + s.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') <= now()
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
       and (v_branch is null or s.branch_id = v_branch)
       and (v_teacher is null or s.teacher_id = v_teacher)
       and (v_q is null or c.search_text like '%' || v_q || '%')
  ), g as (
    select * from f where v_kind is null or (v_kind = 'QUA_HAN' and f.deadline < now()) or (v_kind = 'CON_HAN' and f.deadline >= now())
  ), keyed as (
    select case v_f1 when 'teacher' then g.teacher_id::text end as k1,
           case v_f2 when 'teacher' then g.teacher_id::text end as k2
      from g
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', coalesce((select u.display_name from app.user_account u where u.id = nullif(g.k1, '')::uuid), 'Chưa có'),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else coalesce((select u.display_name from app.user_account u where u.id = nullif(g.k2, '')::uuid), 'Chưa có') end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.session_pending_list(p_filters jsonb, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.session_pending_list(p_filters jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.session_read_scope();
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_kind text := nullif(p_filters ->> 'kind', '');
  -- C96: giáo viên phụ trách buổi (canvas BUOI12); dùng để mở một nhóm Group By.
  v_teacher uuid := nullif(p_filters ->> 'teacher_id', '')::uuid;
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_result jsonb;
begin
  with f as not materialized (
    select s.*, c.code as class_code, c.subject_catalog, c.subject_code, c.search_text,
           ((s.session_date + s.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh')
             + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', s.branch_id)::integer) as deadline
      from app.class_session s join app.class c on c.id = s.class_id
     where s.status_code = 'DA_CHOT'
       and ((s.session_date + s.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') <= now()
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
       and (v_branch is null or s.branch_id = v_branch)
       and (v_teacher is null or s.teacher_id = v_teacher)
       and (v_q is null or c.search_text like '%' || v_q || '%')
  ), g as (
    select * from f where v_kind is null or (v_kind = 'QUA_HAN' and f.deadline < now()) or (v_kind = 'CON_HAN' and f.deadline >= now())
  ), page as (
    select * from g order by g.deadline, g.id limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from g),
           'rows', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'id', p.id, 'class_code', p.class_code, 'subject_name', sub.name, 'session_no', p.session_no, 'session_date', p.session_date,
                      'start_time', to_char(p.start_time, 'HH24:MI'), 'teacher_name', t.display_name, 'deadline', p.deadline,
                      'minutes_left', floor(extract(epoch from (p.deadline - now())) / 60)::integer, -- allow-number: 60 giây một phút
                      'reason', app.session_pending_reason(p.id)) order by p.deadline, p.id)
               from page p
               join app.catalog_item sub on sub.catalog_code = p.subject_catalog and sub.code = p.subject_code
               left join app.user_account t on t.id = p.teacher_id), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$function$;

-- app.session_visible(p_session_id uuid)
CREATE OR REPLACE FUNCTION app.session_visible(p_session_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from app.class_session s
     where s.id = p_session_id
       and case app.permission_scope('ATTENDANCE', 'XEM')
             when 'TOAN_HE_THONG' then true
             when 'CO_SO' then app.in_my_branches(s.branch_id)
             when 'DUOC_PHAN_CONG' then auth.uid() in (s.teacher_id, s.assistant_id)
             else false
           end);
$function$;

-- app.snooze_work(p_signal text, p_entity_id uuid, p_until timestamp with time zone, p_note text)
CREATE OR REPLACE FUNCTION app.snooze_work(p_signal text, p_entity_id uuid, p_until timestamp with time zone, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_my uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_window integer;
  v_until timestamptz;
  v_branch uuid;
  v_days integer;
  v_times integer;
  v_count integer;
begin
  if auth.uid() is null or not app.current_user_ready() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem việc của tôi.');
  end if;
  -- R1: việc chờ duyệt và buổi đang chờ điểm danh không được hoãn.
  if p_signal in ('APPROVAL', 'SESSION_NO_ATTENDANCE') then
    perform app.raise_error('HMT_VIEC_KHONG_HOAN', 'Việc chờ duyệt và buổi chưa điểm danh không được để sau.');
  end if;

  v_window := app.get_setting_int('work_now_window_hours', v_my);
  v_until := (((now() at time zone 'Asia/Ho_Chi_Minh')::date + app.get_setting_int('work_soon_days', v_my)::integer + 1)::timestamp
              at time zone 'Asia/Ho_Chi_Minh');
  select w.branch_id into v_branch
    from (
      select * from app.work_appointments(true, null, v_until, v_window) where p_signal = 'APPOINTMENT'
      union all select * from app.work_tests(true, null, v_until, v_window) where p_signal = 'TEST'
      union all select * from app.work_sessions(true, null, v_window) where p_signal = 'SESSION_PENDING'
      union all select * from app.work_absent_today(true, null) where p_signal = 'ABSENT_TODAY'
      union all select * from app.work_renewals(true, null) where p_signal = 'RENEWAL'
      union all select * from app.work_tickets_overdue(true, null) where p_signal = 'TICKET_OVERDUE'
      union all select * from app.work_debts_overdue(true, null) where p_signal = 'DEBT_OVERDUE'
    ) w
   where w.signal = p_signal and w.entity_id = p_entity_id
   limit 1;
  if v_branch is null then
    perform app.raise_error('HMT_VIEC_KHONG_CON', 'Việc này không còn trong danh sách việc của bạn.');
  end if;
  -- R1 (tiếp): buổi đã hết giờ mà chưa điểm danh cũng không được hoãn.
  if p_signal = 'SESSION_PENDING' and not exists (
       select from app.session_attendance a where a.session_id = p_entity_id and a.is_active and a.teacher_status_code is not null) then
    perform app.raise_error('HMT_VIEC_KHONG_HOAN', 'Việc chờ duyệt và buổi chưa điểm danh không được để sau.');
  end if;

  v_days := app.get_setting_int('work_snooze_max_days', v_branch);
  v_times := app.get_setting_int('work_snooze_max_times', v_branch);
  -- R2: hạn hiện lại.
  if p_until is null or p_until <= now() or p_until > now() + make_interval(days => v_days) then
    perform app.raise_error('HMT_HAN_DE_SAU_SAI', 'Hạn để sau phải sau lúc này và không quá ' || v_days || ' ngày.');
  end if;
  -- R3: số lần. Ghi một câu để hai lần bấm cùng lúc không vượt giới hạn.
  insert into app.work_snooze as z (user_id, signal, entity_id, snooze_until, note)
  select auth.uid(), p_signal, p_entity_id, p_until, nullif(btrim(p_note), '') where v_times >= 1
  on conflict (user_id, signal, entity_id) do update
    set snooze_until = excluded.snooze_until, note = excluded.note, snooze_count = z.snooze_count + 1
    where z.snooze_count < v_times
  returning z.snooze_count into v_count;
  if v_count is null then
    perform app.raise_error('HMT_HET_LUOT_DE_SAU', 'Việc này đã hết lượt để sau (tối đa ' || v_times || ' lần).');
  end if;
  return jsonb_build_object('snooze_until', p_until, 'snooze_count', v_count, 'remaining', greatest(v_times - v_count, 0));
end;
$function$;

-- app.student_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.student_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_grade smallint := nullif(p_filters ->> 'grade', '')::smallint;
  v_search text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh.');
  end if;
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('status', 'grade', 'branch'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (tình trạng, khối, cơ sở tiếp nhận).');
  end if;
  with f as not materialized (
    select s.grade, s.branch_id, app.student_status(s.id) as status_calc
      from app.student s
     where s.record_status = 'DANG_DUNG'
       and (v_scope = 'TOAN_HE_THONG'
            or (v_scope = 'DUOC_PHAN_CONG' and exists (select from app.enrollment e2 join app.enrollment_class ec2 on ec2.enrollment_id = e2.id
                                                        where e2.student_id = s.id and ec2.end_date is null and app.is_assigned_to_class(ec2.class_id)))
            or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches))))
       and (v_branch is null or s.branch_id = v_branch)
       and (v_grade is null or s.grade = v_grade)
       and (v_search is null or s.search_text like '%' || v_search || '%')
  ), g as (
    select * from f where cardinality(v_status) = 0 or f.status_calc = any (v_status)
  ), keyed as (
    select case v_f1 when 'status' then g.status_calc when 'grade' then g.grade::text when 'branch' then g.branch_id::text end as k1,
           case v_f2 when 'status' then g.status_calc when 'grade' then g.grade::text when 'branch' then g.branch_id::text end as k2
      from g
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.student_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.student_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.student_summary_base(p_student_id uuid)
CREATE OR REPLACE FUNCTION app.student_summary_base(p_student_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  s app.student;
  v_class app.class;
  v_care boolean;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  select * into s from app.student where id = p_student_id;
  if s.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy học sinh.');
  end if;
  if v_scope is null
     or (v_scope = 'DUOC_PHAN_CONG' and not app.student_assigned_to_me(s.id))
     or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and not app.in_my_branches(s.branch_id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh này.');
  end if;
  v_care := v_scope <> 'DUOC_PHAN_CONG';
  -- Lớp đang học: lớp của ghi danh còn hiệu lực, vào gần nhất.
  select c.* into v_class
    from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null join app.class c on c.id = ec.class_id
   where e.student_id = s.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
   order by ec.start_date desc, c.code limit 1;
  return jsonb_build_object(
    'branch_id', s.branch_id,
    'upsale_id', app.record_upsale(array[s.id]),
    'class', case when v_class.id is not null then jsonb_build_object('id', v_class.id, 'code', v_class.code,
               'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = v_class.subject_catalog and ci.code = v_class.subject_code)) end,
    'next_session', (select jsonb_build_object('session_date', cs.session_date, 'start_time', cs.start_time, 'branch_code', b.code)
                       from app.class_session cs join app.class c on c.id = cs.class_id join app.branch b on b.id = c.branch_id
                      where cs.class_id = v_class.id and cs.session_date >= v_today and cs.status_code = 'NHAP'
                      order by cs.session_date, cs.start_time limit 1),
    'hours_left', (select sum(app.enrollment_hours_balance(e.id)) from app.enrollment e
                    where e.student_id = s.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')),
    'expiring', exists (select from app.record_expiring(array[s.id])),
    'attendance', app.student_attendance_summary(s.id, s.branch_id),
    'last_score', (select jsonb_build_object('score', es.total_score, 'max_score', se.max_score, 'session_date', cs.session_date)
                     from app.exam_score es join app.session_attendance sa on sa.id = es.attendance_id
                     join app.class_session cs on cs.id = es.session_id left join app.session_exam se on se.session_id = es.session_id
                    where sa.student_id = s.id and es.graded order by cs.session_date desc, cs.start_time desc limit 1),
    'care_staff', case when v_care and v_class.cskh_id is not null then
        jsonb_build_object('name', app.staff_display_name(v_class.cskh_id), 'branch_code', (select b.code from app.branch b where b.id = v_class.branch_id)) end,
    'tickets', case when v_care then app.record_ticket_counts(null, s.id) end,
    'last_contact', app.record_last_contact('STUDENT', array[s.id]),
    'missing_review', app.record_missing_review(array[s.id], s.branch_id),
    'days_since_created', v_today - (s.created_at at time zone 'Asia/Ho_Chi_Minh')::date,
    'contact_visible', v_care and app.can_see_note_target('STUDENT', s.id),
    'stale_days', app.get_setting_int('contact_stale_days', s.branch_id),
    'absence_limit', app.get_setting_int('absence_streak_sessions', s.branch_id));
end;
$function$;

-- app.teacher_class_tickets(p_limit integer, p_offset integer, p_class_id uuid, p_filter text)
CREATE OR REPLACE FUNCTION app.teacher_class_tickets(p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0, p_class_id uuid DEFAULT NULL::uuid, p_filter text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_statuses text[] := app.teacher_ticket_filter_statuses(p_filter);
  v_admin boolean;
  v_me uuid := (select auth.uid());
  v_classes uuid[];
  v_total bigint;
  v_rows jsonb;
  v_counts jsonb;
begin
  if not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng xem được ticket lớp mình.');
  end if;
  perform app.require_feature('AFTERSALE', app.current_branch_id());
  if p_filter is not null and v_statuses is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Bộ lọc trạng thái không có.');
  end if;
  v_admin := app.has_role_or_admin('{}');
  -- 764: tập lớp của tôi tính MỘT lần, cùng định nghĩa app.is_assigned_to_class (khung giờ đang hiệu lực hoặc buổi bất kỳ tôi dạy
  -- chính/trợ giảng), thay gọi hàm đó cho từng ticket. Ticket lọc bằng chỉ mục ticket_class_idx/ticket_created_by_idx.
  if not v_admin then
    v_classes := array(select sl.class_id from app.class_slot sl where sl.is_active and (sl.teacher_id = v_me or sl.assistant_id = v_me)
                       union
                       select s.class_id from app.class_session s where s.teacher_id = v_me or s.assistant_id = v_me);
  end if;
  with scope as materialized (
    select t from app.ticket t
     -- Phạm vi như migration 741: Admin mọi ticket gắn lớp hoặc do giáo viên báo; giáo viên, trợ giảng ticket mình tạo và ticket lớp mình.
     where (p_class_id is null or t.class_id = p_class_id)
       and case when v_admin then t.class_id is not null or t.ticket_type = 'GV'
                else app.in_my_branches(t.branch_id)
                     and (t.created_by = v_me or t.class_id = any (v_classes)) end
  ), f as (
    -- Luật khung GV2-06: chip lọc theo nhóm trạng thái.
    select s.t from scope s where v_statuses is null or (s.t).status_code = any (v_statuses)
  ), page as (
    select * from f order by (t).created_at desc, (t).id limit v_limit offset v_offset
  )
  select (select count(*) from f),
         coalesce(jsonb_agg(app.ticket_row(p.t)
           || jsonb_build_object(
                'class_code', (select k.code from app.class k where k.id = (p.t).class_id),
                'student_name', (select s.full_name from app.student s where s.id = (p.t).student_id),
                'nature_code', (select c.nature_code from app.ticket_category c where c.code = (p.t).category_code),
                'session', app.ticket_session_json((p.t).id),
                -- R-GV-25: chỉ người tạo, người được giao (và Admin) mở được chi tiết có trao đổi.
                'can_open', v_admin or v_me = (p.t).created_by or v_me is not distinct from (p.t).assignee_id)
           order by (p.t).created_at desc, (p.t).id), '[]'::jsonb),
         (select coalesce(jsonb_object_agg(x.status_code, x.n), '{}'::jsonb)
            from (select (s.t).status_code, count(*) as n from scope s group by (s.t).status_code) x)
    into v_total, v_rows, v_counts
    from page p;
  return jsonb_build_object('total', v_total, 'rows', v_rows, 'status_counts', v_counts);
end;
$function$;

-- app.teacher_create_ticket(p_data jsonb)
CREATE OR REPLACE FUNCTION app.teacher_create_ticket(p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_class uuid := nullif(p_data ->> 'class_id', '')::uuid;
  v_student uuid := nullif(p_data ->> 'student_id', '')::uuid;
  v_session uuid := nullif(p_data ->> 'session_id', '')::uuid;
  v_reason_code text := nullif(btrim(p_data ->> 'reason_code'), '');
  k app.class;
  v_target text;
  v_att uuid;
  v_result jsonb;
begin
  if not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng tạo được ticket giáo viên.');
  end if;
  -- 757 (Ra soát, Tester 22:55): «Báo vận hành» (GV_10_07) chỉ gửi qua app.teacher_report_session_ops, nơi kiểm giáo viên của buổi,
  -- buổi Nháp, tới giờ học, hạn theo tham số và chống trùng; gửi thẳng ở đây sẽ bỏ qua các luật đó và chiếm chỗ ticket_ops_report_open_uidx.
  if p_data ->> 'category_code' = 'GV_10_07' then
    perform app.raise_error('HMT_TICKET_NHOM_SAI', 'Báo vận hành gửi từ màn Buổi dạy (nút «Báo vận hành»), không tạo ở form ticket.');
  end if;
  if v_class is not null then
    select * into k from app.class where id = v_class;
    -- Luật R-CS-10: lớp phải thuộc cơ sở của người tạo và người tạo được phân công ở lớp đó.
    if k.id is null or (not app.has_role_or_admin('{}')
       and (not app.in_my_branches(k.branch_id) or not app.is_assigned_to_class(k.id))) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ tạo ticket cho lớp mình được phân công.');
    end if;
    if v_student is not null and not exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                                              where ec.class_id = k.id and ec.end_date is null and e.student_id = v_student) then
      perform app.raise_error('HMT_EM_KHONG_TRONG_LOP', 'Học sinh này không đang học trong lớp đã chọn.');
    end if;
  elsif v_student is not null or v_session is not null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn lớp trước khi chọn buổi hoặc học sinh.');
  end if;
  -- Luật C-30-23 (ô Buổi): buổi phải thuộc lớp đã chọn; buổi Huỷ không gắn được.
  if v_session is not null and not exists (select from app.class_session s where s.id = v_session and s.class_id = k.id
                                                                            and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')) then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Buổi đã chọn không thuộc lớp này hoặc đã huỷ.');
  end if;
  -- Luật BA 7.6: nhóm con «Sửa điểm danh», «Sửa nhận xét» gắn buổi + học sinh; kiểm trước khi tạo ticket.
  select c.edit_target into v_target from app.ticket_category c
   where c.code = nullif(p_data ->> 'category_code', '') and c.kind = 'SUBGROUP' and c.ticket_type = 'GV' and c.is_active;
  if v_target is not null then
    if v_class is null then
      perform app.raise_error('HMT_THIEU_THONG_TIN', 'Ticket sửa sau Done cần chọn lớp, buổi và học sinh.');
    end if;
    v_att := app.check_session_edit_target(v_session, v_student, v_class, v_target);
    -- 757: lý do chọn từ danh mục SESSION_EDIT_REASON (hộp thoại GV2-01 bắt buộc ở giao diện; form GV-14 của 755 chưa có ô này nên không bắt buộc ở DB).
    if v_reason_code is not null then
      perform app.assert_catalog_code_active('SESSION_EDIT_REASON', v_reason_code);
    end if;
  end if;
  -- Ticket thuộc cơ sở của lớp (Admin tạo cho lớp cơ sở khác); giáo viên vốn cùng cơ sở nên không đổi.
  v_result := app.create_ticket(p_data || jsonb_build_object('ticket_type', 'GV', 'channel_code', 'GIAO_VIEN_BAO')
    || case when k.id is not null then jsonb_build_object('branch_id', k.branch_id) else '{}'::jsonb end);
  if v_session is not null then
    update app.ticket set session_id = v_session where id = (v_result ->> 'id')::uuid;
  end if;
  if v_target is not null then
    insert into app.session_edit_request (ticket_id, session_id, attendance_id, student_id, branch_id, target, reason, reason_code)
    values ((v_result ->> 'id')::uuid, v_session, v_att, v_student, k.branch_id, v_target, btrim(p_data ->> 'description'), v_reason_code);
  end if;
  return v_result;
end;
$function$;

-- app.teacher_reminders()
CREATE OR REPLACE FUNCTION app.teacher_reminders()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('ATTENDANCE', 'XEM');
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_max_hours integer;
  v_days integer;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO', 'DUOC_PHAN_CONG') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem việc cần nhắc của giáo viên.');
  end if;
  -- Luật cửa sổ quét: theo hạn hoàn tất lớn nhất, không viết cứng số ngày.
  select max(x.v::integer) into v_max_hours
    from (select d.value as v from app.setting_def d where d.key = 'teacher_session_complete_hours'
          union all
          select b.value from app.setting_branch b where b.setting_key = 'teacher_session_complete_hours' and b.is_active) x;
  v_days := ceil(coalesce(v_max_hours, 0) / 24.0)::integer + 1; -- allow-number: 24 giờ một ngày; +1 ngày cho buổi kết thúc cuối ngày
  return (
    with ses as (
      select s.*, app.session_reminders(s) as r
        from app.class_session s
       where s.status_code = 'DA_CHOT' and s.session_date between v_today - v_days and v_today
         and case v_scope
               when 'TOAN_HE_THONG' then true
               when 'CO_SO' then app.in_my_branches(s.branch_id)
               else auth.uid() in (s.teacher_id, s.assistant_id)
             end
    ), item as (
      select person.id as person_id, x.value || jsonb_build_object('session_id', ses.id, 'class_code', c.code,
               'session_date', ses.session_date, 'start_time', ses.start_time) as item
        from ses
        join app.class c on c.id = ses.class_id
        cross join lateral (values (ses.teacher_id), (ses.assistant_id)) as person (id)
        cross join lateral jsonb_array_elements(ses.r) x
       where jsonb_array_length(ses.r) > 0 and person.id is not null
         and (v_scope <> 'DUOC_PHAN_CONG' or person.id = auth.uid())
    )
    select coalesce(jsonb_agg(jsonb_build_object('teacher_id', g.person_id, 'teacher_name', app.staff_display_name(g.person_id), 'items', g.items)
                              order by app.staff_display_name(g.person_id), g.person_id), '[]'::jsonb)
      from (select person_id, jsonb_agg(item order by (item ->> 'overdue')::boolean desc, (item ->> 'due_at')::timestamptz) as items
              from item group by person_id) g
  );
end;
$function$;

-- app.teacher_ticket_list(p_limit integer, p_offset integer, p_class_id uuid, p_filter text, p_search text, p_ticket_type text, p_group_code text, p_status_codes text[], p_priority_code text, p_from date, p_to date, p_group_by text)
CREATE OR REPLACE FUNCTION app.teacher_ticket_list(p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0, p_class_id uuid DEFAULT NULL::uuid, p_filter text DEFAULT NULL::text, p_search text DEFAULT NULL::text, p_ticket_type text DEFAULT NULL::text, p_group_code text DEFAULT NULL::text, p_status_codes text[] DEFAULT NULL::text[], p_priority_code text DEFAULT NULL::text, p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date, p_group_by text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_statuses text[] := app.teacher_ticket_filter_statuses(p_filter);
  v_search text := nullif(app.fold_text(btrim(coalesce(p_search, ''))), '');
  v_admin boolean;
  v_me uuid := (select auth.uid());
  v_classes uuid[];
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
  -- 764: tập lớp của tôi tính MỘT lần, cùng định nghĩa app.is_assigned_to_class (khung giờ đang hiệu lực hoặc buổi bất kỳ tôi dạy
  -- chính/trợ giảng), thay gọi hàm đó cho từng ticket. Ticket lọc bằng chỉ mục ticket_class_idx/ticket_created_by_idx.
  if not v_admin then
    v_classes := array(select sl.class_id from app.class_slot sl where sl.is_active and (sl.teacher_id = v_me or sl.assistant_id = v_me)
                       union
                       select s.class_id from app.class_session s where s.teacher_id = v_me or s.assistant_id = v_me);
  end if;
  with scope as materialized (
    select t from app.ticket t
     -- Phạm vi như migration 741, 750: Admin mọi ticket gắn lớp hoặc do giáo viên báo; giáo viên, trợ giảng ticket mình tạo và ticket lớp mình.
     where (p_class_id is null or t.class_id = p_class_id)
       and case when v_admin then t.class_id is not null or t.ticket_type = 'GV'
                else app.in_my_branches(t.branch_id)
                     and (t.created_by = v_me or t.class_id = any (v_classes)) end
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
$function$;

-- app.teaching_hours_view(p_month date, p_branch_id uuid, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.teaching_hours_view(p_month date DEFAULT NULL::date, p_branch_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('REPORT', 'XEM');
  v_first date := date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date;
  v_limit integer := least(coalesce(p_limit, app.get_setting_int('list_page_size_default')), app.get_setting_int('list_page_size_max'));
  v_branch_codes text[];
  v_close app.teaching_hours_close;
  v_live jsonb;
  v_totals jsonb;
  v_total bigint;
  v_rows jsonb;
begin
  -- Luật quyền (giống báo cáo xem): Báo cáo · Xem; phạm vi hẹp chỉ cơ sở mình.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem báo cáo.');
  end if;
  select * into v_close from app.teaching_hours_close where month = v_first;
  if not found then
    -- Chưa chốt: số liệu sống (hàm gốc tự kiểm phạm vi cơ sở), có cờ chưa chốt.
    v_live := app.report_teaching_hours(v_first, p_branch_id, v_limit, p_offset);
    return v_live || jsonb_build_object('closed', null);
  end if;
  if v_scope <> 'TOAN_HE_THONG' then
    if p_branch_id is not null and not app.in_my_branches(p_branch_id) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xem được báo cáo của cơ sở mình.');
    end if;
    select array_agg(code) into v_branch_codes from app.branch where id = any ((select app.my_branch_ids())::uuid[]) and (p_branch_id is null or id = p_branch_id);
  elsif p_branch_id is not null then
    select array_agg(code) into v_branch_codes from app.branch where id = p_branch_id;
  end if;
  -- Tháng đã chốt: đọc từ ảnh chụp, lọc cơ sở rồi tổng hợp lại như báo cáo sống.
  with snap as (
    select x.* from jsonb_to_recordset(v_close.snapshot -> 'rows')
      as x (user_id uuid, code text, name text, role text, branch_code text, hours numeric, by_type jsonb)
     where v_branch_codes is null or x.branch_code = any (v_branch_codes)
  )
  select jsonb_build_object(
           'hours', coalesce((select sum(hours) from snap), 0),
           'teachers', (select count(distinct user_id) from snap where role = 'GIAO_VIEN'),
           'assistants', (select count(distinct user_id) from snap where role = 'TRO_GIANG'),
           'by_type', jsonb_build_object(
             'CHINH', coalesce((select sum((by_type ->> 'CHINH')::numeric) from snap), 0),
             'CUNG_CO', coalesce((select sum((by_type ->> 'CUNG_CO')::numeric) from snap), 0),
             'HOC_BU', coalesce((select sum((by_type ->> 'HOC_BU')::numeric) from snap), 0),
             'BO_TRO', coalesce((select sum((by_type ->> 'BO_TRO')::numeric) from snap), 0))),
         (select count(*) from snap),
         coalesce((select jsonb_agg(jsonb_build_object('user_id', y.user_id, 'code', y.code, 'name', y.name, 'role', y.role, 'branch_code', y.branch_code,
                                                       'hours', y.hours, 'by_type', y.by_type)
                                    order by y.code nulls last, y.name, y.user_id, y.branch_code)
                     from (select * from snap order by code nulls last, name, user_id, branch_code
                            limit v_limit offset greatest(coalesce(p_offset, 0), 0)) y), '[]'::jsonb)
    into v_totals, v_total, v_rows;
  return jsonb_build_object('month', v_first, 'total', v_total, 'totals', v_totals, 'rows', v_rows,
                            'closed', jsonb_build_object('closed_at', v_close.closed_at, 'closed_by_name', app.staff_display_name(v_close.closed_by)));
end;
$function$;

-- app.ticket_visible(p_branch_id uuid, p_created_by uuid, p_assignee_id uuid)
CREATE OR REPLACE FUNCTION app.ticket_visible(p_branch_id uuid, p_created_by uuid, p_assignee_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case app.permission_scope('TICKET', 'XEM')
           when 'TOAN_HE_THONG' then true
           when 'CO_SO' then app.in_my_branches(p_branch_id)
           when 'DUOC_PHAN_CONG' then (select auth.uid()) in (p_created_by, p_assignee_id)
           else false end;
$function$;

-- app.week_sessions(p_branch_id uuid, p_from date, p_to date)
CREATE OR REPLACE FUNCTION app.week_sessions(p_branch_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('CLASS', 'XEM');
begin
  if v_scope is null
     or (v_scope = 'CO_SO' and not app.in_my_branches(p_branch_id))
     or (v_scope = 'DUOC_PHAN_CONG') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lịch tuần của cơ sở này.');
  end if;
  if p_to < p_from or p_to - p_from > 13 then -- allow-number: tối đa 14 ngày một lần xem lịch tuần
    perform app.raise_error('HMT_THAM_SO_SAI', 'Khoảng ngày xem lịch không hợp lệ (tối đa 14 ngày).');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'session_id', s.id, 'class_id', c.id, 'class_code', c.code, 'group_id', c.group_id,
             'session_date', s.session_date, 'start_time', s.start_time, 'end_time', s.end_time,
             'status_code', s.status_code, 'type_code', s.type_code,
             'teacher_name', app.staff_display_name(s.teacher_id), 'assistant_name', app.staff_display_name(s.assistant_id),
             'room_id', s.room_id, 'room_name', (select r.name from app.room r where r.id = s.room_id),
             'room_clash', s.room_id is not null and exists (
                select from app.class_session o
                 where o.id <> s.id and o.room_id = s.room_id and o.session_date = s.session_date and o.status_code in ('NHAP', 'DA_CHOT', 'DONE')
                   and o.start_time < s.end_time and o.end_time > s.start_time
                   and not (o.class_id in (select c2.id from app.class c2 where c2.group_id is not null and c2.group_id = c.group_id))),
             'teacher_clash', s.teacher_id is not null and exists (
                select from app.class_session o
                 where o.id <> s.id and o.teacher_id = s.teacher_id and o.session_date = s.session_date and o.status_code in ('NHAP', 'DA_CHOT', 'DONE')
                   and o.start_time < s.end_time and o.end_time > s.start_time
                   and not (o.class_id in (select c2.id from app.class c2 where c2.group_id is not null and c2.group_id = c.group_id))))
           order by s.session_date, s.start_time, c.code)
      from app.class_session s join app.class c on c.id = s.class_id
     where s.branch_id = p_branch_id and s.session_date between p_from and p_to and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')), '[]'::jsonb);
end;
$function$;

-- app.work_absent_today(p_mine boolean, p_branch uuid)
CREATE OR REPLACE FUNCTION app.work_absent_today(p_mine boolean, p_branch uuid)
 RETURNS SETOF app.work_item
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('ATTENDANCE', 'SUA');
  v_my uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_me uuid := auth.uid();
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    return;
  end if;
  return query
  select 'ABSENT_TODAY', 'SESSION_ATTENDANCE', sa.id, st.parent_id, null::text, 'NOW',
         st.full_name || ' vắng · lớp ' || c.code, 'Vắng hôm nay, chưa ghi lý do liên hệ',
         ((s.session_date + s.start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh'), 'CONTACT_ABSENT', c.cskh_id, s.branch_id
    from app.class_session s
    join app.session_attendance sa on sa.session_id = s.id and sa.is_active
    join app.class c on c.id = s.class_id
    join app.student st on st.id = sa.student_id
   where s.session_date = v_today and s.status_code = 'DA_CHOT'
     and coalesce(sa.teacher_status_code, sa.ops_status_code) in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP')
     and sa.contact_reason_code is null
     and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
     and (p_branch is null or s.branch_id = p_branch)
     and (not p_mine or c.cskh_id = v_me);
end;
$function$;

-- app.work_appointments(p_mine boolean, p_branch uuid, p_until timestamp with time zone, p_window integer)
CREATE OR REPLACE FUNCTION app.work_appointments(p_mine boolean, p_branch uuid, p_until timestamp with time zone, p_window integer)
 RETURNS SETOF app.work_item
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('APPOINTMENT', 'XEM');
  v_my uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_me uuid := auth.uid();
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    return;
  end if;
  return query
  select 'APPOINTMENT', 'APPOINTMENT', a.id, coalesce(l.parent_id, o.parent_id, s.parent_id, a.parent_id, st2.parent_id),
         case when coalesce(l.parent_id, o.parent_id, s.parent_id, a.parent_id, st2.parent_id) is null then l.parent_phone end,
         app.work_urgency(a.scheduled_at, p_window), a.title,
         case when a.scheduled_at < now() then 'Lịch hẹn đã quá giờ' else 'Lịch hẹn sắp tới giờ' end,
         a.scheduled_at, 'COMPLETE_APPOINTMENT', a.owner_id, a.branch_id
    from app.appointment a
    left join app.lead l on l.id = a.lead_id
    left join app.opportunity o on o.id = a.opportunity_id
    left join app.student_test t on t.id = a.student_test_id
    left join app.student s on s.id = t.student_id
    left join app.student st2 on st2.id = a.student_id
   where a.status = 'CHUA_LAM' and a.scheduled_at < p_until
     and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and a.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and a.branch_id = any (v_my_branches)))
     and (p_branch is null or a.branch_id = p_branch)
     and (not p_mine or a.owner_id = v_me)
     and not (a.is_auto_reminder and t.status_code = 'DRAFT');
end;
$function$;

-- app.work_debts_overdue(p_mine boolean, p_branch uuid)
CREATE OR REPLACE FUNCTION app.work_debts_overdue(p_mine boolean, p_branch uuid)
 RETURNS SETOF app.work_item
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('SALES_ORDER', 'XEM');
  v_my uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_me uuid := auth.uid();
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    return;
  end if;
  return query
  with o as (
    select so.id, so.code, so.branch_id, so.parent_id, so.created_by
      from app.sales_order so
     where so.status_code = 'DA_DUYET' and so.fee_transferred_at is null
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and so.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and so.branch_id = any (v_my_branches)))
       and (p_branch is null or so.branch_id = p_branch)
       and (not p_mine or so.created_by = v_me)
       and exists (select from app.sales_order_installment i where i.order_id = so.id and i.due_date < v_today)
  )
  select 'DEBT_OVERDUE', 'SALES_ORDER', o.id, o.parent_id, null::text, 'NOW',
         'Công nợ ' || o.code,
         'Quá hạn ' || (v_today - d.first_due) || ' ngày, còn ' || replace(to_char(d.owed, 'FM999G999G999G999'), ',', '.') || ' đ',
         (d.first_due::timestamp at time zone 'Asia/Ho_Chi_Minh'), 'OPEN_ORDER', o.created_by, o.branch_id
    from o
   cross join lateral (
     select coalesce(sum(m.amount), 0)::bigint as paid from app.money_in m where m.order_id = o.id
   ) p
   cross join lateral (
     select min(c.due_date) as first_due,
            sum(c.amount - greatest(least(c.amount, p.paid - c.before), 0))::bigint as owed
       from (
         select i.due_date, i.amount,
                coalesce(sum(i.amount) over (order by i.seq rows between unbounded preceding and 1 preceding), 0) as before
           from app.sales_order_installment i
          where i.order_id = o.id and i.due_date is not null
       ) c
      where c.due_date < v_today and c.amount > greatest(least(c.amount, p.paid - c.before), 0)
   ) d
   where d.first_due is not null;
end;
$function$;

-- app.work_renewals(p_mine boolean, p_branch uuid)
CREATE OR REPLACE FUNCTION app.work_renewals(p_mine boolean, p_branch uuid)
 RETURNS SETOF app.work_item
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('UPSALE', 'XEM');
  v_my uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_me uuid := auth.uid();
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    return;
  end if;
  return query
  with th as materialized (
    select br.id, app.get_setting_numeric('upsale_hours_left_threshold', br.id) as hours,
           app.get_setting_int('upsale_days_left_threshold', br.id)::integer as days
      from app.branch br
  )
  select 'RENEWAL', 'UPSALE_TICKET', u.id, u.parent_id, null::text,
         case when u.expected_end_date <= v_today or u.hours_left <= 0 then 'NOW' else 'SOON' end,
         'Tái tục ' || u.code || ' · ' || st.full_name,
         concat_ws(', ', 'Sắp hết giờ', 'còn ' || trim_scale(u.hours_left) || ' giờ', 'dự kiến hết ' || to_char(u.expected_end_date, 'DD/MM/YYYY')),
         (u.expected_end_date::timestamp at time zone 'Asia/Ho_Chi_Minh'), 'OPEN_RENEWAL', u.owner_id, u.branch_id
    from app.upsale_ticket u
    join app.student st on st.id = u.student_id
    join th on th.id = u.branch_id
   where u.closed_at is null
     and (u.hours_left <= th.hours or u.expected_end_date <= v_today + th.days)
     and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and u.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and u.branch_id = any (v_my_branches)))
     and (p_branch is null or u.branch_id = p_branch)
     and (not p_mine or u.owner_id = v_me);
end;
$function$;

-- app.work_sessions(p_mine boolean, p_branch uuid, p_window integer)
CREATE OR REPLACE FUNCTION app.work_sessions(p_mine boolean, p_branch uuid, p_window integer)
 RETURNS SETOF app.work_item
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('SESSION', 'XEM');
  v_my uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_me uuid := auth.uid();
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_time time := (now() at time zone 'Asia/Ho_Chi_Minh')::time;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    return;
  end if;
  return query
  -- Tham số theo cơ sở đọc MỘT lần mỗi cơ sở (không gọi cho từng buổi).
  with th as materialized (
    select br.id, make_interval(hours => app.get_setting_int('teacher_session_complete_hours', br.id)::integer) as complete_within,
           app.feature_enabled('DIEM_DANH_TRONG_NGAY', br.id) as day_attendance
      from app.branch br
  ), f as (
    select s.id, s.branch_id, s.session_no, s.session_date, s.start_time, s.teacher_id, c.code as class_code,
           ((s.session_date + s.start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') as starts_at,
           ((s.session_date + s.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') as ends_at
      from app.class_session s join app.class c on c.id = s.class_id
     where s.status_code = 'DA_CHOT' and s.session_date <= v_today
       and (s.session_date < v_today or s.start_time <= v_time)
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
       and (p_branch is null or s.branch_id = p_branch)
       and (not p_mine or v_me in (s.teacher_id, s.assistant_id, c.cskh_id))
  )
  select 'SESSION_PENDING', 'SESSION', f.id, null::uuid, null::text, app.work_urgency(d.deadline, p_window),
         'Buổi ' || f.session_no || ' lớp ' || f.class_code, 'Buổi đã hết giờ, chưa hoàn tất', d.deadline,
         'COMPLETE_SESSION', f.teacher_id, f.branch_id
    from f
    join th on th.id = f.branch_id
    cross join lateral (select f.ends_at + th.complete_within as deadline) d
   where f.ends_at <= now()
  union all
  select 'SESSION_NO_ATTENDANCE', 'SESSION', f.id, null::uuid, null::text, 'NOW',
         'Buổi ' || f.session_no || ' lớp ' || f.class_code, 'Buổi đang diễn ra, chưa điểm danh', f.starts_at,
         'TAKE_ATTENDANCE', f.teacher_id, f.branch_id
    from f
    join th on th.id = f.branch_id
   where f.ends_at > now() and th.day_attendance
     and not exists (select from app.session_attendance a where a.session_id = f.id and a.is_active and a.teacher_status_code is not null);
end;
$function$;

-- app.work_tasks_to_execute(p_mine boolean, p_branch uuid)
CREATE OR REPLACE FUNCTION app.work_tasks_to_execute(p_mine boolean, p_branch uuid)
 RETURNS SETOF app.work_item
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('TICKET', 'THUC_HIEN');
  v_my uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_me uuid := auth.uid();
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    return;
  end if;
  return query
  select 'TASK_EXECUTE', 'TICKET_TASK', k.id, t.parent_id, null::text, 'TODAY',
         'Phiếu ' || k.code || coalesce(' · ' || s.full_name, ''), 'Đã duyệt, chờ thực hiện', k.approved_at,
         'OPEN_TASK', k.created_by, k.branch_id
    from app.ticket_task k
    join app.ticket t on t.id = k.ticket_id
    left join app.student s on s.id = t.student_id
   where k.status_code = 'DA_DUYET'
     and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and k.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and k.branch_id = any (v_my_branches)))
     and (p_branch is null or k.branch_id = p_branch)
     and (not p_mine or k.created_by = v_me or not app.user_can_execute_ticket_task(k.created_by, k.branch_id));
end;
$function$;

-- app.work_tests(p_mine boolean, p_branch uuid, p_until timestamp with time zone, p_window integer)
CREATE OR REPLACE FUNCTION app.work_tests(p_mine boolean, p_branch uuid, p_until timestamp with time zone, p_window integer)
 RETURNS SETOF app.work_item
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('STUDENT_TEST', 'XEM');
  v_my uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_me uuid := auth.uid();
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    return;
  end if;
  return query
  select 'TEST', 'STUDENT_TEST', t.id, s.parent_id, null::text, app.work_urgency(t.scheduled_at, p_window),
         'Kiểm tra đầu vào ' || t.code || ' · ' || s.full_name,
         case when t.scheduled_at < now() then 'Quá giờ kiểm tra, phiếu chưa bắt đầu' else 'Sắp tới giờ kiểm tra' end,
         t.scheduled_at, 'OPEN_TEST', t.owner_id, t.branch_id
    from app.student_test t
    join app.student s on s.id = t.student_id
   where t.status_code = 'DRAFT' and t.scheduled_at < p_until
     and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and t.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and t.branch_id = any (v_my_branches)))
     and (p_branch is null or t.branch_id = p_branch)
     and (not p_mine or t.owner_id = v_me);
end;
$function$;

-- app.work_tickets_overdue(p_mine boolean, p_branch uuid)
CREATE OR REPLACE FUNCTION app.work_tickets_overdue(p_mine boolean, p_branch uuid)
 RETURNS SETOF app.work_item
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('TICKET', 'XEM');
  v_my uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_me uuid := auth.uid();
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO', 'DUOC_PHAN_CONG') then
    return;
  end if;
  return query
  select 'TICKET_OVERDUE', 'TICKET', t.id, t.parent_id, null::text, 'NOW',
         'Ticket ' || t.code || ' · ' || t.title, 'Ticket quá hạn xử lý', t.resolve_due_at,
         'OPEN_TICKET', t.assignee_id, t.branch_id
    from app.ticket t
   where t.status_code not in ('DA_XU_LY', 'DA_DONG', 'DA_HUY') and t.resolve_due_at < now()
     and (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and t.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and t.branch_id = any (v_my_branches)))
          or (v_scope = 'DUOC_PHAN_CONG' and (t.created_by = v_me or t.assignee_id = v_me)))
     and (p_branch is null or t.branch_id = p_branch)
     and (not p_mine or t.assignee_id = v_me);
end;
$function$;

-- app.list_ticket_assignees(uuid)
CREATE OR REPLACE FUNCTION app.list_ticket_assignees(p_branch_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(id uuid, display_name text, role_names text[])
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_branch uuid := coalesce(p_branch_id, app.current_branch_id());
begin
  perform app.assert_can('TICKET', 'SUA', v_branch);
  return query
    select u.id, u.display_name,
           array(select r.name from app.user_role ur join app.role r on r.code = ur.role_code
                  where ur.user_id = u.id and ur.is_active and 'crm' = any (r.portals) order by r.sort_order)
      from app.user_account u
     where app.user_in_branch(u.id, v_branch) and not u.is_locked and u.student_code is null and u.parent_code is null
       and exists (select from app.user_role ur join app.role r on r.code = ur.role_code
                    where ur.user_id = u.id and ur.is_active and 'crm' = any (r.portals))
     order by u.display_name, u.id
     limit app.get_setting_int('list_page_size_max');
end;
$function$;

-- app.list_upsale_assignees(uuid)
CREATE OR REPLACE FUNCTION app.list_upsale_assignees(p_ticket_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_branch uuid;
begin
  select branch_id into v_branch from app.upsale_ticket where id = p_ticket_id;
  if v_branch is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu tái tục.');
  end if;
  perform app.assert_can('UPSALE', 'GIAO_VIEC', v_branch);
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.display_name) order by x.display_name, x.id)
                     from (select u.id, u.display_name from app.user_account u
                            where app.user_in_branch(u.id, v_branch) and not u.is_locked and u.student_code is null and u.parent_code is null
                              and exists (select from app.user_role ur join app.role r on r.code = ur.role_code
                                           where ur.user_id = u.id and ur.is_active and 'crm' = any (r.portals))
                            order by u.display_name, u.id limit app.get_setting_int('list_page_size_max')) x), '[]'::jsonb);
end;
$function$;

-- app.user_can_at_branch(uuid,text,text,uuid)
CREATE OR REPLACE FUNCTION app.user_can_at_branch(p_user_id uuid, p_module text, p_action text, p_branch_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select from app.user_account a
      join app.user_role ur on ur.user_id = a.id and ur.is_active
      join app.permission p on p.role_code = ur.role_code and p.is_active and p.module_code = p_module and p.action_code = p_action
     where a.id = p_user_id and not a.is_locked
       and (p.scope_code = 'TOAN_HE_THONG' or app.user_in_branch(a.id, p_branch_id)));
$function$;

-- app.ticket_task_next_approver(uuid,text)
CREATE OR REPLACE FUNCTION app.ticket_task_next_approver(p_branch_id uuid, p_level text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when count(*) = 0 then null
              else string_agg(n.name, ', ' order by n.name) filter (where n.rn <= 2) || case when count(*) > 2 then ', …' else '' end end -- allow-number: hiện tối đa hai tên người duyệt dự kiến
    from (
      select app.staff_display_name(ur.user_id) as name, row_number() over (order by app.staff_display_name(ur.user_id)) as rn
        from app.user_role ur
        join app.user_account ua on ua.id = ur.user_id
       where ur.is_active
         and ((p_level = 'QUAN_LY_CO_SO' and ur.role_code = 'BRANCH_MANAGER' and app.user_in_branch(ua.id, p_branch_id))
              or (p_level = 'KE_TOAN' and ur.role_code = 'ACCOUNTANT'))
    ) n;
$function$;

-- app.user_can_execute_ticket_task(uuid,uuid)
CREATE OR REPLACE FUNCTION app.user_can_execute_ticket_task(p_user uuid, p_branch uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select from app.user_account ua
      join app.user_role ur on ur.user_id = ua.id and ur.is_active
      join app.permission p on p.role_code = ur.role_code and p.is_active and p.module_code = 'TICKET' and p.action_code = 'THUC_HIEN'
     where ua.id = p_user and not ua.is_locked
       and (p.scope_code = 'TOAN_HE_THONG' or (p.scope_code = 'CO_SO' and app.user_in_branch(ua.id, p_branch))));
$function$;

-- app.change_session_staff(uuid,uuid,uuid)
CREATE OR REPLACE FUNCTION app.change_session_staff(p_session_id uuid, p_teacher_id uuid, p_assistant_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s app.class_session;
begin
  s := app.assert_session_access(p_session_id, 'SESSION', 'SUA', true);
  if s.status_code not in ('NHAP', 'DA_CHOT') then
    perform app.raise_error('HMT_BUOI_KHONG_SUA_DUOC', 'Chỉ đổi người dạy buổi chưa Done và chưa huỷ.');
  end if;
  -- Luật F6: người được chọn phải tồn tại và chưa bị khoá (giáo viên và trợ giảng đều báo mã HMT, không để lọt lỗi khoá ngoại của DB).
  if p_teacher_id is not null and not exists (select from app.user_account where id = p_teacher_id and not is_locked) then
    perform app.raise_error('HMT_NHAN_SU_KHONG_CO', 'Giáo viên không tồn tại hoặc đã bị khoá.');
  end if;
  if p_assistant_id is not null and p_assistant_id is distinct from s.assistant_id
     and not exists (select from app.user_account where id = p_assistant_id and not is_locked) then
    perform app.raise_error('HMT_NHAN_SU_KHONG_CO', 'Trợ giảng không tồn tại hoặc đã bị khoá.');
  end if;
  -- Luật F5: giáo viên phải có vai trò Giáo viên và thuộc cơ sở của buổi; trợ giảng phải có vai trò Trợ giảng và thuộc cơ sở của buổi
  -- (cùng điều kiện với danh sách chọn của app.list_class_form_options). Chỉ kiểm người MỚI: giữ nguyên giáo viên hoặc trợ giảng hiện tại của buổi thì cho qua
  -- (Tester 15/11: buổi dựng sẵn hoặc nạp từ dữ liệu cũ có thể đang có người không đủ vai trò, đổi riêng người kia không được bị chặn oan).
  if p_teacher_id is not null and p_teacher_id is distinct from s.teacher_id and not exists (
       select from app.user_account u
        where u.id = p_teacher_id and app.user_in_branch(u.id, s.branch_id)
          and exists (select from app.user_role r where r.user_id = u.id and r.is_active and r.role_code = 'TEACHER')) then
    perform app.raise_error('HMT_GIAO_VIEN_KHONG_HOP_LE', 'Người được chọn không phải giáo viên của cơ sở này.');
  end if;
  if p_assistant_id is not null and p_assistant_id is distinct from s.assistant_id and not exists (
       select from app.user_account u
        where u.id = p_assistant_id and app.user_in_branch(u.id, s.branch_id)
          and exists (select from app.user_role r where r.user_id = u.id and r.is_active and r.role_code = 'TA')) then
    perform app.raise_error('HMT_TRO_GIANG_KHONG_HOP_LE', 'Người được chọn không phải trợ giảng của cơ sở này.');
  end if;
  update app.class_session set teacher_id = p_teacher_id, assistant_id = p_assistant_id, is_manual = true where id = s.id;
  return jsonb_build_object('warnings', app.class_clash_warnings(s.class_id));
end;
$function$;

-- Kiểm sau: cả 59 hàm đã dùng cơ sở thành viên.
do $$
declare v_n integer;
begin
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = any (array['absent_today_group_counts','absent_today_list','attendance_rows','class_group_counts','class_student_group_counts','enrollment_assign_options','enrollment_group_counts','enrollment_ledger','enrollment_list','enrollment_matching_classes','enrollment_queue','enrollment_record','enrollment_same_class_peers','expiring_enrollment_rows','get_class_record','get_student_record','list_class_form_options','list_class_students','list_classes','list_holiday_sessions','list_my_work','list_session_requests','list_students','lms_giveable_sessions','lms_list_assignments','record_ticket_counts','report_overview','report_teacher_late','report_teaching_hours','session_day_attendance','session_group_counts','session_list','session_pending_group_counts','session_pending_list','session_visible','snooze_work','student_group_counts','student_summary_base','teacher_class_tickets','teacher_create_ticket','teacher_reminders','teacher_ticket_list','teaching_hours_view','ticket_visible','week_sessions','work_absent_today','work_appointments','work_debts_overdue','work_renewals','work_sessions','work_tasks_to_execute','work_tests','work_tickets_overdue','list_ticket_assignees','list_upsale_assignees','user_can_at_branch','ticket_task_next_approver','user_can_execute_ticket_task','change_session_staff'])
     and p.prosrc ~ 'my_branch_ids|in_my_branches|user_in_branch|v_my_branches';
  if v_n <> 59 then -- allow-number: số hàm đã đếm khi dò, để kiểm vá đủ (không phải số nghiệp vụ)
    raise exception 'HMT_VA_LECH_SO_LUONG: % hàm đã vá, cần 59', v_n;
  end if;
end $$;
