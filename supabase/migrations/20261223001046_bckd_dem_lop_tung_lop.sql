-- Migration 1046 (Code E, 23/12/2026; anh Trường đổi luật 14:03 qua Chat, Chat cấp số; CAO vì đổi hàm báo cáo).
-- Anh chốt: lớp Toán đã tách Đại, Hình thì đếm là HAI lớp. Mọi chỗ đếm SỐ LỚP của báo cáo kinh doanh đếm theo từng lớp, gỡ cách đếm
-- theo nhóm lớp (app.class_group) của mig 960 (Q-130).
--   (1) app.bckd_e_scale_dims: số lớp theo từng lớp; sĩ số trung bình = lượt học sinh trong các lớp / số lớp (lớp chung, không tính
--       kèm riêng), ở từng chiều và ở đầu thẻ (app.bckd_e_scale chia group_students / group_classes: group_students nay là lượt).
--       Số HỌC SINH giữ không trùng (một em học cả Đại và Hình của một nhóm vẫn là một em). Lấp đầy vốn đã theo lớp.
--   (2) app.bckd_t2_head: thẻ «Lớp đang chạy» đếm từng lớp.
--   (3) app.bckd_t1_m17: lớp cần chú ý tính trên từng lớp (giữ tham số đọc một lần của mig 1023, tách kèm riêng của mig 970,
--       tái tục từng lớp của mig 963).
--   (4) app.bckd_e_m16: số lớp và các ô VANG/VUA/DAY/CHUA_DAT đếm từng lớp.
--   (5) app.report_class_table: total đếm từng lớp (bằng số dòng).
-- Giữ: học sinh không trùng (M13), lớp kèm riêng tách riêng, tái tục theo em (mig 963), chiều Môn vẫn gộp Đại, Hình thành Toán nhưng
-- đếm từng lớp. Ngoài báo cáo KD không hàm nào đếm lớp theo nhóm (dò mọi «coalesce(…group_id…)» trong migration).
-- Vá trên thân đang chạy (pg_get_functiondef), mỗi chỗ thay khớp đúng một lần. Quyền giữ nguyên. Chỉ mục: không thêm. SQL động: chỉ để
-- chạy lại thân hàm đã vá.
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
      raise exception 'Mig 1046: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

-- (1) Quy mô lớp theo chiều: số lớp, sĩ số trung bình theo từng lớp; số học sinh giữ không trùng trong nhóm.
select pg_temp.patch_fn('app.bckd_e_scale_dims(uuid[], date)'::regprocedure, array[
  $o1$  select u.dim, u.key, count(*), sum(u.n), count(*) filter (where not u.is_private), coalesce(sum(u.n) filter (where not u.is_private), 0),
         case when u.dim <> 'mode' and count(*) filter (where not u.is_private) > 0
              then round(sum(u.n) filter (where not u.is_private) / count(*) filter (where not u.is_private)::numeric, 1) end, -- allow-number: một chữ số lẻ
         case when u.dim <> 'mode' then app.bckd_pct(max(f.num), max(f.den)) end,
         max(f.num), max(f.den)
    from per_unit u
    join fill f on f.dim = u.dim and f.key = u.key
   group by u.dim, u.key;$o1$,
  $n1$  -- Mig 1046 (anh chốt 14:03 23/12): SỐ LỚP đếm từng lớp (Đại, Hình là hai lớp); sĩ số trung bình = lượt học sinh trong các lớp
  -- chung / số lớp chung. Số học sinh vẫn đếm không trùng theo per_unit (mig 960). Cột group_students nay là LƯỢT học sinh trong
  -- các lớp chung (chỉ app.bckd_e_scale dùng, để chia ra sĩ số trung bình ở đầu thẻ; số học sinh hiện ra lấy cột students).
  ,
  pc as (
    select p.dim, p.key, count(*) as classes, count(*) filter (where not p.is_private) as group_classes,
           coalesce(sum(p.n) filter (where not p.is_private), 0) as group_seats
      from per_class p group by p.dim, p.key),
  pu as (
    select u.dim, u.key, sum(u.n) as students from per_unit u group by u.dim, u.key)
  select pc.dim, pc.key, pc.classes, pu.students, pc.group_classes, pc.group_seats,
         case when pc.dim <> 'mode' and pc.group_classes > 0
              then round(pc.group_seats / pc.group_classes::numeric, 1) end, -- allow-number: một chữ số lẻ
         case when pc.dim <> 'mode' then app.bckd_pct(f.num, f.den) end,
         f.num, f.den
    from pc
    join pu on pu.dim = pc.dim and pu.key = pc.key
    join fill f on f.dim = pc.dim and f.key = pc.key;$n1$]);

