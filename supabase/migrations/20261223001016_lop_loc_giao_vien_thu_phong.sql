-- Migration 1016 (Code D, 23/12/2026; Soi UX Đào tạo dòng 6): LOP-01 Lớp lọc được theo Giáo viên, Thứ, Phòng
-- (kịch bản: quản lý tìm «các lớp của cô X tối Thứ 2»). Thêm ba khoá lọc cho app.list_classes và app.class_group_counts:
--   teacher_id (uuid): lớp có khung giờ đang dùng do giáo viên đó dạy chính;
--   weekday (1 = Thứ 2 … 7 = Chủ nhật): lớp có khung giờ đang dùng vào thứ đó;
--   room_id (uuid): lớp có khung giờ đang dùng ở phòng đó.
-- Có nhiều khoá thì cùng một khung giờ phải khớp tất cả («cô X, Thứ 2» là buổi Thứ 2 của cô X, không phải cô X dạy hôm khác).
-- Sửa thẳng trên thân đang chạy (pg_get_functiondef), không chép file: giữ bản vá của migration khác (1011 che mã cũ, 1015 sắp xếp).
-- Mỗi chỗ thay phải khớp đúng một lần, không thì dừng. SQL động bắt buộc vì lý do này.
-- Chỉ mục: dùng sẵn class_slot_class_idx, class_slot_teacher_idx, class_slot_room_idx (mig 100). Không thêm.
-- Quyền, phạm vi cơ sở, phân trang không đổi. Group By theo Giáo viên, Thứ chưa làm (một lớp nhiều khung giờ, nhiều giáo viên).

select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1016: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

-- Cùng hai chỗ thay cho cả hai hàm: (a) đọc ba khoá lọc; (b) điều kiện lọc.
select pg_temp.patch_fn(f, array[
  $o1$  v_off boolean := nullif(p_filters ->> 'schedule_off', '')::boolean; -- 784: lọc «Có em lệch lịch» (true) hoặc không (false)
$o1$,
  $n1$  v_off boolean := nullif(p_filters ->> 'schedule_off', '')::boolean; -- 784: lọc «Có em lệch lịch» (true) hoặc không (false)
  -- Mig 1016: lọc theo Giáo viên, Thứ, Phòng của khung giờ đang dùng.
  v_teacher uuid := nullif(p_filters ->> 'teacher_id', '')::uuid;
  v_weekday integer := nullif(p_filters ->> 'weekday', '')::integer;
  v_room uuid := nullif(p_filters ->> 'room_id', '')::uuid;
$n1$,
  $o2$       and (v_org is null or (c.class_type_code = 'LR') = (v_org = 'RIENG'))
$o2$,
  $n2$       and (v_org is null or (c.class_type_code = 'LR') = (v_org = 'RIENG'))
       -- Mig 1016: cùng một khung giờ đang dùng khớp mọi khoá đã chọn.
       and ((v_teacher is null and v_weekday is null and v_room is null)
            or exists (select from app.class_slot sl
                        where sl.class_id = c.id and sl.is_active
                          and (v_teacher is null or sl.teacher_id = v_teacher)
                          and (v_weekday is null or sl.weekday = v_weekday)
                          and (v_room is null or sl.room_id = v_room)))
$n2$])
  from unnest(array['app.list_classes(jsonb,text,integer,integer)'::regprocedure,
                    'app.class_group_counts(jsonb,text[])'::regprocedure]) f;
