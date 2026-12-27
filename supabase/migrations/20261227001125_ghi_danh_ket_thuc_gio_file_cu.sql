-- Mig 1125 (Chat 16:03 27/12, Tester 15:42 mục 8; mức THẤP: chỉ thêm một khoá đọc).
-- Ghi danh nạp ở tình trạng Dừng hoặc Hoàn thành mà file cũ còn giờ: sổ giờ không giữ số đó, hồ sơ ghi danh chỉ hiện «File cũ: …»
-- khi có dấu «Cần kiểm giờ» (mig 1098). Nhân viên không tra được file còn bao nhiêu giờ.
-- Luật:
--   L1 app.enrollment_record trả thêm khoá 'closed_file_hours_left': giờ còn lại đúng như file cũ (app.legacy_enrollment_check.file_hours_left,
--      mig 1097) khi ghi danh ở tình trạng Dừng hoặc Hoàn thành và file còn giờ (> 0). Trường hợp khác là null.
--      Chỉ đọc: không đổi sổ giờ, không đổi dấu «Cần kiểm giờ». Giao diện hiện bằng đúng dòng «File cũ: còn N giờ» của khối kiểm giờ.
--   L2 Ai đọc: như hồ sơ ghi danh (quyền kiểm sẵn trong hàm). Cùng phạm vi với khoá 'hours_check' của mig 1098.
-- Chỉ mục: không thêm (legacy_enrollment_check.enrollment_id unique).
-- Vá trên thân đang chạy (pg_get_functiondef), chỗ thay khớp đúng 1 lần. SQL động có chủ đích: execute thân hàm đã thay.
select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1125: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- L1.
select pg_temp.patch_fn('app.enrollment_record(uuid)'::regprocedure,
  $o$'legacy_studied_hours', $o$,
  $n$'closed_file_hours_left', (select k.file_hours_left from app.legacy_enrollment_check k
      where k.enrollment_id = e.id and e.status_code in ('DUNG', 'HOAN_THANH') and k.file_hours_left > 0) /* 1125 L1 */,
    'legacy_studied_hours', $n$);

drop function pg_temp.patch_fn(regprocedure, text, text);

select set_config('hmt.migration', '', false);
