-- Migration 1036 (Chat 12:22 23/12, cấp số 1036; rủi ro CAO: nạp dữ liệu Lớp, gắn người phụ trách). Tiếp mig 1022 (ghép giáo viên chỉ theo mã cũ).
-- Việc: tab Lớp nhận cột ma_cskh (CSKH phụ trách lớp), gắn app.class.cskh_id.
--   * Ghép theo mã nhân viên cũ (user_account.legacy_staff_code) HOẶC tên đăng nhập (username, không phân biệt hoa thường), chỉ tài khoản
--     nhân viên (không phải học sinh, phụ huynh).
--   * Luật (Chat): đúng MỘT tài khoản khớp thì gắn. Không ai khớp: để trống, cảnh báo. Từ hai tài khoản trở lên: không gắn, cảnh báo.
--     Không đoán, không lấy «người tạo trước» như app.import_find_staff.
--   * Cột trống: không gắn, không cảnh báo (như cũ).
-- Cách sửa: hàm phụ mới app.import_staff_matches, và vá app.import_one_class trên THÂN ĐANG CHẠY (bản 966 đã vá ở 1022) bằng
-- pg_get_functiondef. Mỗi chỗ thay phải khớp đúng một lần, không thì dừng. SQL động có chủ đích.
-- Chỉ mục: legacy_staff_code có user_account_legacy_staff_code_idx. username có chỉ mục unique theo lower(username) từ trước. Không thêm.
-- Quyền: hàm phụ không cấp cho người dùng (chỉ hàm nạp definer gọi).
select set_config('hmt.migration', 'on', false);

-- Các tài khoản nhân viên khớp một mã (mã nhân viên cũ hoặc tên đăng nhập); trả mảng id (không trùng), rỗng nếu không ai khớp.
-- Ai gọi: hàm nạp (definer). Đầu vào: chữ trong ô của file.
create or replace function app.import_staff_matches(p_text text)
returns uuid[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(distinct u.id), '{}'::uuid[])
    from app.user_account u
   where (u.legacy_staff_code = btrim(p_text) or lower(u.username) = lower(btrim(p_text)))
     and u.student_code is null and u.parent_code is null;
$$;
revoke execute on function app.import_staff_matches(text) from public, anon, authenticated;

do $$
declare
  v_fn regprocedure := 'app.import_one_class(jsonb)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old1 constant text := $o$  v_teacher uuid;$o$;
  v_new1 constant text := $n$  v_teacher uuid;
  -- Mig 1036: CSKH phụ trách lớp (cột ma_cskh).
  v_cskh_ref text := app.import_txt(p_row, 'ma_cskh');
  v_cskh_ids uuid[];$n$;
  v_old2 constant text := $o$  update app.class set legacy_sessions_done = v_done where id = (v_created ->> 'id')::uuid;$o$;
  v_new2 constant text := $n$  update app.class set legacy_sessions_done = v_done where id = (v_created ->> 'id')::uuid;
  -- Mig 1036: CSKH phụ trách. Luật: đúng một tài khoản khớp (mã nhân viên cũ hoặc tên đăng nhập) thì gắn; không ai khớp hoặc nhiều
  -- người khớp thì không gắn và cảnh báo (không đoán).
  if v_cskh_ref is not null then
    v_cskh_ids := app.import_staff_matches(v_cskh_ref);
    if cardinality(v_cskh_ids) = 1 then
      update app.class set cskh_id = v_cskh_ids[1] where id = (v_created ->> 'id')::uuid;
    elsif cardinality(v_cskh_ids) = 0 then
      v_warnings := v_warnings || to_jsonb('Chưa ghép được CSKH phụ trách (ma_cskh): để trống, Admin chọn tay.'::text);
    else
      v_warnings := v_warnings || to_jsonb('Có nhiều tài khoản cùng mã CSKH (ma_cskh): chưa gắn CSKH, Admin chọn tay.'::text);
    end if;
  end if;$n$;
  v_n integer;
begin
  v_n := (length(v_def) - length(replace(v_def, v_old1, ''))) / length(v_old1);
  if v_n <> 1 then
    raise exception 'Mig 1036: % chỗ thay 1 khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  v_n := (length(v_def) - length(replace(v_def, v_old2, ''))) / length(v_old2);
  if v_n <> 1 then
    raise exception 'Mig 1036: % chỗ thay 2 khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(replace(v_def, v_old1, v_new1), v_old2, v_new2);
end $$;

select set_config('hmt.migration', '', false);
