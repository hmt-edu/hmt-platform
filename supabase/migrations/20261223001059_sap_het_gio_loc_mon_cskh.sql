-- Migration 1059 (code-d, 23/12/2026; Chat 16:56 cấp số; Soi UX Đào tạo dòng 67, GD-07 Sắp hết giờ): lọc nâng cao Môn, CSKH phụ trách.
-- Lọc Cơ sở, Lớp đã có (mig 940, khoá branch_id, class_id). Thêm hai khoá:
--   subject_code: môn của lớp (danh mục SUBJECT); cskh_id: CSKH phụ trách lớp (app.class.cskh_id).
-- Áp cho cả danh sách (app.list_expiring_enrollments) và Group By (app.expiring_group_counts) để số đếm khớp danh sách.
-- VÁ TRÊN THÂN ĐANG CHẠY (pg_get_functiondef): mỗi chỗ thay khớp đúng 1 lần, không khớp thì dừng migration; SQL động vì lý do này.
-- Phạm vi quyền, cờ tính năng, sắp xếp không đổi.
-- Chỉ mục: không thêm. Lọc chạy trên tập đã giới hạn theo phạm vi (expiring_enrollment_rows); class_subject_grade_idx có sẵn.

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
      raise exception 'Mig 1059: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

-- Hai hàm có cùng hai chỗ: khai báo v_branch và điều kiện lọc cơ sở.
select pg_temp.patch_fn(x.fn, array[
  $o1$  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;$o1$,
  $n1$  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  -- Mig 1059 (Soi UX dòng 67): lọc nâng cao Môn, CSKH phụ trách của lớp.
  v_subject text := nullif(p_filters ->> 'subject_code', '');
  v_cskh uuid := nullif(p_filters ->> 'cskh_id', '')::uuid;$n1$,
  $o2$       and (v_branch is null or c.branch_id = v_branch)$o2$,
  $n2$       and (v_branch is null or c.branch_id = v_branch)
       and (v_subject is null or c.subject_code = v_subject) -- Mig 1059
       and (v_cskh is null or c.cskh_id = v_cskh) -- Mig 1059$n2$])
  from (values ('app.list_expiring_enrollments(jsonb,integer,integer)'::regprocedure),
               ('app.expiring_group_counts(jsonb,text[])'::regprocedure)) as x (fn);

drop function pg_temp.patch_fn(regprocedure, text[]);

select set_config('hmt.migration', '', false);
