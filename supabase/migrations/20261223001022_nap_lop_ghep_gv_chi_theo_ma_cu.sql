-- Migration 1022 (Chat 09:16 23/12, cấp số 1022; rủi ro CAO: nạp dữ liệu Lớp, gắn giáo viên vào lớp).
-- Lỗi (Code B soát nạp giáo viên vòng 5, rủi ro 3): app.import_one_class (bản 966) ghép giáo viên theo legacy_staff_code (mã nhân viên cũ lưu khi
-- nạp Người dùng); không thấy thì ĐOÁN theo staff_code in ('GV' || ma_gv, upper(ma_gv)). Mã GV mới cấp tuần tự (GV0001…) có thể trùng số với ma_gv
-- cũ của người khác, nên lớp gắn nhầm giáo viên mà không báo. Hai tài khoản cùng legacy_staff_code thì lấy người tạo trước, cũng không báo.
-- Sửa (Chat chốt): chỉ ghép theo legacy_staff_code.
--   * Đúng một tài khoản mang mã: gắn.
--   * Không ai mang mã: để trống, cảnh báo như cũ («Chưa ghép được giáo viên»).
--   * Từ hai tài khoản trở lên: không gắn, cảnh báo riêng.
-- Cách sửa: thay trên THÂN HÀM ĐANG CHẠY (pg_get_functiondef), đoạn thay phải khớp đúng một lần, không thì dừng (bài học #1733).
-- SQL động có chủ đích, lý do như trên. Quyền giữ nguyên. Chỉ mục: không thêm (ghép theo legacy_staff_code như cũ).
select set_config('hmt.migration', 'on', false);

do $$
declare
  v_fn regprocedure := 'app.import_one_class(jsonb)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old constant text := $o$  if v_gv is not null then
    select id into v_teacher from app.user_account where legacy_staff_code = v_gv and student_code is null and parent_code is null order by created_at limit 1;
    if v_teacher is null then
      select id into v_teacher from app.user_account where staff_code in ('GV' || v_gv, upper(v_gv)) order by created_at limit 1;
    end if;
  end if;$o$;
  v_new constant text := $n$  if v_gv is not null then
    -- Mig 1022: chỉ ghép theo mã nhân viên cũ (legacy_staff_code), không đoán theo staff_code mới (có thể trùng số với mã cũ của người khác).
    -- Luật: đúng một tài khoản mang mã thì gắn; từ hai tài khoản trở lên thì không gắn và cảnh báo.
    if (select count(*) from app.user_account where legacy_staff_code = v_gv and student_code is null and parent_code is null) > 1 then -- allow-number: hơn một tài khoản cùng mã
      v_warnings := v_warnings || to_jsonb('Có nhiều tài khoản cùng mã giáo viên cũ (ma_gv): chưa gắn giáo viên, Admin chọn tay.'::text);
    else
      select id into v_teacher from app.user_account where legacy_staff_code = v_gv and student_code is null and parent_code is null;
    end if;
  end if;$n$;
  v_n integer := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1022: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(v_def, v_old, v_new);
end $$;

select set_config('hmt.migration', '', false);
