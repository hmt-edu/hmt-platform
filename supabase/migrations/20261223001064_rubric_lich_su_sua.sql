-- Migration 1064 (Code E, 23/12/2026; Soi UX Đào tạo dòng 96, Chat cấp số 18:53): CH-07 Rubric nhận xét hiện «Sửa lần cuối: ai, lúc nào» và
-- hộp «Lịch sử thay đổi» như màn Danh mục (QT-07, list_catalog_history mig 481). Chỉ đọc nhật ký (audit_log), không thêm bảng hay cột.
-- Chỉ mục dùng lại: audit_log_record_idx (table_id, record_id, at); review_level_desc lọc theo version_id (chỉ mục unique (version_id, criterion_id, level), mig 503).

-- app.list_rubric_history(phiên bản, số dòng, bỏ qua): các lần sửa của một phiên bản rubric, mới nhất trước.
-- Ai gọi: quản trị viên (ADMIN · Xem), như get_rubric.
-- Gồm: lần tạo phiên bản (audit I của review_rubric_version) và mỗi lần đổi mô tả mức (audit U của review_level_desc có đổi description).
-- Không gồm: dòng mô tả được chép khi tạo phiên bản (audit I của review_level_desc), vì đã nói ở dòng «Tạo phiên bản».
-- Kết quả: {total, last: {at, actor_name} | null, rows: [{id, at, actor_name, kind (TAO | SUA), criterion_name, level, old, new}]}.
create or replace function app.list_rubric_history(p_version_id uuid, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_version_table smallint;
  v_desc_table smallint;
  v_result jsonb;
begin
  -- Luật quyền: như get_rubric, chỉ quản trị viên.
  if not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên xem được lịch sử rubric nhận xét.');
  end if;
  -- Luật: phiên bản phải có thật.
  if not exists (select from app.review_rubric_version where id = p_version_id) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiên bản rubric.');
  end if;
  select id into v_version_table from app.audited_table where table_name = 'app.review_rubric_version';
  select id into v_desc_table from app.audited_table where table_name = 'app.review_level_desc';

  with ev as not materialized (
    -- Lần tạo phiên bản.
    select l.id, l.at, l.actor, 'TAO'::text as kind, null::text as criterion_name, null::smallint as level,
           null::text as old_text, null::text as new_text
      from app.audit_log l
     where l.table_id = v_version_table and l.record_id = p_version_id and l.action = 'I'
    union all
    -- Mỗi lần đổi mô tả của một mức trong phiên bản này.
    select l.id, l.at, l.actor, 'SUA', c.name, d.level, l.changes -> 'description' ->> 0, l.changes -> 'description' ->> 1
      from app.review_level_desc d
      join app.review_criterion c on c.id = d.criterion_id
      join app.audit_log l on l.table_id = v_desc_table and l.record_id = d.id
     where d.version_id = p_version_id
       and l.action = 'U' and l.changes ? 'description'
  ),
  page as (select * from ev order by ev.at desc, ev.id desc limit v_limit offset v_offset)
  select jsonb_build_object(
           'total', (select count(*) from ev),
           'last', (select jsonb_build_object('at', x.at, 'actor_name', app.staff_display_name(x.actor))
                      from ev x order by x.at desc, x.id desc limit 1),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'at', p.at, 'actor_name', app.staff_display_name(p.actor), 'kind', p.kind,
             'criterion_name', p.criterion_name, 'level', p.level, 'old', p.old_text, 'new', p.new_text)
             order by p.at desc, p.id desc), '[]'::jsonb))
    into v_result
    from page p;
  return v_result;
end;
$$;

revoke execute on function app.list_rubric_history(uuid, integer, integer) from public, anon;
grant execute on function app.list_rubric_history(uuid, integer, integer) to authenticated;
