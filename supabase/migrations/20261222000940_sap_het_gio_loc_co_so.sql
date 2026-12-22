-- Mig 940 (Code E, CAO; Chat OK UX-K02 PR 2 lúc 13:17 22/12, Soi UX GD-07): danh sách Sắp hết giờ lọc theo cơ sở đang xem.
-- Lỗi: ô «Cơ sở đang xem» = CS9 nhưng danh sách 859 dòng lẫn CS1, CS2, CS4: hai hàm dưới chưa nhận khoá branch_id.
-- Sửa: chép bản mới nhất (list_expiring_enrollments: 20261128000713_tai_tuc_bo_giai_doan_theo_config.sql; expiring_group_counts:
-- 20261121000614_c96_group_by_nhom_danh_sach.sql), thêm một điều kiện «Mig 940»: p_filters.branch_id trống thì như cũ, có thì chỉ lớp của cơ sở đó.
-- Phạm vi quyền giữ nguyên (expiring_enrollment_rows lọc theo phạm vi người xem): branch_id chỉ thu hẹp, không mở rộng.
-- Quyền: create or replace cùng chữ ký giữ quyền cũ. Chỉ mục: class.branch_id đã có (lọc sau khi đã lấy tập theo phạm vi), không thêm.

select set_config('hmt.migration', 'on', false);

create or replace function app.list_expiring_enrollments(p_filters jsonb default '{}'::jsonb, p_limit integer default 50, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('ENROLLMENT', 'XEM');
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_status text[] := case when jsonb_typeof(p_filters -> 'status') = 'array'
                          then array(select jsonb_array_elements_text(p_filters -> 'status')) end;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_search text := nullif(btrim(coalesce(p_filters ->> 'search', '')), '');
  -- Mig 940 (UX-K02): cơ sở đang xem ở thanh trên (khoá branch_id, như các danh sách khác); lọc theo cơ sở của lớp.
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_total bigint;
  v_rows jsonb;
begin
  if v_scope is null or v_scope = 'DUOC_PHAN_CONG' then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách sắp hết giờ.');
  end if;
  -- Cờ theo cơ sở: người có phạm vi cơ sở bị chặn rõ ràng khi tắt; Admin (toàn hệ thống) chỉ thấy các cơ sở đã bật (điều kiện ở base).
  if v_scope <> 'TOAN_HE_THONG' then
    perform app.require_feature('SAP_HET_GIO', app.current_branch_id());
  end if;
  with t as (
    select * from app.expiring_enrollment_rows(v_class, v_scope)
  ), f as (
    select t.* from t
      join app.student st on st.id = t.student_id
      join app.class c on c.id = t.class_id
     where t.status_code is not null
       and (v_status is null or t.status_code = any (v_status))
       and (v_search is null or st.full_name ilike '%' || v_search || '%' or c.code ilike '%' || v_search || '%')
       and (v_branch is null or c.branch_id = v_branch)
  ), page as (
    select * from f order by projected_end nulls first, student_id limit v_limit offset v_offset
  )
  select (select count(*) from f),
         coalesce(jsonb_agg(jsonb_build_object(
           'student_id', p.student_id, 'student_name', st.full_name, 'class_id', p.class_id, 'class_code', c.code,
           'enrollment_codes', to_jsonb(p.enrollment_codes), 'hours_left', p.hours_left,
           'projected_end', p.projected_end, 'validity_date', p.validity_date, 'status_code', p.status_code,
           'upsale_id', (select u.id from app.upsale_ticket u where u.student_id = p.student_id and u.class_id = p.class_id and u.closed_at is null),
           'upsale_code', (select u.code from app.upsale_ticket u where u.student_id = p.student_id and u.class_id = p.class_id and u.closed_at is null))
           order by p.projected_end nulls first, p.student_id), '[]'::jsonb)
    into v_total, v_rows
    from page p join app.student st on st.id = p.student_id join app.class c on c.id = p.class_id;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;


create or replace function app.expiring_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('ENROLLMENT', 'XEM');
  v_status text[] := case when jsonb_typeof(p_filters -> 'status') = 'array'
                          then array(select jsonb_array_elements_text(p_filters -> 'status')) end;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_search text := nullif(btrim(coalesce(p_filters ->> 'search', '')), '');
  -- Mig 940 (UX-K02): cơ sở đang xem ở thanh trên (khoá branch_id, như các danh sách khác); lọc theo cơ sở của lớp.
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null or v_scope = 'DUOC_PHAN_CONG' then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách sắp hết giờ.');
  end if;
  if v_scope <> 'TOAN_HE_THONG' then
    perform app.require_feature('SAP_HET_GIO', app.current_branch_id());
  end if;
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('status'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (tình trạng).');
  end if;
  with g as (
    select t.status_code
      from app.expiring_enrollment_rows(v_class, v_scope) t
      join app.student st on st.id = t.student_id
      join app.class c on c.id = t.class_id
     where (v_status is null or t.status_code = any (v_status))
       and (v_search is null or st.full_name ilike '%' || v_search || '%' or c.code ilike '%' || v_search || '%')
       and (v_branch is null or c.branch_id = v_branch)
  ), keyed as (
    select case v_f1 when 'status' then g.status_code end as k1,
           case v_f2 when 'status' then g.status_code end as k2
      from g
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.expiring_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.expiring_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$$;


select set_config('hmt.migration', '', false);
