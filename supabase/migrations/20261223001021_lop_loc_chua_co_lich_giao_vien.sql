-- Migration 1021 (Code D, 23/12/2026; Chat 08:37, Soi UX Đào tạo vòng 2): LOP-01 chip lọc nhanh «Chưa có lịch», «Chưa có giáo viên»
-- để cơ sở xếp dần lớp nạp (lớp riêng nạp không Time Table, lớp chưa phân công giáo viên).
-- app.list_classes, app.class_group_counts nhận thêm khoá missing (mảng, cùng nhóm là HOẶC):
--   'SCHEDULE': lớp không có khung giờ đang dùng (class_slot is_active);
--   'TEACHER' : lớp không có khung giờ đang dùng nào có giáo viên (gồm lớp chưa có khung giờ).
-- Sửa thẳng trên thân đang chạy (pg_get_functiondef), giữ bản vá 1011, 1015, 1016; mỗi chỗ thay khớp đúng một lần, không thì dừng.
-- SQL động bắt buộc vì lý do này. Chỉ mục: dùng sẵn class_slot_class_idx (class_id) where is_active (mig 100). Quyền, phạm vi không đổi.

select set_config('hmt.migration', 'on', false);

-- Các migration chạy chung một phiên: hàm tạm cùng tên của migration trước (1016) còn đó, xoá trước khi tạo.
drop function if exists pg_temp.patch_fn(regprocedure, text[]);
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1021: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

select pg_temp.patch_fn(f, array[
  $o1$  v_off boolean := nullif(p_filters ->> 'schedule_off', '')::boolean; -- 784: lọc «Có em lệch lịch» (true) hoặc không (false)
$o1$,
  $n1$  v_off boolean := nullif(p_filters ->> 'schedule_off', '')::boolean; -- 784: lọc «Có em lệch lịch» (true) hoặc không (false)
  -- Mig 1021: chip «Còn thiếu»: SCHEDULE (chưa có lịch), TEACHER (chưa có giáo viên).
  v_missing text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'missing', '[]'::jsonb)));
$n1$,
  $o2$       and (v_org is null or (c.class_type_code = 'LR') = (v_org = 'RIENG'))
$o2$,
  $n2$       and (v_org is null or (c.class_type_code = 'LR') = (v_org = 'RIENG'))
       -- Mig 1021: chip «Còn thiếu», chọn nhiều là HOẶC.
       and (cardinality(v_missing) = 0
            or ('SCHEDULE' = any (v_missing)
                and not exists (select from app.class_slot sl where sl.class_id = c.id and sl.is_active))
            or ('TEACHER' = any (v_missing)
                and not exists (select from app.class_slot sl where sl.class_id = c.id and sl.is_active and sl.teacher_id is not null)))
$n2$])
  from unnest(array['app.list_classes(jsonb,text,integer,integer)'::regprocedure,
                    'app.class_group_counts(jsonb,text[])'::regprocedure]) f;

drop function pg_temp.patch_fn(regprocedure, text[]);
select set_config('hmt.migration', '', false);
