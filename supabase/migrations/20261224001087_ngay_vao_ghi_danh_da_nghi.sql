-- Mig 1087 (Code A, 24/12/2026; Chat 10:40 giao, 11:00 chốt (a)+(b), PR riêng; mức CAO vì đổi hàm đọc danh sách Ghi danh).
-- Lỗi (Chat 10:40; Migrate 10:58 xác nhận trên staging): 96 ghi danh CS4 đã nghỉ trống «Ngày vào lớp». Ngày vào của file ĐÃ lưu ở
-- app.enrollment.start_date (hàm nạp bản 997, 928, 947 ghi ngay_vao_lop cho mọi tình trạng); chỉ dòng xếp lớp là không tạo khi thiếu ngày
-- dừng (mig 966, 997). Hàm đọc lấy ngày từ dòng xếp lớp đang mở nên ghi danh đã nghỉ để trống.
-- Sửa:
--   (a) app.enrollment_list, cột class_start_date («Ngày vào lớp» ở danh sách Ghi danh): không có dòng xếp lớp đang mở thì lấy ngày vào của dòng
--       xếp lớp gần nhất; không có dòng nào mà ghi danh Dừng, Hoàn thành thì lấy ngày bắt đầu của ghi danh.
--   (b) Hồ sơ ghi danh: chỉ giao diện («Lớp đã học: … (dữ liệu cũ, vào lớp dd/mm/yyyy, không có ngày rời)», lấy ngày bắt đầu của ghi danh).
-- Không đổi (Chat chốt): không tạo dòng xếp lớp, không đoán ngày rời, không cột mới, không nạp lại. Sĩ số, điểm danh, trừ giờ, báo cáo vào mới,
-- rời lớp vẫn đọc app.enrollment_class. Lọc, sắp, Group By của danh sách không đổi.
-- app.enrollment_list: bản 991, vá 1029, 1057. Vá trên THÂN ĐANG CHẠY (pg_get_functiondef), chỗ thay phải khớp đúng một lần, không thì dừng
-- (bài học #1733). SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
-- Chỉ mục: không thêm. Dòng xếp lớp đọc theo enrollment_id (chỉ mục sẵn có), chỉ cho dòng của trang. Quyền, phạm vi không đổi.
select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text, text);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1087: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

select pg_temp.patch_fn('app.enrollment_list(jsonb,text,integer,integer)'::regprocedure,
  $o$'class_start_date', (select ec.start_date from app.enrollment_class ec where ec.enrollment_id = p.id and ec.end_date is null order by ec.start_date desc limit 1),$o$,
  $n$'class_start_date', coalesce(
               (select ec.start_date from app.enrollment_class ec where ec.enrollment_id = p.id and ec.end_date is null order by ec.start_date desc limit 1),
               (select ec.start_date from app.enrollment_class ec where ec.enrollment_id = p.id order by ec.end_date desc, ec.start_date desc limit 1), -- Mig 1087
               case when p.status_code in ('DUNG', 'HOAN_THANH') then p.start_date end), -- Mig 1087: ghi danh nạp cũ không có dòng xếp lớp$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
