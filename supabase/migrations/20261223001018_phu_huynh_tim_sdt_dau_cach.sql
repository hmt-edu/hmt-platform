-- Migration 1018 (Chat cấp số 05:23 23/12; việc sau #1718; rủi ro CAO vì đổi hàm đọc, không đổi quyền).
-- Lỗi: KH-01 Phụ huynh gõ SĐT có dấu cách, chấm, gạch («0912 345 678», «0912.345.678») không ra phụ huynh: app.list_parents và
--   app.parent_group_counts so parent.search_text (chữ số liền) với chữ gõ nguyên dấu. Danh sách Học sinh đã sửa ở mig 1007.
-- Sửa: chữ tìm chỉ gồm chữ số và dấu cách, chấm, gạch, ngoặc thì khớp thêm search_text với riêng phần chữ số
--   (app.search_phone_digits, mig 1007). Chữ tìm khác (tên, mã) không đổi.
-- Sửa thẳng trên thân đang chạy (pg_get_functiondef, bản 996), không chép file (bài học #1733): mỗi hàm thay đúng một chỗ,
--   khớp khác 1 lần thì dừng. Quyền không đổi (create or replace giữ quyền). Phụ huynh chỉ đọc ở Toàn hệ thống và Cơ sở
--   (R-CRM-26), giáo viên, trợ giảng không gọi được hai hàm này nên không đụng R-GV-13.
-- Chỉ mục: không thêm. Dùng parent_search_idx (gin trigram) có sẵn, như chữ tìm thường.
-- SQL động: execute thân hàm đã thay (cách vá của mig 1011), không có dữ liệu người dùng.

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1018: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- Luật (cả hai hàm, cùng một câu để số đếm Group By khớp danh sách): gõ SĐT có dấu vẫn tìm ra phụ huynh theo SĐT 1, SĐT 2.
select pg_temp.patch_fn('app.list_parents(jsonb,text,integer,integer)'::regprocedure,
  $o$and (v_search is null or p.search_text like '%' || v_search || '%')$o$,
  $n$and (v_search is null or p.search_text like '%' || v_search || '%'
            -- Mig 1018: gõ SĐT có dấu cách, chấm, gạch thì so phần chữ số với search_text (có SĐT 1, SĐT 2).
            or p.search_text like '%' || app.search_phone_digits(p_filters ->> 'search') || '%')$n$);

select pg_temp.patch_fn('app.parent_group_counts(jsonb,text[])'::regprocedure,
  $o$and (v_search is null or p.search_text like '%' || v_search || '%')$o$,
  $n$and (v_search is null or p.search_text like '%' || v_search || '%'
            -- Mig 1018: gõ SĐT có dấu cách, chấm, gạch thì so phần chữ số với search_text (có SĐT 1, SĐT 2).
            or p.search_text like '%' || app.search_phone_digits(p_filters ->> 'search') || '%')$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
