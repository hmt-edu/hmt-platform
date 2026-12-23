-- Migration 1057 (Chat cấp 16:16 23/12): tab Học tập ở hồ sơ học sinh hiện tên lớp như danh sách Lớp (Soi UX LOP-01 dòng 16, khung SOI2_LOP01_trang_hoc_sinh).
-- Lỗi: app.enrollment_list chỉ trả mã lớp, nên tab Học tập của hồ sơ học sinh không dựng được tên hiển thị «Môn Khối Phân loại Trình độ»
--   mà danh sách Lớp, Kanban, trang Học sinh của lớp dùng (#1828).
-- Sửa: app.enrollment_list trả thêm 'class_info' của lớp đang xếp: môn (mã, tên), khối, phân loại, Cơ bản/Nâng cao của lớp riêng, trình độ.
--   Chỉ dữ liệu để hiện chữ; tên ghép ở giao diện bằng một hàm dùng chung (classDisplayName). Không đổi lọc, sắp, nhóm, phạm vi.
-- Ai gọi: như cũ (người dùng có quyền xem ghi danh; phạm vi do hàm kiểm). Quyền giữ nguyên (create or replace qua execute).
-- Chỉ mục: không thêm. Lớp đọc theo khoá chính (đã join sẵn «cl»), danh mục theo khoá (catalog_code, code). Chỉ tính cho dòng của trang.
-- Cách vá: thay trên THÂN ĐANG CHẠY (pg_get_functiondef, đã có vá mig 1029), chỗ thay phải khớp đúng một lần, không thì dừng.
-- SQL động: execute thân hàm đã vá (cách của mig 1029), không ghép dữ liệu người dùng.
do $do$
declare
  v_def text := pg_get_functiondef('app.enrollment_list(jsonb, text, integer, integer)'::regprocedure);
  v_old text := $o$'class_id', p.cur_class_id, 'class_code', cl.code,$o$;
  v_new text := $n$'class_id', p.cur_class_id, 'class_code', cl.code,
             -- 1057: thông tin lớp đang xếp để giao diện ghép tên hiển thị (chưa có lớp thì null).
             'class_info', case when cl.id is not null then jsonb_build_object(
               'subject_code', cl.subject_code,
               'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = cl.subject_code),
               'grade_code', cl.grade_code,
               'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = cl.class_type_code),
               'private_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = cl.private_type_code),
               'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = cl.level_code)) end,$n$;
  v_n int := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1057: enrollment_list chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_n;
  end if;
  execute replace(v_def, v_old, v_new);
end
$do$;
