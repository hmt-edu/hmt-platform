-- Tìm toàn hệ thống (CHUNG-11): (a) dòng phụ của Đơn hàng, Phiếu thu, Lớp hiện tên trạng thái, không hiện mã kỹ thuật (Soi UX, Code F 23/12/2026,
-- Chat 14:46: kết quả lớp hiện «DA_DUYET»). Mig 552 trả thẳng status_code; tên lấy ở danh mục ORDER_STATUS, RECEIPT_STATUS, CLASS_STATUS
-- (app.catalog_item), không có tên thì giữ mã. Các loại khác không lộ mã: Học sinh (tên phụ huynh), Khách hàng (SĐT), Nhân viên (tên đăng nhập),
-- Lead, Cơ hội (mã giai đoạn L1, C2… là mã nghiệp vụ hiện trên mọi màn).
-- Ai gọi: người dùng đăng nhập (hàm chạy bằng quyền người gọi, RLS các bảng lo phạm vi; không đổi). Đầu vào, kết quả như mig 552.
-- Thêm (Chat 15:12): gõ SĐT có dấu cách («0912 345 678») thì ra «Không tìm thấy», vì chữ tìm giữ dấu cách còn search_text lưu số liền.
--   Ô tìm trông như SĐT (bắt đầu 0 hoặc +84, đủ 9 chữ số trở lên; chỉ gồm chữ số và dấu cách, chấm, gạch, ngoặc) thì tìm bằng riêng chữ số,
--   +84 đổi về 0. Chữ số khác (vd «2026 2027», mã năm) giữ nguyên dấu cách như cũ (Ra soát 15:3x). Viết thẳng biểu thức trong hàm vì
--   search_records chạy bằng quyền người gọi, còn app.search_phone_digits (mig 1007) không mở cho người dùng.
-- Sửa trên thân đang chạy (mig 1012 đã vá hàm này), mỗi chỗ thay phải khớp đúng một lần. Chỉ mục: không thêm (tra danh mục theo khoá chính).
do $do$
declare
  v_def text := pg_get_functiondef('app.search_records(text)'::regprocedure);
  v_old text[] := array[
    $o$v_q text := app.fold_text(btrim(coalesce(p_query, '')));$o$,
    $o$p.full_name, d.status_code, d.code$o$,
    $o$p.full_name, r.status_code, r.code$o$,
    $o$c.code, c.status_code, c.code$o$];
  v_new text[] := array[
    $n$v_q text := case /* Mig 1050: SĐT (bắt đầu 0 hoặc +84, đủ 9 chữ số trở lên) có dấu cách, chấm, gạch thì lấy riêng chữ số, +84 về 0 */
                     when btrim(coalesce(p_query, '')) ~ '^(\+84|0)[0-9 .()-]*$'
                      and length(regexp_replace(p_query, '[^0-9]', '', 'g')) >= 9
                     then regexp_replace(regexp_replace(btrim(p_query), '[^0-9+]', '', 'g'), '^\+84', '0')
                     else app.fold_text(btrim(coalesce(p_query, ''))) end;$n$,
    $n$p.full_name, coalesce((select i.name from app.catalog_item i where i.catalog_code = 'ORDER_STATUS' and i.code = d.status_code), d.status_code), d.code$n$,
    $n$p.full_name, coalesce((select i.name from app.catalog_item i where i.catalog_code = 'RECEIPT_STATUS' and i.code = r.status_code), r.status_code), r.code$n$,
    $n$c.code, coalesce((select i.name from app.catalog_item i where i.catalog_code = 'CLASS_STATUS' and i.code = c.status_code), c.status_code), c.code$n$];
  v_n int;
begin
  for i in 1 .. array_length(v_old, 1) loop
    v_n := (length(v_def) - length(replace(v_def, v_old[i], ''))) / length(v_old[i]);
    if v_n <> 1 then
      raise exception 'Mig 1050: search_records chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', i, v_n;
    end if;
    v_def := replace(v_def, v_old[i], v_new[i]);
  end loop;
  execute v_def;
end
$do$;
