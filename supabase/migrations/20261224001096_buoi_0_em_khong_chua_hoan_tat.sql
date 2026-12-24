-- Mig 1096 (Chat 17:25 24/12, Soi UX dao-tao 175; nối mig 1032): buổi đã chốt mà danh sách 0 em đang hiệu lực KHÔNG vào danh sách
-- «Buổi chưa hoàn tất» (lọc nhanh Chưa hoàn tất của BUOI-01) và không đếm vào Group By của danh sách này, nên không hiện quá hạn.
-- Luật (mig 1032): buổi này không có hạn, không có việc của giáo viên. Không đổi tình trạng buổi, trừ giờ, dấu Đúng hạn/Trễ hạn.
--   * app.session_pending_list (bản đang chạy, mig 865).
--   * app.session_pending_group_counts (bản đang chạy, mig 865).
-- Điều kiện «có em»: exists một dòng app.session_attendance is_active của buổi, giống attendance_total trong app.session_progress.
-- Chỉ mục: không thêm. Tra theo session_id dùng unique (session_id, student_id) sẵn có. Quyền, phạm vi không đổi.
-- Vá trên THÂN ĐANG CHẠY (pg_get_functiondef), chỗ thay khớp đúng một lần, không thì dừng (bài học #1733). Chú thích dạng /* */.
-- SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text, text);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1096: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

select pg_temp.patch_fn('app.session_pending_list(jsonb,integer,integer)'::regprocedure,
  $o$     where s.status_code = 'DA_CHOT'
$o$,
  $n$     where s.status_code = 'DA_CHOT'
       /* Mig 1096: buổi 0 em đang hiệu lực không có việc, không vào danh sách chưa hoàn tất (mig 1032) */
       and exists (select from app.session_attendance sa where sa.session_id = s.id and sa.is_active)
$n$);

select pg_temp.patch_fn('app.session_pending_group_counts(jsonb,text[])'::regprocedure,
  $o$     where s.status_code = 'DA_CHOT'
$o$,
  $n$     where s.status_code = 'DA_CHOT'
       /* Mig 1096: như session_pending_list */
       and exists (select from app.session_attendance sa where sa.session_id = s.id and sa.is_active)
$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
