-- Migration 1071 (Chat 07:08 24/12 cấp số 1071; Soi UX Đào tạo 163, GD-02): hồ sơ ghi danh nạp từ hệ cũ ghi số giờ đã học trước khi nạp.
-- Lỗi: ghi danh nạp từ file cũ hiện «Giờ cấp 26, Đã học 0» dù em đã học trước khi nạp (luật 08/12: chỉ nạp giờ còn lại), nhân viên hiểu nhầm.
-- Sửa: app.enrollment_record trả thêm 'legacy_studied_hours' = giờ «Đã học» ghi trong file ghi danh cũ (app.legacy_enrollment_check.studied_hours,
--   đã có cho mọi ghi danh nạp). Không phải ghi danh nạp, hoặc file ghi 0 giờ, thì null. Giao diện chỉ hiện một dòng chú thích dưới Quỹ giờ.
-- Không đổi: quỹ giờ, Đã học, Còn lại vẫn tính như cũ (chỉ phần còn lại được nạp). Không thêm cột, không vá hàm nạp.
-- Quyền: dòng đối chiếu chỉ người có ATTENDANCE DUYET đọc thẳng; ở đây chỉ lộ MỘT con số giờ của ghi danh mà người xem đã được
--   app.enrollment_record kiểm phạm vi. Chỉ mục: không thêm (dòng đối chiếu đọc theo enrollment_id, unique).
-- Cách vá: thay trên THÂN ĐANG CHẠY (pg_get_functiondef), chỗ thay phải khớp đúng một lần, không thì dừng. SQL động có chủ đích (lý do như trên).
select set_config('hmt.migration', 'on', false);

do $$
declare
  v_fn constant regprocedure := 'app.enrollment_record(uuid)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old constant text := $o$'past_class', app.enrollment_past_class(e.id),$o$;
  v_new constant text := $n$'past_class', app.enrollment_past_class(e.id),
    -- 1071: giờ đã học ghi trong file cũ trước khi nạp (chỉ ghi danh nạp, khác 0); chỉ để hiện chú thích.
    'legacy_studied_hours', (select nullif(k.studied_hours, 0) from app.legacy_enrollment_check k where k.enrollment_id = e.id),$n$;
  v_n integer := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1071: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(v_def, v_old, v_new);
end $$;

select set_config('hmt.migration', '', false);
