-- Migration 1014 (Chat 04:32 23/12; luật R-GV-13: giáo viên, trợ giảng không thấy, không dò được SĐT phụ huynh; rủi ro CAO vì đổi quyền đọc).
-- Lỗi: app.teacher_my_classes (cổng Giáo viên, «Lớp của tôi») tìm theo search_text của lớp. Lớp riêng nạp từ Sheet có mã cũ
-- «LR-SĐT|họ tên|ngày sinh-môn» nằm trong search_text, nên giáo viên gõ SĐT phụ huynh là ra lớp riêng của em (dò được SĐT).
-- Sửa: tìm theo mã lớp (và tên lớp «môn + khối» như cũ), không theo search_text. Đúng ý mig 761 («tìm theo mã lớp và tên lớp»).
-- Đã soát các hàm khác Chat nêu (đọc chéo #1747): session_list, session_group_counts, session_pending_list, session_pending_group_counts,
-- attendance_board đều mở đầu bằng app.session_read_scope(), hàm này chặn mọi phạm vi khác TOAN_HE_THONG, CO_SO, nên giáo viên, trợ giảng
-- (ma trận mặc định SESSION · XEM = DUOC_PHAN_CONG) không gọi được. Không sửa các hàm đó; bài 1014 giữ luật này (giáo viên bị chặn).
-- Cách sửa: thay trên THÂN HÀM ĐANG CHẠY (pg_get_functiondef), chỗ thay phải khớp đúng một lần, không thì dừng (bài học #1733).
-- SQL động có chủ đích, lý do như trên. Quyền giữ nguyên. Chỉ mục: không thêm (tập lớp của một giáo viên nhỏ).
select set_config('hmt.migration', 'on', false);

do $$
declare
  v_fn regprocedure := (select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'app' and p.proname = 'teacher_my_classes')::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old constant text := $o$and (v_search is null or k.search_text like '%' || v_search || '%'$o$;
  v_new constant text := $n$and (v_search is null
              -- Mig 1014 (R-GV-13): tìm theo mã lớp, không theo search_text (lớp riêng có mã cũ chứa SĐT phụ huynh).
              or app.fold_text(k.code) like '%' || v_search || '%'$n$;
  v_n integer := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1014: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(v_def, v_old, v_new);
end $$;

select set_config('hmt.migration', '', false);
