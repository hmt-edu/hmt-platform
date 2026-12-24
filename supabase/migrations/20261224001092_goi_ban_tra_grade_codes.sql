-- Mig 1092 (Chat 15:48, cấp số 16:03 24/12; tester thấy gói khối {6, 8} hiện «Khối 6 đến Khối 8» mà lọc Khối 7 không ra):
-- hai hàm danh sách gói trả thêm grade_codes (mọi khối sản phẩm bán được, mig 674) để giao diện hiện cột Khối theo danh sách,
-- không theo khối đầu–cuối.
--   * app.list_sales_packages (mig 1090, Gói bán): thêm cột grade_codes vào mỗi dòng.
--   * app.list_package_prices (mig 75, Bảng giá): thêm 'grade_codes' vào mỗi dòng.
-- Chỉ thêm trường trả về: lọc, sắp, quyền không đổi (list_sales_packages vẫn security invoker theo RLS; list_package_prices vẫn kiểm
-- Cấu hình bán hàng · Xem). Không thêm chỉ mục.
-- Vá trên THÂN ĐANG CHẠY (pg_get_functiondef), chỗ thay phải khớp đúng một lần, không thì dừng (bài học #1733).
-- SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text, text);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1092: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

select pg_temp.patch_fn('app.list_sales_packages(jsonb,text,integer,integer)'::regprocedure,
  $o$f.is_active, f.legacy_ref$o$,
  $n$f.is_active, f.legacy_ref, f.grade_codes /* Mig 1092 */$n$);

select pg_temp.patch_fn('app.list_package_prices(date,jsonb,integer,integer)'::regprocedure,
  $o$'grade_from_code', g.grade_from_code, 'grade_to_code', g.grade_to_code,$o$,
  $n$'grade_from_code', g.grade_from_code, 'grade_to_code', g.grade_to_code, 'grade_codes', to_jsonb(g.grade_codes), /* Mig 1092 (chú thích khối, không dùng -- vì phần sau cùng dòng) */$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
