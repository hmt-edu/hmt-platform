-- Mig 1115 (Chat 18:33 25/12, mức CAO: quyền đọc). Tester 17:58: list_students trả mã cũ đầy đủ («SĐT|họ tên|ngày sinh») cho Sale;
-- trước đây chỉ giao diện che, trái luật 5.6 (máy chủ phải che).
-- Luật:
--   C1 Mã cũ (legacy_ref) trả ra từ hàm đọc: người có ADMIN · Xem thấy đủ (đối chiếu Sheet, mig 1110); người khác chỉ thấy phần mã an toàn
--      theo app.legacy_ref_safe (mig 1011, 1030; cùng quy tắc src/lib/maCu.ts maCuHienThi). Một hàm che dùng chung:
--      app.legacy_ref_for_viewer.
--   C2 Áp cho: list_students, get_student_record (học sinh); list_classes, get_class_record (lớp); enrollment_record (ghi danh, Quản trị
--      nay thấy đủ); get_lead, get_opportunity, get_order, get_quotation, get_student_test (trả cả dòng nên có legacy_ref).
--   C3 Phiếu kiểm tra: giáo viên, trợ giảng (STUDENT_TEST · Xem Được phân công) đọc thẳng được bảng app.student_test. Thu quyền đọc hai cột
--      legacy_ref, search_text (search_text gồm mã cũ và SĐT phụ huynh), như mig 1012 đã làm cho student, class, enrollment.
--      Thêm cột mới vào app.student_test thì phải cấp quyền đọc theo cột.
--   C5 Hồ sơ ghi danh trả thêm is_imported (ghi danh nạp từ dữ liệu cũ): giao diện dựa vào cờ này thay vì mã cũ khác rỗng (nút Sửa tiền
--      đầu kỳ của Kế toán, mig 1099; Code D 18:36). Mã đã che có thể trống nên không dùng làm điều kiện được.
--   C4 (Chat 19:25) Lưu lớp, tạo lớp: người không có ADMIN · Xem không ghi được mã cũ. save_class_info bỏ qua legacy_ref (giữ mã đang có),
--      create_class để trống. legacy_ref là khoá nạp lại; ô Mã cũ của người đó đọc bản đã che nên gửi lại sẽ ghi đè mã thật.
-- Đã soát, không đổi:
--   * Tìm theo mã cũ: giáo viên, trợ giảng đã bị chặn ở list_students, student_group_counts, list_classes, class_group_counts,
--     search_match_student_ids, student_test_filtered (mig 1002, 1011). Các hàm khác tìm theo search_text (buổi, điểm danh, ghi danh,
--     vắng hôm nay) chỉ nhận phạm vi Toàn hệ thống hoặc Cơ sở (session_read_scope, enrollment_read_scope), giáo viên không gọi được.
--   * Hàm nạp, hàm đối của Quản trị, khoá chống trùng (import_*, legacy_revenue_*, legacy_rows_without_ref), bảng chỉ Quản trị đọc.
--   * Cổng giáo viên, học tập, phụ huynh: không hàm nào trả mã cũ.
-- Vá trên thân đang chạy (pg_get_functiondef), mỗi chỗ thay khớp đúng 1 lần. SQL động có chủ đích: execute thân hàm đã thay.
select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1115: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- C1. Ai gọi: hàm đọc (người gọi là người xem). Đầu vào: mã cũ như trong DB. Kết quả: mã đủ (ADMIN · Xem) hoặc phần mã an toàn.
create or replace function app.legacy_ref_for_viewer(p_ref text)
returns text
language sql
stable
security definer /* gọi app.legacy_ref_safe (không cấp cho người dùng); quyền đọc theo người gọi (auth.uid) */
set search_path = ''
as $$
  select case when coalesce(app.has_permission('ADMIN', 'XEM'), false) then nullif(btrim(coalesce(p_ref, '')), '')
              else app.legacy_ref_safe(p_ref) end
$$;
revoke execute on function app.legacy_ref_for_viewer(text) from public, anon;
grant execute on function app.legacy_ref_for_viewer(text) to authenticated;

-- C2. Học sinh, lớp: thay luật «chỉ che với Được phân công» (mig 1011) bằng C1.
select pg_temp.patch_fn('app.list_students(jsonb,text,integer,integer)'::regprocedure,
  $o$'legacy_ref', case when v_scope = 'DUOC_PHAN_CONG' then app.legacy_ref_safe(s.legacy_ref) else s.legacy_ref end,$o$,
  $n$'legacy_ref', app.legacy_ref_for_viewer(s.legacy_ref) /* 1115 C1 */,$n$);
select pg_temp.patch_fn('app.get_student_record(uuid)'::regprocedure,
  $o$'legacy_ref', case when v_scope = 'DUOC_PHAN_CONG' then app.legacy_ref_safe(s.legacy_ref) else s.legacy_ref end,$o$,
  $n$'legacy_ref', app.legacy_ref_for_viewer(s.legacy_ref) /* 1115 C1 */,$n$);
