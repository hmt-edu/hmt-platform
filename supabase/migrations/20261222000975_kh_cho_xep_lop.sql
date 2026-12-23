-- Mig 975 (Soi UX 22/12, KH-L1 dòng 2; Chat chọn (a) 19:38): danh sách Phụ huynh, Học sinh trả thêm cờ `waiting_class`.
-- Lý do: «Tình trạng: Đang học» (app.student_status) tính cả ghi danh Chờ xếp lớp, còn «Đang học tại», «Lớp» tính từ lớp đang học
-- (R-CRM-28), nên em chờ xếp lớp hiện «—» trông như lỗi. Cờ mới để giao diện ghi «Chờ xếp lớp». KHÔNG đổi Tình trạng (chờ Chat/anh).
--   app.list_students  chép nguyên bản mới nhất mig 950 (khối tính từ năm sinh; trước đó em chép nhầm 865, đè 950), CHỈ thêm khoá 'waiting_class'.
--   app.list_parents   chép nguyên bản mới nhất mig 603, CHỈ thêm khoá 'waiting_class'.
-- Không thêm chỉ mục: enrollment đã có chỉ mục (student_id), (parent_id); điều kiện chạy trên tối đa một trang (50–100 dòng).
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

create or replace function app.list_parents(p_filters jsonb default '{}'::jsonb, p_sort text default 'code_asc', p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('PARENT', 'XEM');
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_search text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_studying uuid := nullif(p_filters ->> 'studying_branch_id', '')::uuid; -- bộ lọc «Đang học tại» (một cơ sở)
  v_result jsonb;
begin
  -- Luật R-CRM-26 và chính sách parent_read (migration 422): hồ sơ phụ huynh dùng chung cho Toàn hệ thống và Cơ sở; phạm vi hẹp hơn không đọc.
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem phụ huynh.');
  end if;
  with f as not materialized (
    select p.*,
           exists (select from app.enrollment e where e.parent_id = p.id and e.status_code in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC')) as studying
      from app.parent p
     where p.record_status = 'DANG_DUNG'
       and (v_branch is null or p.branch_id = v_branch)
       and (v_search is null or p.search_text like '%' || v_search || '%')
       -- Luật KH-01 (canvas 9933): «Đang học tại» = có ghi danh Đã xếp lớp hoặc Đang học ở cơ sở đó (cùng nghĩa với cột «Đang học tại»).
       and (v_studying is null or exists (select from app.enrollment se where se.parent_id = p.id and se.branch_id = v_studying
                                           and se.status_code in ('DA_XEP_LOP', 'DANG_HOC')))
  ), g as (
    select * from f
     where cardinality(v_status) = 0
        or ('DANG_HOC' = any (v_status) and f.studying)
        or ('CHUA_DANG_HOC' = any (v_status) and not f.studying)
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
             'id', p.id, 'code', p.code, 'full_name', p.full_name, 'phone', p.phone,
             'branch_code', b.code, 'is_studying', p.studying,
             'children_count', (select count(*) from app.student s where s.parent_id = p.id and s.record_status = 'DANG_DUNG'),
             'studying_at', coalesce((select jsonb_agg(distinct eb.code order by eb.code) from app.enrollment e join app.branch eb on eb.id = e.branch_id
                                       where e.parent_id = p.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')), '[]'::jsonb),
             -- Mig 975: có con chỉ có ghi danh Chờ xếp lớp (chưa có lớp) → giao diện ghi «Chờ xếp lớp» thay «—».
             'waiting_class', exists (select from app.enrollment e where e.parent_id = p.id and e.status_code = 'CHO_XEP_LOP'))
             order by case when p_sort = 'name_asc' then p.full_name end, case when p_sort = 'code_desc' then p.code end desc, p.code), '[]'::jsonb))
    into v_result
    from page p join app.branch b on b.id = p.branch_id;
  return v_result;
end;
$$;

-- Định nghĩa lại bằng CREATE OR REPLACE nên giữ quyền cũ (authenticated được gọi, public/anon không).
