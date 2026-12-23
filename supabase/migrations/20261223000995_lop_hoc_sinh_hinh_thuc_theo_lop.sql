-- Migration 995 (Code D, 23/12/2026, Chat cấp số; Soi UX Đào tạo dòng 27): LOP-03 Học sinh của lớp, cột «Hình thức học» ghi «—» với mọi em
-- dù lớp là Offline, vì ghi danh nạp hoặc tạo không ghi riêng hình thức học.
-- Luật: ghi danh không ghi riêng hình thức học thì lấy theo lớp (app.class.delivery_mode_code, chỉ khi là Offline/Online; lớp OMO để trống).
-- Áp cùng một cách cho hiện, lọc và Group By.
-- (1) app.list_class_students: chép bản 980 (#1677, phải gộp TRƯỚC PR này; bản mới nhất của hàm), chỉ đổi hai dòng hình thức học.
-- (2) app.class_student_group_counts: chép bản 865 (mới nhất trên main), chỉ đổi hai dòng hình thức học.
-- Không đổi dữ liệu ghi danh (không ghi đè), không SQL động, không thêm chỉ mục (lọc trong một lớp, vài chục dòng).

-- (0) Hình thức học của lớp (danh mục CLASS_DELIVERY: OFF, ONL, OMO) đổi sang hình thức của ghi danh (STUDY_MODE: OFF, ONL; mig 574).
-- Chỉ lấy khi mã lớp có trong STUDY_MODE và đang dùng; lớp OMO nhận cả hai hình thức (danh mục STUDY_MODE ghi rõ) nên không đoán, để trống.
-- Hàm trong, chỉ hai hàm dưới gọi.
create or replace function app.class_study_mode(p_class_mode text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select ci.code from app.catalog_item ci
   where ci.catalog_code = 'STUDY_MODE' and ci.code = p_class_mode and ci.is_active;
$$;
revoke execute on function app.class_study_mode(text) from public, anon, authenticated;

-- (1) Chép bản 980.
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
           coalesce(e.delivery_mode_code, app.class_study_mode(c.delivery_mode_code)) as delivery_mode_code, st.id as student_id, st.code as student_code, st.full_name
      from app.enrollment_class ec
      join app.enrollment e on e.id = ec.enrollment_id
      join app.student st on st.id = e.student_id
     where ec.class_id = c.id
       and (v_q is null or app.fold_text(st.full_name || ' ' || st.code || ' ' || e.code) like '%' || v_q || '%')
       and (cardinality(v_state) = 0
            or ('DANG_HOC' = any (v_state) and ec.end_date is null)
            or ('DA_ROI' = any (v_state) and ec.end_date is not null))
       -- 995 (Soi UX Đào tạo dòng 27): ghi danh không ghi riêng hình thức học thì lấy theo lớp (lọc, nhóm, hiện cùng một giá trị).
       and (cardinality(v_delivery) = 0 or coalesce(e.delivery_mode_code, app.class_study_mode(c.delivery_mode_code)) = any (v_delivery))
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
             'hours_left', p.hours_left,
             -- 980 (Soi UX LOP-03 dòng 25): hết giờ dự kiến (như GD-07) và cờ giờ còn ≤ ngưỡng upsale của cơ sở lớp; chỉ dòng đang học của trang.
             'expected_end', case when p.end_date is null then app.class_member_projected_end(p.student_id, c.id) end,
             'below_threshold', p.end_date is null and p.hours_left <= app.get_setting_numeric('upsale_hours_left_threshold', c.branch_id))
             order by case when p_sort = 'start_desc' then p.start_date end desc,
                      case when p_sort = 'hours_asc' then p.hours_left end asc,
                      p.full_name, p.ec_id), '[]'::jsonb))
    into v_result
    from page p;
  return v_result;
end;
$function$;


-- (2) Chép bản 865.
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
    select ec.end_date, e.branch_id, coalesce(e.delivery_mode_code, app.class_study_mode(c.delivery_mode_code)) as delivery_mode_code, e.student_id, ec.id as ec_id, ec.start_date
      from app.enrollment_class ec
      join app.enrollment e on e.id = ec.enrollment_id
      join app.student st on st.id = e.student_id
     where ec.class_id = c.id
       and (v_q is null or app.fold_text(st.full_name || ' ' || st.code || ' ' || e.code) like '%' || v_q || '%')
       and (cardinality(v_state) = 0
            or ('DANG_HOC' = any (v_state) and ec.end_date is null)
            or ('DA_ROI' = any (v_state) and ec.end_date is not null))
       -- 995 (Soi UX Đào tạo dòng 27): ghi danh không ghi riêng hình thức học thì lấy theo lớp (lọc, nhóm, hiện cùng một giá trị).
       and (cardinality(v_delivery) = 0 or coalesce(e.delivery_mode_code, app.class_study_mode(c.delivery_mode_code)) = any (v_delivery))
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

