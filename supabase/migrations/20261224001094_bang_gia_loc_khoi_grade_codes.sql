-- Mig 1094 (Chat 17:07 24/12, nối mig 1092): bộ lọc Khối ở Bảng giá so theo grade_codes như Gói bán (mig 1090): gói khối {6, 8}
-- ra khi lọc Khối 6 hoặc Khối 8; trước đây chỉ so khối đầu (grade_from_code) nên gói nhiều khối bị lọt.
--   * app.list_package_prices (mig 75, vá 1092): danh sách Bảng giá.
--   * app.package_ids_for_filter (mig 75): «Chọn tất cả theo bộ lọc» ở hộp Thêm bảng giá mới, dùng cùng bộ lọc (hai chỗ: đếm và lấy mã).
-- Giá trị lọc là mã khối sản phẩm (danh mục PRODUCT_GRADE); giao diện đổi danh sách chọn theo. Quyền, sắp, phân trang không đổi.
-- Chỉ mục: không thêm. Bảng gói nhỏ (vài trăm dòng), lọc chạy trên dãy đã thu hẹp bởi loại, môn, trạng thái.
-- Vá trên THÂN ĐANG CHẠY (pg_get_functiondef), số chỗ thay phải đúng như khai, không thì dừng (bài học #1733).
-- SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text, text, int);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text, p_times int) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> p_times then
    raise exception 'Mig 1094: % chỗ thay khớp % lần (phải đúng %): thân hàm đã khác, xem lại', p_fn, v_n, p_times;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

select pg_temp.patch_fn('app.list_package_prices(date,jsonb,integer,integer)'::regprocedure,
  $o$(v_grade is null or p.grade_from_code = v_grade)$o$,
  $n$(v_grade is null or v_grade = any(p.grade_codes)) /* Mig 1094 */$n$, 1);

select pg_temp.patch_fn('app.package_ids_for_filter(jsonb)'::regprocedure,
  $o$(v_grade is null or p.grade_from_code = v_grade)$o$,
  $n$(v_grade is null or v_grade = any(p.grade_codes)) /* Mig 1094 */$n$, 2);

drop function pg_temp.patch_fn(regprocedure, text, text, int);
select set_config('hmt.migration', '', false);
