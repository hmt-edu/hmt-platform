-- Migration 1012 (Code E, 23/12/2026, Chat chọn hướng (a) lúc 04:06; luật R-GV-13: giáo viên, trợ giảng không thấy SĐT phụ huynh; rủi ro CAO
-- vì đổi quyền đọc bảng và tìm chung của mọi vai trò).
-- Lỗi: mã cũ (legacy_ref) của học sinh, lớp riêng, ghi danh chứa SĐT phụ huynh; search_text gộp mã cũ. Giáo viên đọc thẳng app.student,
-- app.class, app.enrollment qua API (RLS cho em, lớp được phân công) vẫn lấy được hai cột này. Mig 1011 mới che ở các hàm danh sách, hồ sơ.
-- Sửa:
--   (1) app.search_match_student_ids, app.search_match_class_ids (security definer): id học sinh, lớp khớp chữ tìm, lọc phạm vi y như
--       chính sách đọc student_read, class_read. Phạm vi DUOC_PHAN_CONG khớp mã, tên, trường (lớp: mã lớp), không khớp mã cũ.
--   (2) app.search_records (tìm chung, chạy bằng quyền người gọi, RLS các bảng vẫn lo phạm vi): hai nhánh học sinh, lớp dùng (1)
--       thay cho đọc thẳng search_text. Sửa thẳng trên thân đang chạy, mỗi chỗ thay khớp đúng một lần.
--   (3) Thu quyền đọc cột legacy_ref, search_text của ba bảng khỏi authenticated; cấp lại quyền đọc các cột khác (cách của mig 763).
-- (4) app.enrollment_legacy_hold_from: thay chỗ giao diện lọc thẳng legacy_ref (useLegacyHoldFrom.ts, Tester 06:13).
-- Đã dò (thư Code E 04:2x gửi Code F; dò lại 06:2x cả lọc .eq/.not/.or/.order, nhúng, Edge Function): hàm không definer duy nhất đọc hai cột này mà người dùng gọi được là search_records.
-- legacy_fp_*, *_search_text chỉ chạy trong hàm definer hoặc trigger. authenticated không có quyền ghi thẳng bảng app nào, nên trigger
-- luôn chạy trong RPC definer. Không chính sách, view nào đọc hai cột. Giao diện chỉ đọc thẳng enrollment ở 3 chỗ, không lấy hai cột này.
-- LƯU Ý khi sửa sau: thêm cột mới vào app.student, app.class, app.enrollment thì cấp quyền đọc cột đó cho authenticated (nếu được đọc).
-- Chỉ mục: không thêm. (1) quét như search_records cũ (like trên search_text), một lần mỗi nhánh.

select set_config('hmt.migration', 'on', false);

