-- Migration 1007 (Chat cấp 03:01 23/12, mức CAO): danh sách Học sinh tìm được bằng SĐT phụ huynh.
-- Lỗi (Ra soát 02:59, Migrate 03:06): student.search_text là cột sinh tự động từ mã, tên, trường, mã cũ; không có SĐT phụ huynh.
--   Em nạp CS4, CS1, CS2 có mã cũ dạng «SĐT|tên|ngày sinh» nên tìm SĐT 1 ra; em CS5 (mã cũ không có số) và em tạo trên hệ thống mới thì không;
--   SĐT 2 không ra ở mọi cơ sở. Gõ có dấu cách («0912 345 678») cũng không ra.
-- Sửa ở HÀM TÌM, không đổi cột: cột sinh không đọc được bảng khác, và khớp qua parent.search_text (có SĐT 1, SĐT 2, chỉ mục trigram) thì
--   phụ huynh đổi SĐT là tìm đúng ngay, không phải dựng lại dữ liệu.
--   (1) app.search_phone_digits(chữ tìm): chữ chỉ gồm chữ số và dấu cách, chấm, gạch, ngoặc → trả riêng chữ số; chữ khác → null.
--   (2) app.list_students: chép nguyên bản mới nhất mig 975, chỉ thêm v_phone và đoạn điều kiện tìm ghi «Mig 1007».
--   (3) app.student_group_counts: chép nguyên bản mới nhất mig 950, cùng thay đổi, để số đếm Group By khớp danh sách.
-- Quyền: không đổi (create or replace giữ quyền cũ). Giáo viên, trợ giảng (DUOC_PHAN_CONG) không tìm theo SĐT phụ huynh (R-GV-13).
-- Chỉ mục: không thêm. Dùng parent_search_idx (gin trigram) và student_parent_idx (parent_id) có sẵn.
-- Bản chính CS4: có dính (em tạo trên hệ thống mới, và SĐT 2 của mọi em); sửa theo cùng migration này khi anh deploy.
-- SQL động: không.

-- (1) Lấy chữ số của chữ tìm khi chữ đó là số điện thoại. Ai gọi: hàm danh sách học sinh (nội bộ). Không mở cho API.
create function app.search_phone_digits(p_text text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when btrim(coalesce(p_text, '')) ~ '^[0-9][0-9 .()-]*$'
              then regexp_replace(p_text, '[^0-9]', '', 'g') end;
$$;
revoke all on function app.search_phone_digits(text) from public, anon, authenticated;

-- (2) app.list_students: bản mig 975, chỉ thêm đoạn «Mig 1007».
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
  -- Mig 950: lọc khối bằng năm sinh (chỉ mục student_birth_year_idx), rồi kiểm lại đúng khối theo cơ sở.
  v_grade_years integer[] := app.grade_birth_years(nullif(p_filters ->> 'grade', '')::smallint);
  -- Tester 16:07: năm gốc khối tính một lần cho mọi cơ sở, không gọi app.student_grade cho từng dòng.
  v_base jsonb := app.grade_base_map();
  v_search text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  -- Mig 1007: ô tìm chỉ là số điện thoại (có thể có dấu cách, chấm, gạch) thì lấy riêng chữ số để khớp SĐT phụ huynh.
  v_phone text := app.search_phone_digits(p_filters ->> 'search');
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
       and (v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade))
       -- Mig 1007 (Ra soát 02:59 23/12): tìm được học sinh bằng SĐT 1, SĐT 2 của phụ huynh gắn với em (parent.search_text có cả hai số).
       -- Trước đây chỉ khớp search_text của học sinh (mã, tên, trường, mã cũ): em nạp có mã cũ dạng «SĐT|tên|ngày sinh» thì ra, còn lại không.
       -- Giáo viên, trợ giảng (DUOC_PHAN_CONG) không thấy SĐT phụ huynh (R-GV-13) nên không được tìm theo SĐT phụ huynh.
       and (v_search is null
            or s.search_text like '%' || v_search || '%'
            or (v_phone is not null and s.search_text like '%' || v_phone || '%')
            or (v_phone is not null and v_scope <> 'DUOC_PHAN_CONG'
                and s.parent_id in (select p.id from app.parent p where p.search_text like '%' || v_phone || '%')))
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
             'id', s.id, 'code', s.code, 'legacy_ref', s.legacy_ref, 'full_name', s.full_name, 'grade', app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year),
             'status', s.status_calc, 'branch_code', b.code,
             'parent_id', par.id, 'parent_name', par.full_name, 'parent_phone', case when v_scope = 'DUOC_PHAN_CONG' then null else par.phone end,
             'studying_at', coalesce((select jsonb_agg(distinct eb.code order by eb.code) from app.enrollment e join app.branch eb on eb.id = e.branch_id
                                       where e.student_id = s.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')), '[]'::jsonb),
             'classes', coalesce((select jsonb_agg(c.code order by c.code) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id join app.class c on c.id = ec.class_id
                                   where e.student_id = s.id and ec.end_date is null and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')), '[]'::jsonb),
             -- Mig 975: em có ghi danh Chờ xếp lớp (chưa có lớp) → giao diện ghi «Chờ xếp lớp» thay «—» ở Đang học tại, Lớp.
             'waiting_class', exists (select from app.enrollment e where e.student_id = s.id and e.status_code = 'CHO_XEP_LOP'))
             order by case when p_sort = 'name_asc' then s.full_name end, case when p_sort = 'code_desc' then s.code end desc, s.code), '[]'::jsonb))
    into v_result
    from page s join app.branch b on b.id = s.branch_id join app.parent par on par.id = s.parent_id;
  return v_result;
