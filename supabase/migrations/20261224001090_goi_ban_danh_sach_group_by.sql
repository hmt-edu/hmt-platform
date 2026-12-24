-- Mig 1090 (Soi UX cau-hinh-quan-tri dòng 2, CH-01 Gói bán; Chat cấp số 14:29 24/12): hàm danh sách Gói bán ở máy chủ.
--   * Group By có số đếm ở máy chủ (khuôn K03, tối đa hai cấp): Loại gói, Môn, Trạng thái.
--   * Lọc Khối: gói có khối chọn trong danh sách khối của sản phẩm (grade_codes, danh mục PRODUCT_GRADE, mig 674).
--   * Sắp mã theo số tự nhiên: ANH-LC-4 đứng trước ANH-LC-10 (trước đây sắp theo chữ).
-- Quyền: giữ nguyên RLS của bảng (sales_package_read: Cấu hình bán hàng · Xem). Các hàm chạy với quyền người gọi (security invoker),
-- nên người không có quyền thấy danh sách rỗng như khi đọc thẳng bảng. Chỉ đọc, không đổi bảng, không thêm chỉ mục
-- (vài trăm gói; chỉ mục sales_package_type_idx, sales_package_subject_grade_idx đã có).
select set_config('hmt.migration', 'on', false);

-- Khoá sắp tự nhiên của mã: mỗi cụm chữ số đệm 0 đến 10 chữ số. «ANH-LC-4» → «ANH-LC-0000000004».
create or replace function app.natural_sort_key(p_text text)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select coalesce(string_agg(m[1] || case when m[2] = '' then '' else lpad(m[2], 10, '0') end, '' order by n), '') -- allow-number: độ dài đệm của khoá sắp, không phải số nghiệp vụ
    from regexp_matches(coalesce(p_text, ''), '(\D*)(\d*)', 'g') with ordinality as t(m, n);
$$;

-- Gói khớp bộ lọc (dùng chung cho danh sách và số đếm nhóm). Đọc qua RLS của người gọi.
-- p_filters: q (mã, tên, mã cũ), status ('active' | 'inactive'), type (mã loại gói), subject (mã môn), no_subject (true: gói không môn),
--            grade (mã khối PRODUCT_GRADE: gói bán được cho khối này).
create or replace function app.sales_package_filtered(p_filters jsonb default '{}'::jsonb)
returns setof app.sales_package
language sql
stable
security invoker
set search_path = ''
as $$
  select p.*
    from app.sales_package p
   where (nullif(btrim(coalesce(p_filters ->> 'q', '')), '') is null
          or p.code ilike '%' || btrim(p_filters ->> 'q') || '%'
          or p.name ilike '%' || btrim(p_filters ->> 'q') || '%'
          or p.legacy_ref ilike '%' || btrim(p_filters ->> 'q') || '%')
     and (coalesce(p_filters ->> 'status', '') = ''
          or p.is_active = (p_filters ->> 'status' = 'active'))
     and (coalesce(p_filters ->> 'type', '') = '' or p.package_type_code = p_filters ->> 'type')
     and (coalesce(p_filters ->> 'subject', '') = '' or p.subject_code = p_filters ->> 'subject')
     and (coalesce((p_filters ->> 'no_subject')::boolean, false) = false or p.subject_code is null)
     -- Luật lọc Khối: khối chọn nằm trong danh sách khối của sản phẩm (gói không gắn khối thì không khớp).
     and (coalesce(p_filters ->> 'grade', '') = '' or p_filters ->> 'grade' = any (p.grade_codes));
$$;

