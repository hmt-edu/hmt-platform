-- Mig 1095 (Chat 17:25 24/12 cấp số; ý THẤP của Ra soát ở #1950): mở ảnh đã bị người dùng xoá tay thì báo đúng «đã được xoá».
-- Trước: app.file_authorize_view gặp mọi dòng DA_XOA đều báo HMT_TEP_DA_DON «Ảnh đã được dọn theo quy định lưu trữ».
-- Tab khác còn mở ảnh vừa bị xoá tay (app.delete_test_file, mig 1091) thì câu đó sai nguyên nhân.
-- Luật: DA_XOA mà có deleted_by (xoá tay, mig 1091; giữ cả sau khi việc dọn đêm xoá tệp trên Drive) thì HMT_TEP_DA_XOA «Ảnh này đã được xoá.»
--       (cùng câu với lần xoá thứ hai ở app.delete_test_file); DA_XOA còn lại (việc dọn theo hạn lưu trữ) giữ HMT_TEP_DA_DON. Quyền xem không đổi.
-- Cách sửa: vá trên THÂN ĐANG CHẠY (pg_get_functiondef), chỗ thay phải khớp đúng một lần, không thì dừng (bài học #1733).
--   Bản đang chạy: mig 782 (665 trước đó). SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
-- Chỉ mục: không thêm (đọc một dòng theo khoá chính).
select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1095: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

select pg_temp.patch_fn('app.file_authorize_view(uuid)'::regprocedure,
  $o$  if f.status = 'DA_XOA' then
    perform app.raise_error('HMT_TEP_DA_DON', 'Ảnh đã được dọn theo quy định lưu trữ.');$o$,
  $n$  -- Mig 1095: ảnh người dùng xoá tay (có deleted_by, mig 1091) báo «đã được xoá», không phải «đã được dọn».
  if f.status = 'DA_XOA' and f.deleted_by is not null then
    perform app.raise_error('HMT_TEP_DA_XOA', 'Ảnh này đã được xoá.');
  end if;
  if f.status = 'DA_XOA' then
    perform app.raise_error('HMT_TEP_DA_DON', 'Ảnh đã được dọn theo quy định lưu trữ.');$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);

select set_config('hmt.migration', '', false);
