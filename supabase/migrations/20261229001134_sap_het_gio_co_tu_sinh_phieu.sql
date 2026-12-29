-- Migration 1134 (code-d, 29/12/2026; Chat 09:46 cấp số; thư Chat 09:37 mục 4, GD-07 Sắp hết giờ).
-- Ô «Phiếu tái tục» khi chưa có phiếu ghi «Chưa có phiếu · chờ đợt quét đêm» cả khi cơ sở TẮT tự sinh phiếu
-- (upsale_auto_generate_enabled = false; staging đang tắt cả 4 cơ sở): sai, vì đợt quét đêm không sinh phiếu cho cơ sở đó.
-- Sửa app.list_expiring_enrollments: mỗi dòng trả thêm «upsale_auto» = app.get_setting_bool('upsale_auto_generate_enabled',
-- cơ sở của lớp) (đúng điều kiện app.generate_upsale_tickets dùng, R-GD-13). Giao diện: tắt thì chỉ ghi «Chưa có phiếu».
-- Chỉ tính cho dòng của trang (tối đa list_page_size_max), không cho cả tập lọc.
-- Quyền, cờ tính năng, bộ lọc, sắp xếp, Group By không đổi.
-- VÁ TRÊN THÂN ĐANG CHẠY (pg_get_functiondef, bản 980 + vá 1059, 1068): chỗ thay khớp đúng 1 lần, không khớp thì dừng; SQL động vì lý do này.
-- Chỉ mục: không thêm (tham số đọc theo khoá setting_key, branch_id có sẵn).

select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text[]);
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1134: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

select pg_temp.patch_fn('app.list_expiring_enrollments(jsonb,integer,integer)'::regprocedure, array[
  $o1$'upsale_code', (select u.code from app.upsale_ticket u where u.student_id = p.student_id and u.class_id = p.class_id and u.closed_at is null))$o1$,
  $n1$'upsale_code', (select u.code from app.upsale_ticket u where u.student_id = p.student_id and u.class_id = p.class_id and u.closed_at is null),
           -- Mig 1134 (Chat 09:37 29/12): cơ sở của lớp có bật tự sinh phiếu tái tục không (đợt quét đêm chỉ sinh khi bật).
           'upsale_auto', app.get_setting_bool('upsale_auto_generate_enabled', c.branch_id))$n1$]);

drop function pg_temp.patch_fn(regprocedure, text[]);

select set_config('hmt.migration', '', false);