-- Danh sách một trang: { total, rows }. Đang bán trước, rồi mã theo số tự nhiên. p_sort để khung mở nhóm Group By gọi được (bỏ qua).
-- Ai gọi: người đăng nhập; RLS chỉ cho người có Cấu hình bán hàng · Xem thấy dòng.
create or replace function app.list_sales_packages(p_filters jsonb default '{}'::jsonb, p_sort text default null,
                                                   p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_result jsonb;
begin
  with f as (select * from app.sales_package_filtered(p_filters)),
  page as (
    select f.id, f.code, f.name, f.package_type_code, f.subject_code, f.grade_from_code, f.grade_to_code,
           f.is_active, f.legacy_ref
      from f
     order by f.is_active desc, app.natural_sort_key(f.code), f.code
     limit v_limit offset greatest(coalesce(p_offset, 0), 0)
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce((select jsonb_agg(to_jsonb(page) order by page.is_active desc,
                                              app.natural_sort_key(page.code), page.code) from page), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$$;

-- Số đếm nhóm Group By: { total, groups: [{ k1, l1, k2, l2, count }] }. Trường: type (Loại gói), subject (Môn), status (Trạng thái).
-- Lỗi: HMT_NHOM_SAI khi không phải một hoặc hai trường khác nhau trong danh sách trên.
create or replace function app.sales_package_group_counts(p_filters jsonb default '{}'::jsonb,
                                                          p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật: một hoặc hai trường nhóm khác nhau, trong ba trường máy chủ hỗ trợ.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom)
     or exists (select from unnest(p_fields) x where x not in ('type', 'subject', 'status'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (loại gói, môn, trạng thái).');
  end if;
  with keyed as (
    select case v_f1 when 'type' then f.package_type_code when 'subject' then f.subject_code
                     when 'status' then case when f.is_active then 'active' else 'inactive' end end as k1,
           case v_f2 when 'type' then f.package_type_code when 'subject' then f.subject_code
                     when 'status' then case when f.is_active then 'active' else 'inactive' end end as k2
      from app.sales_package_filtered(p_filters) f
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2),
  labeled as (
    select g.*, app.sales_package_group_label(v_f1, g.k1) as l1, app.sales_package_group_label(v_f2, g.k2) as l2,
           app.sales_package_group_order(v_f1, g.k1) as o1, app.sales_package_group_order(v_f2, g.k2) as o2
      from grouped g
  )
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(l.k1, ''), 'l1', l.l1,
             'k2', case when v_f2 is null then null else coalesce(l.k2, '') end,
             'l2', case when v_f2 is null then null else l.l2 end,
             'count', l.n) order by l.o1 nulls first, l.o2 nulls first), '[]'::jsonb))
    into v_result
    from labeled l;
  return v_result;
end;
$$;

-- Nhãn nhóm: tên trong danh mục (Loại gói, Môn), «Đang bán» / «Ngừng»; khoá trống là «Chưa có».
create or replace function app.sales_package_group_label(p_field text, p_key text)
returns text
language sql
stable
security invoker
set search_path = ''
as $$
  select case
    when p_field is null then null
    when coalesce(p_key, '') = '' then 'Chưa có'
    when p_field = 'status' then case p_key when 'active' then 'Đang bán' else 'Ngừng' end
    else coalesce((select ci.name from app.catalog_item ci
                    where ci.catalog_code = case p_field when 'type' then 'PACKAGE_TYPE' else 'SUBJECT' end
                      and ci.code = p_key), p_key) end;
$$;

-- Thứ tự nhóm: theo thứ tự danh mục; Đang bán trước Ngừng.
create or replace function app.sales_package_group_order(p_field text, p_key text)
returns integer
language sql
stable
security invoker
set search_path = ''
as $$
  select case
    when p_field is null or p_key is null then null
    when p_field = 'status' then case p_key when 'active' then 0 else 1 end
    else (select ci.sort_order from app.catalog_item ci
           where ci.catalog_code = case p_field when 'type' then 'PACKAGE_TYPE' else 'SUBJECT' end
             and ci.code = p_key) end;
$$;

revoke all on function app.natural_sort_key(text) from public, anon;
grant execute on function app.natural_sort_key(text) to authenticated;
revoke all on function app.sales_package_filtered(jsonb) from public, anon;
grant execute on function app.sales_package_filtered(jsonb) to authenticated;
revoke all on function app.sales_package_group_label(text, text) from public, anon;
grant execute on function app.sales_package_group_label(text, text) to authenticated;
revoke all on function app.sales_package_group_order(text, text) from public, anon;
grant execute on function app.sales_package_group_order(text, text) to authenticated;
revoke all on function app.list_sales_packages(jsonb, text, integer, integer) from public, anon;
grant execute on function app.list_sales_packages(jsonb, text, integer, integer) to authenticated;
revoke all on function app.sales_package_group_counts(jsonb, text[]) from public, anon;
grant execute on function app.sales_package_group_counts(jsonb, text[]) to authenticated;
select set_config('hmt.migration', '', false);
