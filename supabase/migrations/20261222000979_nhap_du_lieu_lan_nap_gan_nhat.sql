-- Migration 979 (QT-L5, soi UX 22/12, Chat cấp số 20:26): màn Nhập dữ liệu hiện «Lần nạp gần nhất · số dòng · người» cho từng loại nạp.
select set_config('hmt.migration', 'on', false);

-- app.list_import_last: lần nạp gần nhất của mỗi loại (bảng app.import_log, cả nạp từng loại lẫn nạp cả bộ; nạp cả bộ cộng mọi lô cùng run_id).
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

  -- Một lần nạp = các dòng import_log cùng run_id và cùng loại (nạp cả bộ ghi một dòng MỖI LÔ, Tester 21:47 22/12);
  -- nạp từng loại (run_id null) thì mỗi dòng là một lần. Cộng số dòng các lô của cùng lần, lấy lần mới nhất của mỗi loại.
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'kind', r.kind,
             'at', r.at,
             'rows_total', r.rows_total,
             'imported_count', r.imported_count,
             'duplicate_count', r.duplicate_count,
             'error_count', r.error_count,
             'importer_name', u.display_name) order by r.kind)
      from (select distinct on (g.kind) g.*
              from (select l.kind,
                           max(l.created_at) as at,
                           sum(l.rows_total)::bigint as rows_total,
                           sum(l.imported_count)::bigint as imported_count,
                           sum(l.duplicate_count)::bigint as duplicate_count,
                           sum(l.error_count)::bigint as error_count,
                           (array_agg(l.importer_id order by l.created_at desc))[1] as importer_id
                      from app.import_log l
                     group by l.kind, coalesce(l.run_id, l.id)) g
             order by g.kind, g.at desc) r
      left join app.user_account u on u.id = r.importer_id), '[]'::jsonb);
end $$;
revoke all on function app.list_import_last() from public, anon;
grant execute on function app.list_import_last() to authenticated;

select set_config('hmt.migration', '', false);
