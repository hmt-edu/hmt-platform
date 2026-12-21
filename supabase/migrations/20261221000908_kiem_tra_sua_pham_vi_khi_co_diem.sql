-- 10.11 (THẤP, Chat chốt 21/12/2026): buổi Kiểm tra đã có điểm vẫn cho sửa Phạm vi kiến thức; chỉ khoá Điểm tối đa (và cách nhập cũ).
-- Chỉ đổi luật F4 trong app.set_exam_config (bản mig 305); chữ ký, quyền, các luật khác giữ nguyên. Không đổi cấu trúc bảng, không cần chỉ mục mới.

create or replace function app.set_exam_config(p_session_id uuid, p_scope text, p_max_score numeric, p_mode text,
                                               p_max_memory numeric default 0, p_max_understand numeric default 0, p_max_apply numeric default 0)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_max numeric;
  v_old app.session_exam;
  v_scope text := nullif(btrim(p_scope), '');
  v_m numeric;
  v_u numeric;
  v_a numeric;
begin
  s := app.assert_session_access(p_session_id, 'SESSION', 'SUA', true);
  if not app.session_is_exam(s) then
    perform app.raise_error('HMT_SAI_LOAI_BUOI', 'Buổi này không phải buổi kiểm tra.');
  end if;
  if s.status_code not in ('NHAP', 'DA_CHOT') then
    perform app.raise_error('HMT_BUOI_KHONG_SUA_DUOC', 'Chỉ đặt cấu hình kiểm tra cho buổi chưa Done và chưa huỷ.');
  end if;
  if p_mode not in ('TONG', 'NHOM') then
    perform app.raise_error('HMT_CACH_NHAP_DIEM_SAI', 'Cách nhập điểm là Điểm tổng hoặc Theo 3 nhóm.');
  end if;
  v_max := coalesce(p_max_score, app.get_setting_int('exam_default_max_score', s.branch_id));
  if v_max <= 0 then
    perform app.raise_error('HMT_DIEM_TOI_DA_SAI', 'Điểm tối đa phải lớn hơn 0.');
  end if;
  -- Luật R-V2-20: theo 3 nhóm thì tổng tối đa 3 nhóm bằng điểm tối đa của buổi.
  if p_mode = 'NHOM' and coalesce(p_max_memory, 0) + coalesce(p_max_understand, 0) + coalesce(p_max_apply, 0) <> v_max then
    perform app.raise_error('HMT_DIEM_NHOM_KHONG_KHOP', 'Tổng điểm tối đa của ba nhóm phải bằng điểm tối đa của buổi.');
  end if;
  v_m := case when p_mode = 'NHOM' then coalesce(p_max_memory, 0) else 0 end;
  v_u := case when p_mode = 'NHOM' then coalesce(p_max_understand, 0) else 0 end;
  v_a := case when p_mode = 'NHOM' then coalesce(p_max_apply, 0) else 0 end;
  -- F4 (sửa 10.11, Chat chốt 21/12): đã có điểm chấm thì CHỈ khoá điểm tối đa (và cách nhập, ba nhóm điểm của dữ liệu cũ);
  -- phạm vi kiến thức (chữ) vẫn sửa được. Buổi chưa có dòng cấu hình mà đã có điểm: cũng không đặt điểm tối đa mới.
  select * into v_old from app.session_exam where session_id = p_session_id;
  if exists (select 1 from app.exam_score where session_id = p_session_id and graded)
     and (v_old.session_id is null
          or v_old.max_score is distinct from v_max or v_old.entry_mode is distinct from p_mode
          or v_old.max_memory is distinct from v_m or v_old.max_understand is distinct from v_u or v_old.max_apply is distinct from v_a) then
    perform app.raise_error('HMT_KIEM_TRA_DA_CO_DIEM', 'Đã có điểm chấm, không đổi được điểm tối đa.');
  end if;
  insert into app.session_exam (session_id, branch_id, scope_text, max_score, entry_mode, max_memory, max_understand, max_apply)
  values (p_session_id, s.branch_id, v_scope, v_max, p_mode, v_m, v_u, v_a)
  on conflict (session_id) do update set scope_text = excluded.scope_text, max_score = excluded.max_score, entry_mode = excluded.entry_mode,
         max_memory = excluded.max_memory, max_understand = excluded.max_understand, max_apply = excluded.max_apply;
end;
$$;
