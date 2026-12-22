-- Migration 979 (QT-L5, soi UX 22/12, Chat cấp số 20:26): màn Nhập dữ liệu hiện «Lần nạp gần nhất · số dòng · người» cho từng loại nạp.
select set_config('hmt.migration', 'on', false);

-- app.list_import_last: lần nạp gần nhất của mỗi loại (bảng app.import_log, cả nạp từng loại lẫn nạp cả bộ).
-- Ai gọi: người có quyền nạp dữ liệu (ADMIN TAO, như các hàm nạp). Người khác: lỗi HMT_KHONG_CO_QUYEN.
-- Đầu vào: không. Kết quả: jsonb mảng {kind, at, rows_total, imported_count, duplicate_count, error_count, importer_name}.
-- Không trả tên tệp (Chat 20:26: tên tệp có thể chứa tên học sinh). Chỉ đọc.
-- Dùng chỉ mục import_log_kind_idx (kind, created_at desc) có sẵn từ migration 068.
create function app.list_import_last()
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  -- Quyền: chỉ người nạp được dữ liệu.
  if not (select app.has_permission('ADMIN', 'TAO')) then
    raise exception 'Bạn không có quyền xem lịch sử nạp dữ liệu.' using hint = 'HMT_KHONG_CO_QUYEN';
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'kind', l.kind,
             'at', l.created_at,
             'rows_total', l.rows_total,
             'imported_count', l.imported_count,
             'duplicate_count', l.duplicate_count,
             'error_count', l.error_count,
             'importer_name', u.display_name) order by l.kind)
      from (select distinct on (g.kind) g.*
              from app.import_log g
             order by g.kind, g.created_at desc) l
      left join app.user_account u on u.id = l.importer_id), '[]'::jsonb);
end $$;
revoke all on function app.list_import_last() from public, anon;
grant execute on function app.list_import_last() to authenticated;

select set_config('hmt.migration', '', false);
