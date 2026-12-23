-- Migration 989 (Chat cấp, thư 23:44 22/12): soi UX CSKH dòng 12, ô «Người gửi» của Tạo ticket hiện tên con và cơ sở để phân biệt
-- phụ huynh trùng tên. Hàm đọc MỚI, không sửa app.list_parents (đang có PR khác sửa). Không bảng, không chỉ mục mới.

-- app.ticket_sender_options(tìm, số dòng): gợi ý phụ huynh cho ô Người gửi khi tạo ticket. Ai gọi: người có quyền Phụ huynh · Xem phạm vi
-- Toàn hệ thống hoặc Cơ sở (như app.list_parents, luật R-CRM-26, chính sách parent_read). Đầu vào: chuỗi tìm (tên, mã, SĐT: search_text), số dòng
-- (mặc định, tối đa theo tham số). Kết quả {rows: [{id, code, full_name, phone, branch_code, children: [tên con đang dùng]}]}, xếp theo tên rồi mã.
create or replace function app.ticket_sender_options(p_search text default null, p_limit integer default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('PARENT', 'XEM');
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_search text := nullif(app.fold_text(btrim(coalesce(p_search, ''))), '');
  v_rows jsonb;
begin
  -- Luật quyền: như app.list_parents (hồ sơ phụ huynh dùng chung cho Toàn hệ thống và Cơ sở; phạm vi hẹp hơn không đọc).
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem phụ huynh.');
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', x.id, 'code', x.code, 'full_name', x.full_name, 'phone', x.phone,
           'branch_code', (select b.code from app.branch b where b.id = x.branch_id),
           -- Tên các con đang dùng (chỉ mục student theo parent_id), để phân biệt phụ huynh trùng tên.
           'children', coalesce((select jsonb_agg(s.full_name order by s.full_name) from app.student s
                                  where s.parent_id = x.id and s.record_status = 'DANG_DUNG'), '[]'::jsonb))
           order by x.full_name, x.code), '[]'::jsonb)
    into v_rows
    from (select p.id, p.code, p.full_name, p.phone, p.branch_id
            from app.parent p
           where p.record_status = 'DANG_DUNG'
             and (v_search is null or p.search_text like '%' || v_search || '%')
           order by p.full_name, p.code
           limit v_limit) x;
  return jsonb_build_object('rows', v_rows);
end;
$$;

revoke execute on function app.ticket_sender_options(text, integer) from public, anon;
grant execute on function app.ticket_sender_options(text, integer) to authenticated;
