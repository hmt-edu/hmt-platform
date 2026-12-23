-- Migration 1031 (Chat 12:09 23/12, cấp số 1031; rủi ro CAO: đổi quyền gọi hàm). Tiếp dò của mig 1030 (Code B) và Code A 11:56.
-- Lỗi: chín hàm phụ security definer trả cả dòng bảng (có legacy_ref, có thể chứa SĐT phụ huynh) mà không tự kiểm phạm vi đầy đủ.
-- Supabase mặc định cấp execute cho authenticated (mig 12 chỉ thu của public, anon), nên người đăng nhập có thể gọi thẳng qua rpc với id
-- bất kỳ (vài hàm đã được thu ở mig 121, 748, 773, 863, 893 hoặc 55, 60; thu lại không hại):
--   appointment_for_update → app.appointment; assert_quotation_helper_access → app.opportunity;
--   assert_review_writable, assert_session_access, assert_session_export_access, previous_session → app.class_session;
--   opp_latest_test, test_for_update → app.student_test; student_test_filtered → setof app.student_test.
-- Sửa: thu execute của public, anon, authenticated trên MỌI bản (mọi chữ ký) của chín hàm. Giữ đường gọi nội bộ:
--   * Mọi hàm gọi chín hàm này đều là security definer (chạy bằng quyền chủ), trừ app.session_previous (invoker), hàm này đã thu quyền
--     người dùng ở mig 825 và chỉ được gọi trong app.session_overview (definer).
--   * Đã dò: giao diện (src), Edge Function (supabase/functions), e2e không gọi thẳng hàm nào trong chín hàm.
-- SQL động có chủ đích: lặp theo pg_proc để thu cả bản chữ ký cũ còn sót (không phải liệt kê tay từng chữ ký).
-- Không đổi thân hàm, không bảng, không chỉ mục.
select set_config('hmt.migration', 'on', false);

do $$
declare
  r record;
begin
  for r in
    select p.oid::regprocedure as fn
      from pg_proc p
     where p.pronamespace = 'app'::regnamespace
       and p.proname = any (array['appointment_for_update', 'assert_quotation_helper_access', 'assert_review_writable',
                                  'assert_session_access', 'assert_session_export_access', 'opp_latest_test', 'previous_session',
                                  'student_test_filtered', 'test_for_update'])
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.fn);
  end loop;
end $$;

select set_config('hmt.migration', '', false);
