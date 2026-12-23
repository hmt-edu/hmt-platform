-- Migration 1027 (Code D, 23/12/2026; Chat 10:22, Code B kiểm staging 10:04, Soi UX Đào tạo dòng 68): GD-07 Sắp hết giờ nhóm theo
-- Cơ sở, Lớp (trước chỉ Tình trạng). Lọc Cơ sở, Lớp đã có từ mig 940 (khoá branch_id, class_id), chỉ thêm ở giao diện.
-- (1) app.expiring_group_counts: nhận thêm trường nhóm 'branch' (cơ sở của lớp) và 'class' (lớp). Vá trên THÂN ĐANG CHẠY
--     (pg_get_functiondef), mỗi chỗ thay khớp đúng một lần, không thì dừng; SQL động vì lý do này. Phạm vi quyền, cờ không đổi.
-- (2) app.expiring_group_label (chép bản 614, bản duy nhất): tên cơ sở, mã lớp cho hai trường mới.
-- Chỉ mục: không thêm (nhóm trên tập đã lọc theo phạm vi; class.branch_id, khoá chính class, branch có sẵn).

select set_config('hmt.migration', 'on', false);

-- (2)
create or replace function app.expiring_group_label(p_field text, p_key text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when coalesce(p_key, '') = '' then 'Chưa có'
    when p_field = 'status' then case p_key when 'HET_GIO' then 'Hết giờ' when 'SAP_HET_GIO' then 'Sắp hết giờ' when 'SAP_HET_HAN_GOI' then 'Sắp hết hạn gói' when 'QUA_HAN_CON_GIO' then 'Quá hạn gói, còn giờ' else p_key end
    -- Mig 1027: nhóm Cơ sở, Lớp.
    when p_field = 'branch' then coalesce((select b.name from app.branch b where b.id::text = p_key), p_key)
    when p_field = 'class' then coalesce((select c.code from app.class c where c.id::text = p_key), p_key)
    else p_key end;
$$;
revoke execute on function app.expiring_group_label(text, text) from public, anon, authenticated;

-- (1)
drop function if exists pg_temp.patch_fn(regprocedure, text[]);
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1027: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

select pg_temp.patch_fn('app.expiring_group_counts(jsonb,text[])'::regprocedure, array[
  $o1$where x not in ('status'))$o1$,
  $n1$where x not in ('status', 'branch', 'class')) -- Mig 1027: thêm Cơ sở, Lớp$n1$,
  $o2$'Chọn một hoặc hai trường nhóm khác nhau (tình trạng).'$o2$,
  $n2$'Chọn một hoặc hai trường nhóm khác nhau (tình trạng, cơ sở, lớp).'$n2$,
  $o3$    select t.status_code
      from app.expiring_enrollment_rows(v_class, v_scope) t$o3$,
  $n3$    select t.status_code, c.branch_id::text as branch_key, t.class_id::text as class_key -- Mig 1027
      from app.expiring_enrollment_rows(v_class, v_scope) t$n3$,
  $o4$    select case v_f1 when 'status' then g.status_code end as k1,
           case v_f2 when 'status' then g.status_code end as k2$o4$,
  $n4$    select case v_f1 when 'status' then g.status_code when 'branch' then g.branch_key when 'class' then g.class_key end as k1,
           case v_f2 when 'status' then g.status_code when 'branch' then g.branch_key when 'class' then g.class_key end as k2$n4$]);

drop function pg_temp.patch_fn(regprocedure, text[]);

select set_config('hmt.migration', '', false);