-- (2) Thẻ «Lớp đang chạy»: từng lớp.
select pg_temp.patch_fn('app.bckd_t2_head(uuid[])'::regprocedure, array[
  $o1$    -- Mig 960 (Q-130): đếm theo nhóm lớp (Toán tách Đại + Hình là một lớp); lớp không có nhóm đếm như cũ.
    'classes', (select count(distinct coalesce(c.group_id, c.id))$o1$,
  $n1$    -- Mig 1046 (anh chốt 14:03 23/12): đếm từng lớp (Đại, Hình là hai lớp), gỡ cách đếm theo nhóm của mig 960.
    'classes', (select count(distinct c.id)$n1$]);

-- (3) M17 lớp cần chú ý: từng lớp.
select pg_temp.patch_fn('app.bckd_t1_m17(uuid[])'::regprocedure, array[
  $o1$       cls as (select distinct c.id, c.branch_id, coalesce(c.group_id, c.id) as unit_id,$o1$,
  $n1$       -- Mig 1046 (anh chốt 14:03 23/12): đơn vị lớp là từng lớp (Đại, Hình là hai lớp), gỡ đơn vị nhóm của mig 960.
       cls as (select distinct c.id, c.branch_id, c.id as unit_id,$n1$,
  $o2$       -- Mig 960 (Q-130): một nhóm lớp (Đại + Hình) là MỘT lớp cần chú ý nếu lớp nào trong nhóm có vấn đề; lớp không có nhóm như cũ.
$o2$,
  $n2$       -- Mig 1046: mỗi lớp xét riêng (đơn vị lớp = chính lớp).
$n2$]);

-- (4) M16 lấp đầy: số lớp và ô mức theo từng lớp.
select pg_temp.patch_fn('app.bckd_e_m16(text, date, uuid[])'::regprocedure, array[
  $o1$    select f.branch_id, coalesce(c.group_id, f.class_id) as unit_id, bool_or(f.max_students > 0) as has_max,$o1$,
  $n1$    -- Mig 1046 (anh chốt 14:03 23/12): đơn vị là từng lớp (Đại, Hình là hai lớp), gỡ cách đếm theo nhóm của mig 960.
    select f.branch_id, f.class_id as unit_id, bool_or(f.max_students > 0) as has_max,$n1$]);

-- (5) Bảng lớp: total đếm từng lớp.
select pg_temp.patch_fn('app.report_class_table(uuid, integer, integer, text)'::regprocedure, array[
  $o1$             coalesce(c.group_id, c.id) as unit_id$o1$,
  $n1$             c.id as unit_id -- Mig 1046: đếm từng lớp (anh chốt 14:03 23/12)$n1$,
  $o2$      -- Mig 960 (Q-130, Tester 16:23): total đếm lớp theo nhóm (Đại + Hình là một lớp); bảng vẫn mỗi lớp một dòng (8A1-Đ, 8A1-H),
      -- row_total là số dòng để giao diện phân trang.$o2$,
  $n2$      -- Mig 1046: total đếm từng lớp (8A1-Đ, 8A1-H là hai lớp), bằng row_total.$n2$,
  -- Chữ lỗi hiện thẳng trên giao diện: «lớp nhóm» đổi thành «lớp chung» (anh chốt 14:03 23/12).
  $o3$chọn Lớp nhóm hoặc Kèm riêng.$o3$,
  $n3$chọn Lớp chung hoặc Kèm riêng.$n3$]);

drop function pg_temp.patch_fn(regprocedure, text[]);
