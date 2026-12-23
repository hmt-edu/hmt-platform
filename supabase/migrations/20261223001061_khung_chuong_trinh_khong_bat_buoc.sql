-- Migration 1061 (code-d, 23/12/2026; Chat 16:58, anh chốt Q-158): tạm thời khung chương trình KHÔNG bắt buộc.
-- Trình lớp chung đã theo tham số class_curriculum_required_enabled (mig 689, mặc định TẮT). Còn một chỗ chặn không theo tham số:
-- app.save_class_info (mig 758) không cho lớp chung xoá trống khung đã có. Nay chỗ đó cũng chỉ chặn khi tham số bật ở cơ sở của lớp.
-- VÁ TRÊN THÂN ĐANG CHẠY (pg_get_functiondef): mỗi chỗ thay phải khớp đúng 1 lần, không khớp thì dừng migration.
-- Không thêm bảng, chỉ mục; quyền không đổi (create or replace giữ grant).

select set_config('hmt.migration', 'on', false);

do $mig$
declare
  v_def text := pg_get_functiondef('app.save_class_info(uuid, jsonb)'::regprocedure);
  v_old text := $o$and nullif(btrim(c.curriculum_ref), '') is not null and c.class_type_code <> 'LR' then$o$;
  -- Luật Q-158 (mig 1061): chặn xoá trống khung chỉ khi cơ sở của lớp bật bắt buộc khung.
  v_new text := $n$and nullif(btrim(c.curriculum_ref), '') is not null and c.class_type_code <> 'LR'
     and app.get_setting_bool('class_curriculum_required_enabled', c.branch_id) then -- 1061 (Q-158): chỉ khi tham số bật$n$;
  v_cnt int := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_cnt <> 1 then
    raise exception 'Mig 1061: đoạn chặn xoá khung ở app.save_class_info khớp % lần (cần 1)', v_cnt;
  end if;
  execute replace(v_def, v_old, v_new);
end
$mig$;

select set_config('hmt.migration', '', false);
