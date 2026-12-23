-- Migration 1030 (Chat 11:41 23/12, cấp số 1030; tiếp mig 1011, 1012, luật R-GV-13 và Soi UX 22/12 «mã cũ chỉ hiện phần mã»).
-- Lỗi: app.enrollment_record (bản 980) trả nguyên mã cũ của ghi danh (legacy_ref). Mã này ghép mã cũ học sinh «SĐT|họ tên|ngày sinh» với mã lớp,
-- nên có SĐT phụ huynh, họ tên, ngày sinh. Giao diện chỉ hiện phần mã (maCuHienThi), nhưng API vẫn trả nguyên chuỗi.
-- Sửa: trả app.legacy_ref_safe(e.legacy_ref) (mig 1011: cắt đúng luật maCuHienThi) cho MỌI vai. Giáo viên vốn không gọi được hàm này
-- (app.enrollment_read_scope chỉ nhận Toàn hệ thống, Cơ sở).
--   * Giao diện không đổi: maCuHienThi(legacy_ref_safe(x)) = maCuHienThi(x). Hồ sơ ghi danh không có ô sửa mã cũ (khoá nạp lại).
--   * Không đổi giá trị trong DB (khoá nạp lại); tìm theo mã cũ ở máy chủ như cũ.
-- Cách vá: thay trên THÂN ĐANG CHẠY (pg_get_functiondef), chỗ thay phải khớp đúng một lần, không thì dừng. SQL động có chủ đích.
-- Quyền: không đổi. Chỉ mục: không thêm.
select set_config('hmt.migration', 'on', false);

do $$
declare
  v_fn regprocedure := 'app.enrollment_record(uuid)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old constant text := $o$'legacy_ref', e.legacy_ref,$o$;
  -- Luật (mig 1030): hồ sơ ghi danh chỉ trả phần mã của mã cũ, không trả SĐT, họ tên, ngày sinh trong mã cũ.
  v_new constant text := $n$'legacy_ref', app.legacy_ref_safe(e.legacy_ref) /* Mig 1030: chỉ phần mã của mã cũ */,$n$;
  v_n integer := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1030: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(v_def, v_old, v_new);
end $$;

select set_config('hmt.migration', '', false);