-- (1) Học sinh khớp chữ tìm (chữ đã fold_text), trong phạm vi người gọi được xem. Ai gọi: app.search_records (người dùng đăng nhập).
create or replace function app.search_match_student_ids(p_q text)
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select s.id
    from app.student s
   where -- Phạm vi: y chính sách student_read (không trả id ngoài phạm vi).
         ((select app.permission_scope('STUDENT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('STUDENT', 'XEM')) = 'DUOC_PHAN_CONG' and app.student_assigned_to_me(s.id))
         or ((select app.permission_scope('STUDENT', 'XEM')) = 'CO_SO' and s.branch_id = any ((select app.my_branch_ids())::uuid[])))
     -- R-GV-13: giáo viên, trợ giảng không khớp theo mã cũ (có SĐT phụ huynh).
     and case when (select app.permission_scope('STUDENT', 'XEM')) = 'DUOC_PHAN_CONG'
              then app.fold_text(s.code || ' ' || s.full_name || ' ' || coalesce(s.school, ''))
              else s.search_text end like '%' || p_q || '%';
$$;
revoke execute on function app.search_match_student_ids(text) from public, anon;
grant execute on function app.search_match_student_ids(text) to authenticated;

-- (1) Lớp khớp chữ tìm, trong phạm vi người gọi được xem. Ai gọi: app.search_records.
create or replace function app.search_match_class_ids(p_q text)
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select c.id
    from app.class c
   where -- Phạm vi: y chính sách class_read.
         ((select app.permission_scope('CLASS', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('CLASS', 'XEM')) = 'CO_SO' and c.branch_id = any ((select app.my_branch_ids())::uuid[]))
         or ((select app.permission_scope('CLASS', 'XEM')) = 'DUOC_PHAN_CONG' and app.is_assigned_to_class(c.id)))
     -- R-GV-13: giáo viên, trợ giảng chỉ khớp mã lớp, không khớp mã cũ (lớp riêng «LR-SĐT|tên|ngày sinh-môn»).
     and case when (select app.permission_scope('CLASS', 'XEM')) = 'DUOC_PHAN_CONG'
              then app.fold_text(c.code)
              else c.search_text end like '%' || p_q || '%';
$$;
revoke execute on function app.search_match_class_ids(text) from public, anon;
grant execute on function app.search_match_class_ids(text) to authenticated;

-- (2) search_records: sửa trên thân đang chạy, mỗi chỗ thay phải khớp đúng một lần.
do $do$
declare
  v_def text := pg_get_functiondef('app.search_records(text)'::regprocedure);
  v_old text[] := array[
    $o$where s.search_text like '%' || v_q || '%' order by s.full_name$o$,
    $o$from app.class c where c.search_text like '%' || v_q || '%' order by c.code$o$];
  v_new text[] := array[
    $n$where s.id in (select app.search_match_student_ids(v_q)) order by s.full_name /* Mig 1012 (R-GV-13) */$n$,
    $n$from app.class c where c.id in (select app.search_match_class_ids(v_q)) order by c.code /* Mig 1012 (R-GV-13) */$n$];
  v_n int;
begin
  for i in 1 .. array_length(v_old, 1) loop
    v_n := (length(v_def) - length(replace(v_def, v_old[i], ''))) / length(v_old[i]);
    if v_n <> 1 then
      raise exception 'Mig 1012: search_records chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', i, v_n;
    end if;
    v_def := replace(v_def, v_old[i], v_new[i]);
  end loop;
  execute v_def;
end
$do$;

-- (4) Tester 06:13, Chat 06:16: useLegacyHoldFrom.ts lọc thẳng `legacy_ref is not null` trên app.enrollment; sau (3) mọi vai mở hồ sơ ghi danh,
-- danh sách học sinh của lớp, hộp phiếu nghiệp vụ có ghi danh Bảo lưu sẽ lỗi. Thay bằng hàm này.
-- Ghi danh Bảo lưu theo dữ liệu cũ (app.enrollment_is_legacy_hold, mig 990) trong danh sách id của trang, kèm ngày bắt đầu cũ (legacy_hold_from).
-- Ai gọi: người dùng đăng nhập; phạm vi y chính sách enrollment_read. Đầu vào: id ghi danh của trang (tối đa list_page_size_max).
create or replace function app.enrollment_legacy_hold_from(p_ids uuid[])
returns table (enrollment_id uuid, legacy_hold_from date)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  -- Một lần gọi cho một trang, không nhận danh sách dài hơn một trang.
  if cardinality(p_ids) > app.get_setting_int('list_page_size_max') then
    perform app.raise_error('HMT_QUA_NHIEU_DONG', 'Danh sách quá dài, chỉ gửi các dòng của một trang.');
  end if;
  return query
  select e.id, e.legacy_hold_from
    from app.enrollment e
   where e.id = any (p_ids)
     -- Phạm vi: y chính sách enrollment_read.
     and ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'TOAN_HE_THONG'
          or ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'CO_SO' and e.branch_id = any ((select app.my_branch_ids())::uuid[]))
          or ((select app.permission_scope('ENROLLMENT', 'XEM')) = 'DUOC_PHAN_CONG' and app.is_assigned_to_enrollment(e.id)))
     and app.enrollment_is_legacy_hold(e);
end;
$$;
revoke execute on function app.enrollment_legacy_hold_from(uuid[]) from public, anon;
grant execute on function app.enrollment_legacy_hold_from(uuid[]) to authenticated;

-- (3) Quyền đọc theo cột: bỏ legacy_ref, search_text.
revoke select on app.student from authenticated;
grant select (id, code, parent_id, full_name, birth_date, birth_year, school, self_rating, goal, branch_id, created_at, created_by,
              updated_at, updated_by, record_status, merged_into_id, gender, school_type, grade, graduated_on, is_demo)
  on app.student to authenticated;
revoke select on app.class from authenticated;
grant select (id, code, branch_id, year_code, subject_catalog, subject_code, grade_catalog, grade_code, class_type_catalog, class_type_code,
              level_catalog, level_code, status_catalog, status_code, max_students, start_date, total_sessions, expected_end_date,
              curriculum_ref, start_lesson, cskh_id, group_id, submitted_by, created_at, created_by, updated_at, updated_by,
              delivery_mode_catalog, delivery_mode_code, is_demo, private_type_code, legacy_sessions_done)
  on app.class to authenticated;
revoke select on app.enrollment from authenticated;
grant select (id, code, order_id, order_line_id, student_id, parent_id, branch_id, package_id, subject_code, delivery_mode_code,
              status_catalog, status_code, purchased_hours, gifted_hours, start_date, created_at, created_by, updated_at, updated_by,
              pay_later_enabled, placement_warning_code, is_demo, legacy_hold_from)
  on app.enrollment to authenticated;

select set_config('hmt.migration', '', false);
