-- Migration 1026 (Code E, 23/12/2026; Chat 10:12, Code F đo trên staging: cột Mã Báo giá ra 0010, 0009, 0002, 0005…):
-- danh sách Báo giá sắp cột Mã theo CHÍNH MÃ, không theo thời điểm tạo. Báo giá nạp từ Sheet có created_at là lúc nạp,
-- không theo thứ tự mã, nên «Mã mới nhất» theo created_at bị xáo.
-- Thêm hai kiểu sắp cho app.list_quotations: code_desc, code_asc (so chữ theo byte, collate "C", để dấu gạch và chữ số
-- không bị bộ so chữ ngôn ngữ bỏ qua). Các kiểu cũ (created_*, total_desc, valid_asc) giữ nguyên.
-- Đơn hàng: cột Mã không cho sắp (orderConfig), không cùng lỗi, không đổi.
-- Sửa thẳng trên thân đang chạy (pg_get_functiondef) như mig 1016, 1021: mỗi chỗ thay khớp đúng một lần, không thì dừng.
-- SQL động bắt buộc vì lý do này. Hàm tạm drop trước và sau (1016 để sót, xem thư Code D 09:33).
-- Chỉ mục: không thêm. Sắp xếp làm trên tập đã lọc theo phạm vi (CTE f), phân trang không đổi; quotation_code_key có sẵn.
-- Quyền, phạm vi cơ sở không đổi (create or replace giữ quyền).

select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text[]);
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1026: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

-- Hai chỗ thay: (a) thứ tự lấy trang; (b) thứ tự gom dòng của trang (phải cùng thứ tự với (a)).
select pg_temp.patch_fn('app.list_quotations(jsonb, text, integer, integer)'::regprocedure, array[
  $o1$              case when p_sort = 'valid_asc' then f.valid_until end asc nulls last,
$o1$,
  $n1$              case when p_sort = 'valid_asc' then f.valid_until end asc nulls last,
              -- Mig 1026: cột Mã sắp theo chính mã.
              case when p_sort = 'code_desc' then f.code collate "C" end desc,
              case when p_sort = 'code_asc' then f.code collate "C" end asc,
$n1$,
  $o2$                      case when p_sort = 'valid_asc' then p.valid_until end asc nulls last,
$o2$,
  $n2$                      case when p_sort = 'valid_asc' then p.valid_until end asc nulls last,
                      case when p_sort = 'code_desc' then p.code collate "C" end desc,
                      case when p_sort = 'code_asc' then p.code collate "C" end asc,
$n2$]);

drop function pg_temp.patch_fn(regprocedure, text[]);
