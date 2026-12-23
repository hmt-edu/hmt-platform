-- Migration 1042 (Code E, 23/12/2026; Chat cấp số và chốt lúc 13:33). Soi UX vòng hai Kế toán, CSKH. Chỉ đổi hàm ĐỌC.
-- Không đổi bảng, ma trận quyền, dữ liệu, đợt quét sinh phiếu tái tục.
--   (1) Tái tục TT-01, TT-02: cột «Hết giờ dự kiến» trống ở phiếu của lớp chưa sinh đủ buổi (lớp nạp từ hệ thống cũ).
--       app.upsale_live (bản 863) chỉ tính theo lịch buổi đã sinh. Nay giống mig 980: lịch buổi thật trước; lịch hiện có chưa đủ giờ thì
--       ước tính theo Time Table của lớp (app.class_timetable_end); không có cả hai thì trống. Còn 0 giờ thì vẫn trống
--       (giao diện ghi «Đã hết giờ»).
--       CHỈ phần hiển thị, lọc, nhóm theo tháng của phiếu đang có. Đợt quét sinh phiếu (app.upsale_candidates, ngưỡng
--       upsale_days_left_threshold) GIỮ NGUYÊN: không có thêm em nào vào diện sinh phiếu (Chat chọn phương án chỉ đọc).
--   (2) Công nợ KT-02: app.list_receivables (bản 864) trả thêm parent_phone, chỉ khi người xem được hồ sơ phụ huynh
--       (app.can_see_branch_wide('PARENT', 'XEM', cơ sở của phụ huynh), như các màn khác); không thì null.
-- Vá trên thân đang chạy (pg_get_functiondef), mỗi chỗ thay phải khớp đúng một lần. SQL động: chỉ để chạy lại thân hàm đã vá.
-- Chỉ mục: không thêm (class_slot đã có chỉ mục theo class_id; parent đọc theo khoá chính).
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
      raise exception 'Mig 1042: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

-- (1) Ngày hết giờ dự kiến của phiếu: lịch buổi thật, thiếu thì Time Table.
select pg_temp.patch_fn('app.upsale_live(uuid[])'::regprocedure, array[
  $o1$  select t.id, h.left_hours, done.end_date
$o1$,
  $n1$  -- Mig 1042: lịch buổi đã sinh chưa đủ giờ còn thì ước tính theo Time Table của lớp (như mig 980); còn 0 giờ thì trống.
  select t.id, h.left_hours,
         coalesce(done.end_date, case when h.left_hours > 0 then app.class_timetable_end(t.class_id, h.left_hours) end)
$n1$]);

-- (2) Công nợ: SĐT phụ huynh, chỉ cho người xem được hồ sơ phụ huynh.
select pg_temp.patch_fn('app.list_receivables(jsonb, text, integer, integer)'::regprocedure, array[
  $o1$    select x.*, par.full_name as parent_name,$o1$,
  $n1$    select x.*, par.full_name as parent_name, par.phone as parent_phone, par.branch_id as parent_branch_id,$n1$,
  $o2$'parent_id', p.parent_id, 'parent_name', p.parent_name,$o2$,
  $n2$'parent_id', p.parent_id, 'parent_name', p.parent_name,
             -- Mig 1042: SĐT chỉ hiện khi người gọi xem được hồ sơ phụ huynh.
             'parent_phone', case when app.can_see_branch_wide('PARENT', 'XEM', p.parent_branch_id) then p.parent_phone end,$n2$]);

drop function pg_temp.patch_fn(regprocedure, text[]);