select pg_temp.patch_fn('app.get_class_record(uuid)'::regprocedure,
  $o$'legacy_ref', case when v_scope = 'DUOC_PHAN_CONG' then app.legacy_ref_safe(c.legacy_ref) else c.legacy_ref end,$o$,
  $n$'legacy_ref', app.legacy_ref_for_viewer(c.legacy_ref) /* 1115 C1 */,$n$);
select pg_temp.patch_fn('app.list_classes(jsonb,text,integer,integer)'::regprocedure,
  $o$'legacy_ref', case when v_scope = 'DUOC_PHAN_CONG' then app.legacy_ref_safe(p.legacy_ref) else p.legacy_ref end,$o$,
  $n$'legacy_ref', app.legacy_ref_for_viewer(p.legacy_ref) /* 1115 C1 */,$n$);
-- Ghi danh: đã che với mọi vai (mig 1030); nay Quản trị thấy đủ.
select pg_temp.patch_fn('app.enrollment_record(uuid)'::regprocedure,
  $o$'legacy_ref', app.legacy_ref_safe(e.legacy_ref) /* Mig 1030: chỉ phần mã của mã cũ */,$o$,
  $n$'legacy_ref', app.legacy_ref_for_viewer(e.legacy_ref) /* 1115 C1 (thay 1030) */,
        'is_imported', e.legacy_ref is not null /* 1115 C5: ghi danh nạp từ dữ liệu cũ, không lộ mã */,$n$);

-- C2. Hàm trả cả dòng: ghi đè khoá legacy_ref bằng giá trị đã che.
select pg_temp.patch_fn('app.get_lead(uuid)'::regprocedure,
  $o$(to_jsonb(v) - 'search_text')$o$,
  $n$((to_jsonb(v) - 'search_text') || jsonb_build_object('legacy_ref', app.legacy_ref_for_viewer(v.legacy_ref)) /* 1115 C1 */)$n$);
select pg_temp.patch_fn('app.get_opportunity(uuid)'::regprocedure,
  $o$(to_jsonb(v) - 'search_text')$o$,
  $n$((to_jsonb(v) - 'search_text') || jsonb_build_object('legacy_ref', app.legacy_ref_for_viewer(v.legacy_ref)) /* 1115 C1 */)$n$);
select pg_temp.patch_fn('app.get_order(uuid)'::regprocedure,
  $o$(to_jsonb(o) - 'search_text')$o$,
  $n$((to_jsonb(o) - 'search_text') || jsonb_build_object('legacy_ref', app.legacy_ref_for_viewer(o.legacy_ref)) /* 1115 C1 */)$n$);
select pg_temp.patch_fn('app.get_quotation(uuid)'::regprocedure,
  $o$(to_jsonb(q) - 'search_text')$o$,
  $n$((to_jsonb(q) - 'search_text') || jsonb_build_object('legacy_ref', app.legacy_ref_for_viewer(q.legacy_ref)) /* 1115 C1 */)$n$);
select pg_temp.patch_fn('app.get_student_test(uuid)'::regprocedure,
  $o$(to_jsonb(v) - 'search_text')$o$,
  $n$((to_jsonb(v) - 'search_text') || jsonb_build_object('legacy_ref', app.legacy_ref_for_viewer(v.legacy_ref)) /* 1115 C1 */)$n$);

-- C4. Chỉ Quản trị ghi mã cũ của lớp.
select pg_temp.patch_fn('app.save_class_info(uuid,jsonb)'::regprocedure,
  $o$    legacy_ref = case when p_data ? 'legacy_ref' then nullif(p_data ->> 'legacy_ref', '') else legacy_ref end,$o$,
  $n$    legacy_ref = case when p_data ? 'legacy_ref' and coalesce(app.has_permission('ADMIN', 'XEM'), false) /* 1115 C4 */
                      then nullif(p_data ->> 'legacy_ref', '') else legacy_ref end,$n$);
select pg_temp.patch_fn('app.create_class(jsonb)'::regprocedure,
  $o$nullif(p_data ->> 'legacy_ref', ''), v_mode,$o$,
  $n$case when coalesce(app.has_permission('ADMIN', 'XEM'), false) then nullif(p_data ->> 'legacy_ref', '') end /* 1115 C4 */, v_mode,$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);

-- C3. Phiếu kiểm tra: thu quyền đọc legacy_ref, search_text của người dùng (đọc qua hàm, đã che).
revoke select on app.student_test from authenticated;
grant select (id, code, opportunity_id, student_id, branch_id, test_branch_id, created_branch_id, subject_catalog, subject_code, grade_catalog,
              grade_code, mode_catalog, mode_code, level_catalog, level_code, exam_name, scheduled_at, room_id, grader_id, owner_id,
              status_catalog, status_code, status_reason, cancel_reason_catalog, cancel_reason_code, cancel_note, cancelled_at, cancelled_by,
              completed_at, completed_by, score, result_note, suggested_level_catalog, suggested_level_code, suggested_framework_catalog,
              suggested_framework_code, result_entered_by, result_entered_at, result_on_behalf, created_at, created_by, updated_at, updated_by,
              prospect_student_id, is_demo)
  on app.student_test to authenticated;

select set_config('hmt.migration', '', false);
