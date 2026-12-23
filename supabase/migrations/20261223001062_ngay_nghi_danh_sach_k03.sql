-- Migration 1062 (Code E, 23/12/2026, Soi UX 2 khung SOI2_CH06_danh_sach; Chat đồng ý và cấp số 17:21): danh sách Ngày nghỉ lễ theo
-- khuôn K03 (Filters, tìm, phân trang ở máy chủ). Mỗi dòng là một lần thêm (chung batch_id, mig 1054) hoặc một ngày thêm lẻ.
-- Chỉ đọc. Chỉ mục dùng lại: holiday_date_idx (lọc khoảng ngày), holiday_batch_idx (gộp lần thêm). Bảng ngày nghỉ nhỏ (vài chục dòng mỗi
-- năm), nên gộp toàn bảng rồi lọc, phân trang trong một câu.

-- app.list_holidays(bộ lọc, sắp xếp, số dòng, bỏ qua): trang danh sách ngày nghỉ đã gộp theo lần thêm.
-- Ai gọi: HOLIDAY · Xem (ngày nghỉ áp chung nên ai có quyền xem đều thấy mọi dòng, như bảng holiday).
-- Bộ lọc: q (tìm trong tên), status [DANG_DUNG, NGUNG], scope ('ALL' = chỉ ngày nghỉ chung; id cơ sở = ngày nghỉ áp cho cơ sở đó, gồm cả ngày chung),
-- from, to (yyyy-mm-dd; dòng có ngày nghỉ chạm khoảng). Sắp xếp: date_asc (mặc định), date_desc, name_asc.
-- Kết quả: {total, rows: [{key, batch_id, single_id, from, to, name, branch_ids, is_active, days}]}.
create or replace function app.list_holidays(p_filters jsonb default '{}'::jsonb, p_sort text default null, p_limit integer default null,
                                             p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := nullif(btrim(coalesce(p_filters ->> 'q', '')), '');
  v_status text[] := case when jsonb_typeof(p_filters -> 'status') = 'array'
                          then array(select jsonb_array_elements_text(p_filters -> 'status')) end;
  v_scope text := nullif(p_filters ->> 'scope', '');
  v_from date := nullif(p_filters ->> 'from', '')::date;
  v_to date := nullif(p_filters ->> 'to', '')::date;
  v_sort text := coalesce(nullif(p_sort, ''), 'date_asc');
  v_total bigint;
  v_rows jsonb;
begin
  -- Luật quyền: HOLIDAY · Xem.
  if app.permission_scope('HOLIDAY', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem ngày nghỉ.');
  end if;
  with g as (
    -- Gộp theo lần thêm; dòng lẻ (batch_id rỗng) mỗi dòng một nhóm.
    select coalesce(h.batch_id, h.id) as key,
           case when count(*) > 1 then min(h.batch_id::text)::uuid end as batch_id,
           case when count(*) = 1 then min(h.id::text)::uuid end as single_id,
           min(h.holiday_date) as d_from, max(h.holiday_date) as d_to, min(h.name) as name,
           case when bool_or(h.branch_id is null) then '[]'::jsonb
                else to_jsonb(array_agg(distinct h.branch_id)) end as branch_ids,
           bool_or(h.is_active) as is_active, count(*)::int as days
      from app.holiday h
     group by coalesce(h.batch_id, h.id)
  ),
  f as (
    select g.* from g
     where (v_q is null or g.name ilike '%' || v_q || '%')
       and (v_status is null or (case when g.is_active then 'DANG_DUNG' else 'NGUNG' end) = any (v_status))
       and (v_scope is null
            or (v_scope = 'ALL' and g.branch_ids = '[]'::jsonb)
            -- Một cơ sở: ngày nghỉ của cơ sở đó và ngày nghỉ chung (ngày chung cũng áp cho cơ sở đó; Ra soát 17:53).
            or (v_scope <> 'ALL' and (g.branch_ids ? v_scope or g.branch_ids = '[]'::jsonb)))
       and (v_from is null or g.d_to >= v_from)
       and (v_to is null or g.d_from <= v_to)
  )
  select (select count(*) from f),
         coalesce((select jsonb_agg(jsonb_build_object('key', x.key, 'batch_id', x.batch_id, 'single_id', x.single_id,
                    'from', x.d_from, 'to', x.d_to, 'name', x.name, 'branch_ids', x.branch_ids, 'is_active', x.is_active, 'days', x.days)
                    order by x.rn)
                   from (select f.*, row_number() over (order by
                           case when v_sort = 'date_desc' then f.d_from end desc,
                           case when v_sort = 'name_asc' then f.name end,
                           f.d_from, f.name, f.key) as rn
                           from f
                          order by rn limit v_limit offset v_offset) x), '[]'::jsonb)
    into v_total, v_rows;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;

revoke execute on function app.list_holidays(jsonb, text, integer, integer) from public, anon;
grant execute on function app.list_holidays(jsonb, text, integer, integer) to authenticated;