end;
$function$;

-- (3) app.student_group_counts: bản mig 950, chỉ thêm đoạn «Mig 1007».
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
  -- Mig 950: lọc khối bằng năm sinh (chỉ mục student_birth_year_idx), rồi kiểm lại đúng khối theo cơ sở.
  v_grade_years integer[] := app.grade_birth_years(nullif(p_filters ->> 'grade', '')::smallint);
  -- Tester 16:07: năm gốc khối tính một lần cho mọi cơ sở, không gọi app.student_grade cho từng dòng.
  v_base jsonb := app.grade_base_map();
  v_search text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  -- Mig 1007: ô tìm chỉ là số điện thoại (có thể có dấu cách, chấm, gạch) thì lấy riêng chữ số để khớp SĐT phụ huynh.
  v_phone text := app.search_phone_digits(p_filters ->> 'search');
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
    select app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) as grade, s.branch_id, app.student_status(s.id) as status_calc
      from app.student s
     where s.record_status = 'DANG_DUNG'
       and (v_scope = 'TOAN_HE_THONG'
            or (v_scope = 'DUOC_PHAN_CONG' and exists (select from app.enrollment e2 join app.enrollment_class ec2 on ec2.enrollment_id = e2.id
                                                        where e2.student_id = s.id and ec2.end_date is null and app.is_assigned_to_class(ec2.class_id)))
            or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches))))
       and (v_branch is null or s.branch_id = v_branch)
       and (v_grade is null or (s.birth_year = any (v_grade_years) and app.grade_of((v_base ->> s.branch_id::text)::int, s.birth_year) = v_grade))
       -- Mig 1007 (Ra soát 02:59 23/12): tìm được học sinh bằng SĐT 1, SĐT 2 của phụ huynh gắn với em (parent.search_text có cả hai số).
       -- Trước đây chỉ khớp search_text của học sinh (mã, tên, trường, mã cũ): em nạp có mã cũ dạng «SĐT|tên|ngày sinh» thì ra, còn lại không.
       -- Giáo viên, trợ giảng (DUOC_PHAN_CONG) không thấy SĐT phụ huynh (R-GV-13) nên không được tìm theo SĐT phụ huynh.
       and (v_search is null
            or s.search_text like '%' || v_search || '%'
            or (v_phone is not null and s.search_text like '%' || v_phone || '%')
            or (v_phone is not null and v_scope <> 'DUOC_PHAN_CONG'
                and s.parent_id in (select p.id from app.parent p where p.search_text like '%' || v_phone || '%')))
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
