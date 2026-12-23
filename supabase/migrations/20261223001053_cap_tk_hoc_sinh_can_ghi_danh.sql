-- Migration 1053 (Chat cấp 15:37 23/12, KH 12 Soi UX): chỉ cấp tài khoản app cho học sinh có ghi danh đang hiệu lực.
-- Chốt: giữ nút «Cấp tài khoản» ở hai chỗ trên hồ sơ (khung KH05_tk_chua_co), chỉ bật khi em có ghi danh. Chat 15:37 chọn (b):
--   ghi danh đang hiệu lực = Chờ xếp lớp, Đã xếp lớp, Đang học (cùng tập app.student_status coi là «Đang học»). Em Tiềm năng, Bảo lưu,
--   Dừng học không cấp mới. Tài khoản đã cấp trước đây giữ nguyên (không khoá, không đổi); chỉ chặn cấp mới.
-- Cách sửa: vá thân đang chạy của app.admin_check_student_account (mig 883), hàm Edge Function admin-users gọi trước khi tạo tài khoản,
--   nên màn QT-13 và hồ sơ học sinh cùng bị chặn ở máy chủ. Chỗ thay phải khớp đúng một lần. Quyền giữ nguyên (create or replace).
-- Lỗi: HMT_CHUA_CO_GHI_DANH, câu tiếng Việt để giao diện hiện thẳng. Chỉ mục: không thêm (enrollment có chỉ mục student_id).
-- SQL động: execute thân hàm đã vá (cách của mig 1012), không ghép dữ liệu người dùng.
do $do$
declare
  v_def text := pg_get_functiondef('app.admin_check_student_account(text)'::regprocedure);
  v_old text := $o$  if exists (select from app.user_account where student_code = p_student_code) then$o$;
  v_new text := $n$  -- Mig 1053 (KH 12): chỉ cấp cho em có ghi danh đang hiệu lực (Chờ xếp lớp, Đã xếp lớp, Đang học); em chưa học không cấp mới.
  if not exists (select from app.enrollment e join app.student s on s.id = e.student_id
                  where s.code = p_student_code and e.status_code in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC')) then
    perform app.raise_error('HMT_CHUA_CO_GHI_DANH',
      format('Học sinh %s chưa có ghi danh đang hiệu lực nên chưa cấp tài khoản app. Cấp sau khi em ghi danh.', p_student_code));
  end if;
  if exists (select from app.user_account where student_code = p_student_code) then$n$;
  v_n int := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1053: admin_check_student_account chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_n;
  end if;
  execute replace(v_def, v_old, v_new);
end
$do$;
comment on function app.admin_check_student_account(text) is
  'QT-13: học sinh có thật, có ghi danh đang hiệu lực (mig 1053), chưa có tài khoản, phụ huynh liên hệ chính có số điện thoại hợp lệ; trả tên, cơ sở, số điện thoại. Chỉ Admin.';
