-- Migration 1124 (Code E, 27/12/2026; Ra soát 15:01, Chat 15:16, sau mig 1123 Q-205): cổng Giáo viên đếm sĩ số CÙNG phép với CRM.
-- Trước: app.teacher_my_classes, app.teacher_classes_overview (vá 1123) đếm mọi ghi danh có dòng xếp lớp đang mở, trừ BAO_LUU; CRM
-- (app.list_classes) chỉ đếm DA_XEP_LOP, DANG_HOC. Dòng xếp lớp mở của ghi danh Dừng, Hoàn thành, Chờ xếp lớp (dữ liệu nạp, Dừng thiếu
-- ngày ra lớp) làm hai sĩ số lệch nhau. Sau: cả hai chỉ đếm DA_XEP_LOP, DANG_HOC; số em bảo lưu (on_hold_count) giữ như 1123.
-- Chỉ mục: không thêm. Cách vá: thay trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ khớp đúng một lần, không thì dừng.
-- SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1124: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- (1) Lớp của tôi: sĩ số cùng phép với app.list_classes.
select pg_temp.patch_fn('app.teacher_my_classes(boolean,integer,integer,text,text,text,text,uuid,text)'::regprocedure,
  $o$                                       and e.status_code <> 'BAO_LUU'),$o$,
  $n$                                       and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')),$n$);

-- (2) Tổng quan Lớp của tôi: ô Học sinh cùng phép.
select pg_temp.patch_fn('app.teacher_classes_overview()'::regprocedure,
  $o$     and e.status_code <> 'BAO_LUU';$o$,
  $n$     and e.status_code in ('DA_XEP_LOP', 'DANG_HOC');$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
