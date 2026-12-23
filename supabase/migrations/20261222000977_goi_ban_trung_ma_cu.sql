-- Migration 977 (QT-L4, soi UX 22/12, Chat cấp số 20:12): hộp Tạo/Sửa gói báo ngay khi «Mã cũ (Sheet)» đang dùng ở gói khác.
-- Chỉ báo, không chặn lưu (mã cũ chỉ dùng để tìm; luật lưu của save_sales_package giữ nguyên).
select set_config('hmt.migration', 'on', false);

-- Chỉ mục: tìm gói theo mã cũ (so không phân biệt hoa thường, bỏ khoảng trắng hai đầu), như cách hàm dưới so.
-- Bảng nhận dữ liệu từ Sheet phải có chỉ mục legacy_ref (CLAUDE.md, Kiến trúc).
create index if not exists sales_package_legacy_ref_idx on app.sales_package (lower(btrim(legacy_ref)))
  where legacy_ref is not null;

-- app.package_legacy_ref_taken: gói KHÁC đang dùng mã cũ này (tối đa một gói, để hộp hiện tên).
-- Ai gọi: người đọc được Gói bán (quyền CONFIG_SALES XEM). Hàm chạy theo quyền người gọi (security invoker) nên chính sách
-- sales_package_read lọc luôn: không có quyền xem thì không thấy gì.
-- Đầu vào: p_legacy_ref mã cũ đang gõ; p_exclude_id gói đang sửa (null khi tạo mới).
-- Kết quả: một dòng (id, code, name) hoặc không dòng nào. Mã rỗng thì không dòng nào.
create function app.package_legacy_ref_taken(p_legacy_ref text, p_exclude_id uuid default null)
returns table (id uuid, code text, name text)
language sql stable security invoker set search_path = '' as $$
  select p.id, p.code, p.name
    from app.sales_package p
   where nullif(btrim(coalesce(p_legacy_ref, '')), '') is not null
     and lower(btrim(p.legacy_ref)) = lower(btrim(p_legacy_ref))
     and p.legacy_ref is not null
     and (p_exclude_id is null or p.id <> p_exclude_id)
   order by p.is_active desc, p.code
   limit 1; -- allow-number: chỉ cần một gói để báo
$$;
revoke all on function app.package_legacy_ref_taken(text, uuid) from public, anon;
grant execute on function app.package_legacy_ref_taken(text, uuid) to authenticated;

select set_config('hmt.migration', '', false);
