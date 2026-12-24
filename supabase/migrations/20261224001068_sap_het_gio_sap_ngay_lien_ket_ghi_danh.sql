-- Migration 1068 (code-b, 24/12/2026; Chat 08:45 cấp số; Soi UX Đào tạo dòng 72, 73, GD-07 Sắp hết giờ).
-- Sửa app.list_expiring_enrollments (danh sách Sắp hết giờ), hai việc:
--   (72) Sắp thêm theo «Hết giờ dự kiến» (end_asc, end_desc) và «Hạn gói (dự báo)» (validity_asc, validity_desc).
--        Hết giờ dự kiến sắp theo ĐÚNG ngày đang hiện (app.class_member_projected_end, lịch buổi thật như GD-02).
--        Ngày này đắt, nên chỉ tính cho mọi dòng khi người dùng chọn sắp theo cột này; sắp khác vẫn chỉ tính cho dòng của trang (như 980).
--        Dòng chưa có ngày (chưa có lịch) xếp cuối ở cả hai chiều.
--   (73) Mỗi dòng trả thêm «enrollments»: [{id, code}] để cột Ghi danh là liên kết (trang ghi danh mở theo id).
--        Tra theo mã (app.enrollment.code là unique, có chỉ mục), chỉ cho dòng của trang; «enrollment_codes» giữ nguyên.
-- Thứ tự trong trang lấy từ row_number() của CTE page, để thứ tự jsonb_agg khớp thứ tự phân trang với mọi kiểu sắp.
-- Quyền, cờ tính năng, bộ lọc, Group By (expiring_group_counts) không đổi.
-- VÁ TRÊN THÂN ĐANG CHẠY (pg_get_functiondef, bản 980 + vá 1059): mỗi chỗ thay khớp đúng 1 lần, không khớp thì dừng; SQL động vì lý do này.
-- Chỉ mục: không thêm (enrollment_code_key có sẵn; sắp chạy trên tập đã giới hạn theo phạm vi của expiring_enrollment_rows).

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
      raise exception 'Mig 1068: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

select pg_temp.patch_fn('app.list_expiring_enrollments(jsonb,integer,integer)'::regprocedure, array[
  -- (1) Trang: đánh số theo kiểu sắp đã chọn, rồi cắt trang theo số đó.
  $o1$    select * from f
     order by case when v_sort = 'hours_desc' then hours_left end desc, hours_left, student_id
     limit v_limit offset v_offset$o1$,
  $n1$    -- Mig 1068 (Soi UX dòng 72): thêm sắp Hết giờ dự kiến (ngày đang hiện; chỉ tính khi chọn cột này) và Hạn gói; ngày trống xếp cuối.
    select f.*, row_number() over (order by
             case when v_sort = 'hours_desc' then f.hours_left end desc,
             case when v_sort = 'end_asc' then app.class_member_projected_end(f.student_id, f.class_id) end asc nulls last,
             case when v_sort = 'end_desc' then app.class_member_projected_end(f.student_id, f.class_id) end desc nulls last,
             case when v_sort = 'validity_asc' then f.validity_date end asc nulls last,
             case when v_sort = 'validity_desc' then f.validity_date end desc nulls last,
             f.hours_left, f.student_id) as rn
      from f
     order by rn
     limit v_limit offset v_offset$n1$,
  -- (2) Dòng: thêm id và mã của từng ghi danh (liên kết ở cột Ghi danh).
  $o2$'enrollment_codes', to_jsonb(p.enrollment_codes), 'hours_left', p.hours_left,$o2$,
  $n2$'enrollment_codes', to_jsonb(p.enrollment_codes), 'hours_left', p.hours_left,
           -- Mig 1068 (Soi UX dòng 73): id để cột Ghi danh mở được trang ghi danh.
           'enrollments', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'code', e.code) order by e.code), '[]'::jsonb)
                             from app.enrollment e where e.code = any (p.enrollment_codes)),$n2$,
  -- (3) Thứ tự trong kết quả: đúng thứ tự trang.
  $o3$           order by case when v_sort = 'hours_desc' then p.hours_left end desc, p.hours_left, p.student_id), '[]'::jsonb)$o3$,
  $n3$           order by p.rn), '[]'::jsonb)$n3$]);

drop function pg_temp.patch_fn(regprocedure, text[]);

select set_config('hmt.migration', '', false);
