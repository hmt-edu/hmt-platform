-- Migration 1005 (Code E, 23/12/2026, Chat cấp số 01:16; Soi UX Đào tạo dòng 85, CH-05 Khung chương trình dùng khuôn danh sách chung;
-- rủi ro CAO vì đổi hàm đọc, thêm hàm).
-- 1) app.curriculum_frame_filtered (mới, nội bộ): MỘT chỗ cho luật lọc của danh sách khung (trạng thái, môn, khối, cấp độ, năm học, ô tìm).
-- 2) app.list_curriculum_frames: chép bản 464, lọc qua hàm trên; thêm ô tìm `search` (mã khung, tên môn, tên khối, không phân biệt hoa thường).
-- 3) app.curriculum_frame_group_counts (mới): đếm khung theo một hoặc hai trường nhóm (môn, khối, cấp độ, năm học, trạng thái) cho Group By ở máy chủ.
-- Quyền như danh sách: Cấu hình đào tạo · Xem. Bảng khung nhỏ (vài trăm dòng), không thêm chỉ mục.

select set_config('hmt.migration', 'on', false);

-- Khung thoả bộ lọc. Ai gọi: chỉ hàm khác (không cấp cho authenticated; hàm gọi đã kiểm quyền).
-- Đầu vào p_filters: status[] , subject, grade, level, year (một giá trị), search (chữ).
create or replace function app.curriculum_frame_filtered(p_filters jsonb)
returns setof app.curriculum_frame
language sql
stable
security definer
set search_path = ''
as $$
  select f.*
    from app.curriculum_frame f
   where (jsonb_typeof(p_filters -> 'status') is distinct from 'array'
          or f.status_code = any (array(select jsonb_array_elements_text(p_filters -> 'status'))))
     and (nullif(p_filters ->> 'subject', '') is null or f.subject_code = p_filters ->> 'subject')
     and (nullif(p_filters ->> 'grade', '') is null or f.grade_code = p_filters ->> 'grade')
     and (nullif(p_filters ->> 'level', '') is null or f.level_code = p_filters ->> 'level')
     and (nullif(p_filters ->> 'year', '') is null or f.year_code = p_filters ->> 'year')
     -- 1005: ô tìm theo mã khung, tên môn, tên khối; bỏ dấu và chữ hoa hai phía (app.fold_text, như các ô tìm khác: «toan» khớp «Toán»).
     and (nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '') is null
          or app.fold_text(f.code) like '%' || app.fold_text(btrim(p_filters ->> 'search')) || '%'
          or exists (select from app.catalog_item ci
                      where ((ci.catalog_code = 'SUBJECT' and ci.code = f.subject_code) or (ci.catalog_code = 'GRADE' and ci.code = f.grade_code))
                        and app.fold_text(ci.name) like '%' || app.fold_text(btrim(p_filters ->> 'search')) || '%'));
$$;
revoke execute on function app.curriculum_frame_filtered(jsonb) from public, anon, authenticated;

create or replace function app.list_curriculum_frames(p_filters jsonb default '{}'::jsonb, p_limit integer default 50, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_filters jsonb := coalesce(p_filters, '{}'::jsonb);
  v_total bigint;
  v_rows jsonb;
begin
  -- Quyền xem: mọi vai trò có Cấu hình đào tạo · Xem.
  if app.permission_scope('CONFIG_TRAINING', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem khung chương trình.');
  end if;
  select count(*) into v_total from app.curriculum_frame_filtered(v_filters);
  select coalesce(jsonb_agg(q.r order by q.sort_key), '[]'::jsonb) into v_rows
    from (
      select f.code as sort_key,
             jsonb_build_object(
               'id', f.id, 'code', f.code, 'subject_code', f.subject_code,
               'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = f.subject_code),
               'grade_code', f.grade_code,
               'grade_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'GRADE' and ci.code = f.grade_code),
               'level_code', f.level_code,
               'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = f.level_code),
               'year_code', f.year_code, 'version', f.version, 'status_code', f.status_code,
               'lesson_count', (select count(*) from app.curriculum_lesson l where l.frame_id = f.id)) as r
        from app.curriculum_frame_filtered(v_filters) f
       order by f.code
       limit v_limit offset v_offset) q;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;

-- Nhãn một nhóm khung: tên danh mục (môn, khối, cấp độ), năm học «2026–2027», trạng thái.
create or replace function app.curriculum_frame_group_label(p_field text, p_key text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_key is null or p_key = '' then '(Trống)'
    when p_field = 'subject' then coalesce((select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = p_key), p_key)
    when p_field = 'grade' then coalesce((select ci.name from app.catalog_item ci where ci.catalog_code = 'GRADE' and ci.code = p_key), p_key)
    when p_field = 'level' then coalesce((select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = p_key), p_key)
    -- Mã năm học hai số cuối mỗi năm («2627» → «2026–2027»), như yearLabel ở giao diện.
    when p_field = 'year' and p_key ~ '^\d{4}$'
      then (2000 + left(p_key, 2)::int) || '–' || (2000 + left(p_key, 2)::int + 1) -- allow-number: thế kỷ 21, mã năm học hai số cuối
    when p_field = 'status' then case p_key when 'DANG_DUNG' then 'Đang dùng' when 'NGUNG' then 'Ngừng' else p_key end
    else p_key end;
$$;
revoke execute on function app.curriculum_frame_group_label(text, text) from public, anon, authenticated;

-- Đếm nhóm CH-05 (khuôn K03 Group By ở máy chủ). Ai gọi: vai trò có Cấu hình đào tạo · Xem. Đầu vào: bộ lọc như list_curriculum_frames,
-- trường nhóm (subject, grade, level, year, status). Kết quả: {total, groups:[{k1,l1,k2,l2,count}]}. Lỗi HMT_NHOM_SAI khi trường lạ.
create or replace function app.curriculum_frame_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if app.permission_scope('CONFIG_TRAINING', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem khung chương trình.');
  end if;
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('subject', 'grade', 'level', 'year', 'status'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (môn, khối, cấp độ, năm học, trạng thái).');
  end if;
  with keyed as (
    select case v_f1 when 'subject' then f.subject_code when 'grade' then f.grade_code when 'level' then f.level_code
                     when 'year' then f.year_code when 'status' then f.status_code end as k1,
           case v_f2 when 'subject' then f.subject_code when 'grade' then f.grade_code when 'level' then f.level_code
                     when 'year' then f.year_code when 'status' then f.status_code end as k2
      from app.curriculum_frame_filtered(coalesce(p_filters, '{}'::jsonb)) f
  ), grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.curriculum_frame_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.curriculum_frame_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$$;
revoke execute on function app.curriculum_frame_group_counts(jsonb, text[]) from public, anon;
grant execute on function app.curriculum_frame_group_counts(jsonb, text[]) to authenticated;
